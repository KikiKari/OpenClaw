#!/usr/bin/env bash
# abstraction-provenance: {"artifact_sha256": "2a9d0278ad20b9febc713a66d32826b77874ed8758e17daf16acb362cf7d739a", "source_sha256": "601a359ab9844f73b89e1e955e7b86d167e2f656a69150775789ece8be93b965", "target_language": "shell"}
# tiktok-get-stream.js — portiert nach shell
# Quelle: javascript, workspace@local:skills/tiktok-live/scripts/tiktok-get-stream.js
# Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# TikTok Stream URL Extractor
# Führt zuerst den profilgebundenen Status-Checker aus.
# Nur bei bestätigtem Live-Status werden FLV-Netzwerk-URLs erfasst.
# Offline wird keine Stream-URL ausgegeben.

# Prüfe, ob Playwright installiert ist
if ! command -v playwright &>/dev/null; then
    echo '{"error": true, "message": "Playwright is not installed. Install with: npm install -g playwright && playwright install chromium", "timestamp": "'$(date -Iseconds)'"}' >&2
    exit 1
fi

# Prüfe, ob Chromium verfügbar ist
if ! command -v chromium &>/dev/null && ! [ -x '/snap/bin/chromium' ]; then
    echo '{"error": true, "message": "Chromium browser not found. Install with: apt install chromium", "timestamp": "'$(date -Iseconds)'"}' >&2
    exit 1
fi

# Prüfe Argumente
if [ $# -lt 1 ]; then
    echo 'Usage: bash tiktok-get-stream.sh <username>' >&2
    exit 1
fi

rawUsername="$1"
username="${rawUsername#@}"

if [ -z "$username" ]; then
    echo '{"error": true, "message": "Username must not be empty", "timestamp": "'$(date -Iseconds)'"}' >&2
    exit 1
fi

# Prüfe Systemlast (ähnlich wie in JS)
rejectBusyNode() {
    local limit="${TIKTOK_MAX_LOAD_PER_CPU:-}"
    if [ -z "$limit" ] || ! [[ "$limit" =~ ^[0-9]+\.?[0-9]*$ ]] || [ "$(echo "$limit <= 0" | bc -l)" -eq 1 ]; then
        return
    fi

    local cpuCount loadavg load
    cpuCount=$(nproc 2>/dev/null || echo 1)
    loadavg=$(cat /proc/loadavg | awk '{print $1}')
    load=$(echo "$loadavg / $cpuCount" | bc -l)
    if [ "$(echo "$load > $limit" | bc -l)" -eq 1 ]; then
        echo "NODE_BUSY normalizedLoad=$(printf "%.2f" "$load") limit=$limit" >&2
        exit 75
    fi
}

rejectBusyNode

# Prüfe Live-Status mit externem Skript
verifyLiveStatus() {
    local username="$1"
    local checkerPath
    checkerPath="$(dirname "$0")/tiktok-check-profile.js"

    if [ ! -f "$checkerPath" ]; then
        echo '{"error": true, "message": "tiktok-check-profile.js not found", "timestamp": "'$(date -Iseconds)'"}' >&2
        return 1
    fi

    local output
    if ! output=$(node "$checkerPath" "$username" 2>&1); then
        # Versuche, JSON aus Fehlerausgabe zu extrahieren
        if echo "$output" | grep -q '"isLive": true'; then
            return 0
        fi
        return 1
    fi

    if echo "$output" | grep -q '"isLive": true'; then
        return 0
    fi
    return 1
}

# Hole Stream-URL mit Playwright
getStreamUrl() {
    local username="$1"

    if ! verifyLiveStatus "$username"; then
        echo '{"username": "'"$username"'", "isLive": false, "error": "User is not currently live.", "timestamp": "'$(date -Iseconds)'"}' >&2
        return 1
    fi

    local browser
    if [ -x '/snap/bin/chromium' ]; then
        browser='/snap/bin/chromium'
    else
        browser='chromium'
    fi

    # Erstelle temporäres Skript für Playwright
    local tmpScript
    tmpScript=$(mktemp)
    trap 'rm -f "$tmpScript"' EXIT

    cat > "$tmpScript" << 'PLAYWRIGHT_SCRIPT'
const { chromium } = require('playwright');
const fs = require('fs');

(async () => {
    const username = process.argv[2];
    const browserPath = process.argv[3];
    const output = { username, isLive: true, streams: [], timestamp: new Date().toISOString() };

    try {
        const browser = await chromium.launch({ headless: true, executablePath: browserPath });
        const context = await browser.newContext({
            userAgent: 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36'
        });
        const page = await context.newPage();

        const flvUrls = [];

        // Monitor network traffic for FLV streams
        page.on('request', request => {
            const url = request.url();
            if (url.includes('.flv') || url.includes('pull-flv')) {
                flvUrls.push({
                    url: url,
                    type: request.resourceType(),
                    timestamp: new Date().toISOString()
                });
            }
        });

        // Navigate to live page
        await page.goto(`https://www.tiktok.com/@${username}/live`, {
            waitUntil: 'load',
            timeout: 60000
        });

        // Wait for potential DSGVO/consent dialogs
        await page.waitForTimeout(3000);

        // Accept cookies if present
        try {
            const acceptButton = await page.$('button[data-e2e="cookie-banner-accept"]');
            if (acceptButton) {
                await acceptButton.click();
                await page.waitForTimeout(1000);
            }
        } catch (e) {}

        // Wait for stream to load (5-10 seconds typically)
        await page.waitForTimeout(8000);
        // Additional wait to allow network requests for FLV URLs to be captured
        await page.waitForTimeout(10000);

        // Try to trigger video play if needed
        try {
            const video = await page.$('video');
            if (video) {
                await video.evaluate(v => v.play()).catch(() => {});
                await page.waitForTimeout(3000);
            }
        } catch (e) {}

        // Supplement requests with the matching LIVE room's advertised media variants.
        try {
            const advertised = await page.evaluate(expected => {
                const node = document.querySelector('#SIGI_STATE');
                const info = node && JSON.parse(node.textContent)?.LiveRoom?.liveRoomUserInfo;
                if (String(info?.user?.uniqueId || '').toLowerCase() !== expected.toLowerCase() || Number(info?.liveRoom?.status) !== 2) return [];
                const urls = new Set(); let visited = 0;
                const domains = ['tiktokcdn.com', 'tiktokcdn-eu.com', 'tiktokcdn-us.com', 'tiktokcdn-in.com', 'ttlivecdn.com'];
                function visit(value, depth) {
                    if (depth > 20 || ++visited > 50000 || urls.size >= 100) return;
                    if (typeof value === 'string') {
                        if (value.length < 524288 && /^[{[]/.test(value)) { try { visit(JSON.parse(value), depth + 1); } catch (_) {} }
                        try {
                            const u = new URL(value), host = u.hostname.toLowerCase(), exp = Number(u.searchParams.get('expire'));
                            if (u.protocol === 'https:' && !u.username && !u.password && domains.some(d => host === d || host.endsWith('.' + d)) && /\.(flv|m3u8)(?:$|\?)/i.test(u.pathname + u.search) && (!exp || exp * 1000 > Date.now())) urls.add(u.href);
                        } catch (_) {}
                    } else if (value && typeof value === 'object') for (const item of Object.values(value)) visit(item, depth + 1);
                }
                visit(info.liveRoom, 0); return [...urls];
            }, username);
            for (const url of advertised) flvUrls.push({url, type: 'metadata', timestamp: new Date().toISOString()});
        } catch (_) { /* Network capture remains available if metadata is absent. */ }

        await browser.close();

        if (flvUrls.length > 0) {
            // Deduplicate URLs
            const uniqueUrls = [...new Map(flvUrls.map(item => [item.url, item])).values()];

            // Sort by quality indicator (if present in URL)
            uniqueUrls.sort((a, b) => {
                const getQuality = url => {
                    const suffixRanks = [
                        ['_origin.', 600], ['_uhd_60.', 550], ['_uhd.', 540],
                        ['_hd_60.', 500], ['_hd.', 450], ['_sd.', 350], ['_ld.', 250]
                    ];
                    for (const [suffix, rank] of suffixRanks) {
                        if (url.includes(suffix)) return rank;
                    }
                    const match = url.match(/(\d+)p/);
                    return match ? parseInt(match[1]) : 0;
                };
                return getQuality(b.url) - getQuality(a.url);
            });

            output.streamCount = uniqueUrls.length;
            output.streams = uniqueUrls;
            output.vlcCommand = `vlc "${uniqueUrls[0].url}"`;
            output.isLive = true;
            console.log(JSON.stringify(output, null, 2));
            process.exit(0);
        } else {
            output.isLive = false;
            output.error = 'No stream URLs found - user may not be live';
            console.error(JSON.stringify(output, null, 2));
            process.exit(1);
        }

    } catch (error) {
        console.error(JSON.stringify({
            error: true,
            message: error.message,
            timestamp: new Date().toISOString()
        }));
        process.exit(1);
    }
})();
PLAYWRIGHT_SCRIPT

    if [ -x '/snap/bin/chromium' ]; then
        node "$tmpScript" "$username" '/snap/bin/chromium'
    else
        node "$tmpScript" "$username" 'chromium'
    fi
}

getStreamUrl "$username"
