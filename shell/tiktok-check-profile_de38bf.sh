#!/usr/bin/env bash
# abstraction-provenance: {"artifact_sha256": "293b002da8a253b959e0057bc23dec388bd97b3efa212169794cb5360e354fe8", "source_sha256": "de38bfaec055c6550caf4521d2e1fce4a2568e662cd1d591a7577b0f5eb580c3", "target_language": "shell"}
# tiktok-check-profile.js — portiert nach shell
# Quelle: javascript, workspace@local:skills/tiktok-live/scripts/tiktok-check-profile.js
# Erzeugt: 2026-12-20 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# TikTok Live Status Checker
# Prüft ausschließlich profilgebundene Live-Indikatoren.
# Der allgemeine TikTok-Navigationspunkt "LIVE" ist kein Statussignal.
# Unterstützt @handle-Normalisierung und optionalen Node-Lastschutz
# via TIKTOK_MAX_LOAD_PER_CPU (Exit-Code 75 bei NODE_BUSY).

rawUsername="${1:-}"
if [[ -z "$rawUsername" ]]; then
    echo "Usage: node tiktok-check-profile.js <username>" >&2
    exit 1
fi

username="$rawUsername"
while [[ "$username" == @* ]]; do
    username="${username#@}"
done
if [[ -z "$username" ]]; then
    echo "Username must not be empty" >&2
    exit 1
fi

TMPFILE=""
cleanup() {
    if [[ -n "$TMPFILE" && -f "$TMPFILE" ]]; then
        rm -f "$TMPFILE"
    fi
}
trap cleanup EXIT

rejectBusyNode() {
    local limit="${TIKTOK_MAX_LOAD_PER_CPU:-}"
    if [[ -z "$limit" ]]; then
        return 0
    fi
    if ! [[ "$limit" =~ ^[0-9]+([.][0-9]+)?$ ]]; then
        return 0
    fi
    if ! awk -v l="$limit" 'BEGIN { exit !(l > 0) }'; then
        return 0
    fi

    local cpuCount
    cpuCount=$(nproc 2>/dev/null || getconf _NPROCESSORS_ONLN 2>/dev/null || echo 1)
    if [[ -z "$cpuCount" || "$cpuCount" -lt 1 ]]; then
        cpuCount=1
    fi

    local load1
    if [[ -r /proc/loadavg ]]; then
        load1=$(awk '{print $1}' /proc/loadavg)
    else
        load1=$(uptime | awk -F'load average:' '{print $2}' | awk -F, '{print $1}' | tr -d ' ')
    fi

    local normalizedLoad
    normalizedLoad=$(awk -v l="$load1" -v c="$cpuCount" 'BEGIN { printf "%.2f", l / c }')

    if awk -v n="$normalizedLoad" -v l="$limit" 'BEGIN { exit !(n > l) }'; then
        echo "NODE_BUSY normalizedLoad=${normalizedLoad} limit=${limit}" >&2
        exit 75
    fi
}

rejectBusyNode

json_escape() {
    local s="$1"
    s="${s//\\/\\\\}"
    s="${s//\"/\\\"}"
    printf '%s' "$s"
}

checkLiveStatus() {
    local username="$1"
    TMPFILE=$(mktemp) || { echo "Failed to create temp file" >&2; exit 1; }

    local url="https://www.tiktok.com/@${username}"
    local userAgent="Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"

    if ! curl -sS -L --max-time 30 -A "$userAgent" "$url" -o "$TMPFILE"; then
        local ts
        ts=$(date -u +"%Y-%m-%dT%H:%M:%S.000Z")
        echo "{\"error\":true,\"message\":\"Failed to fetch profile page\",\"stack\":\"\",\"timestamp\":\"$ts\"}" >&2
        exit 1
    fi

    # Warte auf initialen Seitenaufbau (simuliert)
    sleep 2

    # DSGVO-Banner schließen - im statischen HTML nicht nötig

    # Warte auf vollständiges Laden (simuliert)
    sleep 3

    # Nochmal warten für Live-Status-Prüfung durch TikTok (simuliert)
    sleep 2

    # Screenshot für Debugging (optional, nur wenn DEBUG=1)
    if [[ "${DEBUG:-}" == "1" ]]; then
        cp "$TMPFILE" "/tmp/tiktok-${username}.html" 2>/dev/null || true
    fi

    # Statische Prüfung: Indikatoren werden im gesamten HTML gesucht
    local liveIconVisible=false
    if grep -qF 'data-e2e="live-icon"' "$TMPFILE"; then
        liveIconVisible=true
    fi

    local liveBadgeVisible=false
    if grep -qiE '>LIVE<' "$TMPFILE"; then
        liveBadgeVisible=true
    fi

    local hasLiveBorder=false
    if grep -qE 'fe2c55|rgb\(254|rgb\(255, *44, *85\)|#fe2c' "$TMPFILE"; then
        hasLiveBorder=true
    fi

    local hasLiveLink=false
    if grep -qF "/@${username}/live" "$TMPFILE"; then
        hasLiveLink=true
    fi

    local liveIndicatorVisible=false
    if grep -qE 'live-indicator|LiveBadge' "$TMPFILE"; then
        liveIndicatorVisible=true
    fi

    local isLive=false
    if [[ "$liveIconVisible" == "true" || "$liveBadgeVisible" == "true" || "$hasLiveBorder" == "true" || "$hasLiveLink" == "true" || "$liveIndicatorVisible" == "true" ]]; then
        isLive=true
    fi

    local ts
    ts=$(date -u +"%Y-%m-%dT%H:%M:%S.000Z")
    local escUsername
    escUsername=$(json_escape "$username")

    cat <<EOF
{
  "username": "$escUsername",
  "isLive": $isLive,
  "timestamp": "$ts",
  "indicators": {
    "liveIcon": $liveIconVisible,
    "liveBadge": $liveBadgeVisible,
    "liveBorder": $hasLiveBorder,
    "liveLink": $hasLiveLink,
    "liveIndicator": $liveIndicatorVisible
  }
}
EOF

    if [[ "$isLive" == "true" ]]; then
        return 0
    else
        return 1
    fi
}

if checkLiveStatus "$username"; then
    exit 0
else
    exit 1
fi
