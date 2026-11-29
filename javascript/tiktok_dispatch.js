#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "b55fef23ce8b08140fe8dd9b8084fe952d05c4fc78569f764a3e310021ca77b1", "source_sha256": "45aea0585b505f4595b62dea70da07f9651b9a258792f87151bc4daad2591185", "target_language": "javascript"}
// tiktok_dispatch.py — portiert nach javascript
// Quelle: python, workspace@local:tiktok-monitor/tiktok_dispatch.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

/**
 * Single public entry point for one-shot TikTok LIVE requests.
 *
 * The cheap stateful Python resolver runs first. Bounded Playwright processes are
 * internal fallbacks only; callers must never invoke the Node scripts directly.
 */

const fs = require('fs');
const path = require('path');
const { spawn } = require('child_process');
const os = require('os');
const https = require('https');
const http = require('http');
const URL = require('url');

const EXIT_OFFLINE = 1;
const EXIT_TECHNICAL = 2;
const EXIT_USAGE = 64;
const EXIT_OVERLOADED = 75;
const HANDLE_RE = /^[A-Za-z0-9._]{1,24}$/;
const URL_RE = /https?:\/\/[^\s"'<>\s]+/;
const MAX_CAPTURE = 1024 * 1024;
const DEFAULT_MAX_ACTIVE = 1;
const OFFLINE_RECHECK_DELAY_SECONDS = 8;
const STREAM_USER_AGENT = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Safari/537.36';

const __filename = new URL(import.meta.url).pathname;
const ROOT = path.resolve(path.dirname(__filename), '../..');
const MONITOR = path.join(ROOT, 'tiktok-monitor', 'tt-live.sh');
const PW_ENHANCED = path.join(ROOT, 'skills', 'tiktok-live-mon');
const PW_BASIC = path.join(ROOT, 'skills', 'tiktok-live', 'scripts');

// Engine import (same directory). Used only for identity write-back and the
// webcast room-info supplement; a broken engine must never break dispatch.
let tt_live = null;
try {
    tt_live = await import(`file://${path.resolve(path.dirname(__filename), 'tt_live.js')}`);
} catch (error) {
    // any engine defect disables extras only
    tt_live = null;
}

const QUALITY_LABELS = {
    "origin": "Original", "uhd_60": "1080p60", "hd_60": "720p60",
    "hd": "720p", "sd": "540p", "ld": "360p", "ao": "Audio",
};
const QUALITY_ORDER = ["origin", "uhd_60", "hd_60", "hd", "sd", "ld"];

class Result {
    constructor(status, method, exitCode, url = null, info = null, qualities = null, roomId = null, sourceData = null) {
        this.status = status;
        this.method = method;
        this.exit_code = exitCode;
        this.url = url;
        this.info = info;
        this.qualities = qualities;
        this.room_id = roomId;
        this.source_data = sourceData; // raw fallback JSON; never serialized
    }
}

function maxActiveDispatchers() {
    const raw = process.env.TIKTOK_DISPATCH_MAX_ACTIVE || String(DEFAULT_MAX_ACTIVE);
    try {
        return Math.max(1, Math.min(parseInt(raw, 10), 32));
    } catch (error) {
        return DEFAULT_MAX_ACTIVE;
    }
}

function acquireDispatchSlot() {
    /** Acquire one non-blocking, per-host dispatcher slot. */
    const lockRoot = process.env.TIKTOK_DISPATCH_LOCK_DIR || '/tmp';
    fs.mkdirSync(lockRoot, { recursive: true });
    
    for (let slot = 0; slot < maxActiveDispatchers(); slot++) {
        const lockPath = path.join(lockRoot, `openclaw-tiktok-dispatch-${process.getuid()}-${slot}.lock`);
        try {
            const fd = fs.openSync(lockPath, 'a+');
            // Try to acquire exclusive lock non-blocking
            fs.flockSync(fd, 'exnb');
            return { fd, path: lockPath };
        } catch (error) {
            if (error.code === 'EAGAIN' || error.code === 'EACCES') {
                // Lock is already held by another process
                continue;
            }
            throw error;
        }
    }
    return null;
}

function payloadFor(result) {
    const payload = {
        status: result.status,
        query_session: process.env.TIKTOK_QUERY_SESSION_ID,
        execution: process.env.TIKTOK_EXECUTION_CONTEXT || "auto",
        node: process.env.TIKTOK_NODE_ID,
        method: result.method,
        exit_code: result.exit_code,
    };
    if (result.url) {
        payload.url = result.url;
    }
    if (result.info) {
        payload.info = result.info;
    }
    if (result.qualities) {
        payload.qualities = result.qualities;
    }
    if (result.room_id) {
        payload.room_id = result.room_id;
    }
    return payload;
}

function normalizeHandle(raw) {
    const value = raw.trim().replace(/^@/, '').toLowerCase();
    if (!HANDLE_RE.test(value)) {
        throw new Error("invalid TikTok handle; expected 1-24 letters, digits, dots, or underscores");
    }
    return value;
}

function runBounded(command, timeout) {
    return new Promise((resolve) => {
        let stdout = '';
        let stderr = '';
        let timedOut = false;
        
        const child = spawn(command[0], command.slice(1), {
            stdio: ['ignore', 'pipe', 'pipe']
        });
        
        const timer = setTimeout(() => {
            timedOut = true;
            child.kill('SIGTERM');
            
            setTimeout(() => {
                if (!child.killed) {
                    child.kill('SIGKILL');
                }
            }, 3000);
        }, timeout * 1000);
        
        child.stdout.on('data', (data) => {
            stdout += data.toString();
            if (stdout.length > MAX_CAPTURE) {
                stdout = stdout.substring(0, MAX_CAPTURE);
            }
        });
        
        child.stderr.on('data', (data) => {
            stderr += data.toString();
            if (stderr.length > MAX_CAPTURE) {
                stderr = stderr.substring(0, MAX_CAPTURE);
            }
        });
        
        child.on('close', (code) => {
            clearTimeout(timer);
            
            let truncated = false;
            if (stdout.length > MAX_CAPTURE) {
                stdout = stdout.substring(0, MAX_CAPTURE);
                truncated = true;
            }
            if (stderr.length > MAX_CAPTURE) {
                stderr = stderr.substring(0, MAX_CAPTURE);
                truncated = true;
            }
            
            stdout = stdout.trim();
            stderr = stderr.trim();
            
            if (truncated) {
                stderr = `${stderr}\noutput truncated`.trim();
            }
            
            if (timedOut) {
                resolve([null, stdout, `timeout after ${timeout}s; ${stderr}`.trim()]);
            } else {
                resolve([code, stdout, stderr]);
            }
        });
        
        child.on('error', (error) => {
            resolve([null, '', error.message]);
        });
    });
}

function jsonObject(...texts) {
    const candidates = [];
    for (const text of texts) {
        candidates.push(text);
        candidates.push(...text.split('\n').reverse());
    }
    
    for (const candidate of candidates) {
        const trimmed = candidate.trim();
        if (!trimmed.startsWith('{')) {
            continue;
        }
        try {
            const value = JSON.parse(trimmed);
            if (typeof value === 'object' && value !== null && !Array.isArray(value)) {
                return value;
            }
        } catch (error) {
            continue;
        }
    }
    return null;
}

function findUrl(stdout, data) {
    if (data) {
        for (const key of ["url", "streamUrl", "stream_url"]) {
            const value = data[key];
            if (typeof value === 'string' && URL_RE.test(value)) {
                return value;
            }
        }
        const streams = data.streams;
        if (Array.isArray(streams)) {
            for (const stream of streams) {
                if (typeof stream === 'object' && stream !== null) {
                    const value = stream.url;
                    if (typeof value === 'string' && URL_RE.test(value)) {
                        return value;
                    }
                }
            }
        }
    }
    
    const lines = stdout.split('\n').reverse();
    for (const line of lines) {
        const value = line.trim();
        if (URL_RE.test(value)) {
            return value;
        }
    }
    return null;
}

function streamUrlIsPlayable(url, timeout) {
    /** Accept only media URLs that currently return playable content. */
    return new Promise((resolve) => {
        const parsedUrl = new URL.URL(url);
        const protocol = parsedUrl.protocol === 'https:' ? https : http;
        
        const req = protocol.get({
            hostname: parsedUrl.hostname,
            port: parsedUrl.port,
            path: parsedUrl.pathname + parsedUrl.search,
            headers: {
                'User-Agent': STREAM_USER_AGENT,
                'Accept': 'application/vnd.apple.mpegurl,application/x-mpegURL,*/*',
                'Referer': 'https://www.tiktok.com/',
                'Range': 'bytes=0-4095'
            },
            timeout: Math.max(1, Math.min(timeout, 15)) * 1000
        }, (res) => {
            let sample = Buffer.alloc(0);
            
            res.on('data', (chunk) => {
                sample = Buffer.concat([sample, chunk]);
                if (sample.length >= 4096) {
                    res.destroy();
                }
            });
            
            res.on('end', () => {
                if ((res.statusCode === 200 || res.statusCode === 206) && sample.length > 0) {
                    if (!url.toLowerCase().includes('.m3u8') || sample.includes('#EXTM3U')) {
                        resolve(true);
                    } else {
                        resolve(false);
                    }
                } else {
                    resolve(false);
                }
            });
        });
        
        req.on('error', () => {
            resolve(false);
        });
        
        req.on('timeout', () => {
            req.destroy();
            resolve(false);
        });
    });
}

function restrictionText(...texts) {
    const combined = texts.join(' ').toLowerCase();
    const markers = [
        "restricted", "age-restricted", "altersbeschränkt", "mature content",
        "login erforderlich", "stream became restricted"
    ];
    return markers.some(marker => combined.includes(marker));
}

function dependencyText(...texts) {
    const combined = texts.join(' ').toLowerCase();
    const markers = [
        "cannot find module", "not installed", "command not found",
        "no such file", "executable doesn't exist"
    ];
    return markers.some(marker => combined.includes(marker));
}

function offlineText(...texts) {
    const combined = texts.join(' ').toLowerCase();
    const markers = [
        "not currently live", "is not live", "user is offline", '"islive":false'
    ];
    return markers.some(marker => combined.includes(marker));
}

function resolvedQualityFromUrl(url) {
    /** Mirror the Playwright extractor's suffix → quality-key matching. */
    for (const key of QUALITY_ORDER) {
        if (url.includes(`_${key}.`)) {
            return key;
        }
    }
    if (url.includes("_uhd.") || url.includes("_full_hd")) {
        return "uhd_60";
    }
    return "unknown";
}

function qualitiesFromStreams(streams) {
    /** Group captured Playwright stream URLs into the qualities payload shape. */
    const merged = {};
    const seen = new Set();
    
    if (!Array.isArray(streams)) {
        streams = [];
    }
    
    for (const stream of streams) {
        if (typeof stream !== 'object' || stream === null) {
            continue;
        }
        
        const url = stream.url;
        if (typeof url !== 'string' || !url) {
            continue;
        }
        
        const base = url.split('?')[0];
        if (seen.has(base)) {
            continue;
        }
        seen.add(base);
        
        const key = stream.resolvedQuality || resolvedQualityFromUrl(url);
        const container = stream.container || (url.includes(".m3u8") ? "hls" : "flv");
        
        if (!merged[key]) {
            merged[key] = {
                key: key,
                label: QUALITY_LABELS[key] || key,
                height: 0,
                hls: null,
                flv: null,
                source: "playwright"
            };
        }
        
        if ((container === "hls" || container === "flv") && !merged[key][container]) {
            merged[key][container] = url;
        }
    }
    
    const order = {};
    QUALITY_ORDER.forEach((key, index) => {
        order[key] = index;
    });
    
    function sortKey(entry) {
        const key = entry.key;
        if (key === "ao") {
            return [2, 0, key];
        }
        if (order.hasOwnProperty(key)) {
            return [0, order[key], ""];
        }
        return [1, 0, key];
    }
    
    return Object.values(merged).sort((a, b) => {
        const keyA = sortKey(a);
        const keyB = sortKey(b);
        
        for (let i = 0; i < keyA.length; i++) {
            if (keyA[i] < keyB[i]) return -1;
            if (keyA[i] > keyB[i]) return 1;
        }
        return 0;
    });
}

function mergeQualities(primary, secondary) {
    /** Primary entries win; secondary entries fill missing keys/containers. */
    const byKey = {};
    const orderedKeys = [];
    
    const entries = [...(primary || []), ...(secondary || [])];
    
    for (const entry of entries) {
        if (typeof entry !== 'object' || entry === null || !entry.key) {
            continue;
        }
        
        const key = entry.key;
        if (!byKey.hasOwnProperty(key)) {
            byKey[key] = { ...entry };
            orderedKeys.push(key);
            continue;
        }
        
        for (const container of ["hls", "flv"]) {
            if (!byKey[key][container] && entry[container]) {
                byKey[key][container] = entry[container];
            }
        }
    }
    
    return orderedKeys.map(key => byKey[key]);
}

async function recordIdentity(data) {
    /** Persist an embedded fallback identity; never affects the dispatch result. */
    if (tt_live === null || typeof data !== 'object' || data === null) {
        return false;
    }
    
    const identity = data.identity;
    if (typeof identity !== 'object' || identity === null) {
        return false;
    }
    
    const secUid = identity.secUid;
    const uniqueId = identity.uniqueId;
    
    if (!secUid || !uniqueId) {
        return false;
    }
    
    try {
        const store = new tt_live.IdentityStore(tt_live.resolveWorkspace());
        const [recorded] = await store.updateFromScrape({
            sec_uid: secUid,
            unique_id: uniqueId,
            nickname: identity.nickname,
            user_id: identity.userId,
        });
        return Boolean(recorded);
    } catch (exc) {
        console.error(`# identity record failed: ${exc}`);
        return false;
    }
}

async function enrichLiveResult(result) {
    /** Best-effort webcast room-info supplement for non-python live results. */
    if (tt_live === null || result.info) {
        return;
    }
    
    const data = result.source_data || {};
    const identity = typeof data === 'object' && data !== null ? data.identity : null;
    const roomId = String((identity || {}).roomId || "").trim();
    
    if (!roomId || roomId === "0") {
        return;
    }
    
    result.room_id = roomId;
    
    try {
        const roomInfo = await tt_live.fetchRoomInfo(roomId);
        if (!roomInfo) {
            return;
        }
        
        const info = tt_live.summarizeRoomInfo(roomInfo);
        if (info) {
            result.info = info;
        }
        
        const apiQualities = tt_live.extractAllQualities(roomInfo);
        if (apiQualities) {
            result.qualities = mergeQualities(apiQualities, result.qualities || []);
        }
        
        const owner = roomInfo.owner;
        if (typeof owner === 'object' && owner !== null) {
            const store = new tt_live.IdentityStore(tt_live.resolveWorkspace());
            await store.updateFromOwner(owner);
        }
    } catch (exc) {
        console.error(`# room-info supplement failed: ${exc}`);
    }
}

async function pythonFirst(operation, handle, timeout) {
    const command = ["bash", MONITOR, operation, handle];
    if (operation === "url") {
        command.push("--verbose", "--json");
    }
    
    const [code, stdout, stderr] = await runBounded(command, timeout);
    const data = jsonObject(stdout, stderr);
    const url = findUrl(stdout, data);
    let source = "python_api";
    
    const match = stderr.match(/# source:\s*([A-Za-z0-9_-]+)/);
    if (match) {
        source = `python_${match[1].replace(/-/g, '_')}`;
    } else if (typeof data === 'object' && data !== null && typeof data.source === 'string') {
        source = `python_${data.source.replace(/-/g, '_')}`;
    }
    
    if (operation === "url" && code === 0 && url) {
        const info = typeof data === 'object' && data !== null ? data.info : null;
        const qualities = typeof data === 'object' && data !== null ? data.qualities : null;
        const roomId = typeof data === 'object' && data !== null ? data.room_id : null;
        
        return new Result(
            "live", source, 0, url,
            typeof info === 'object' && info !== null ? info : null,
            Array.isArray(qualities) && qualities.length > 0 ? qualities : null,
            roomId ? String(roomId) : null
        );
    }
    
    if (operation === "check" && data) {
        const live = data.live;
        if (live === true && code === 0) {
            return new Result("live", "python_webcast", 0);
        }
        if (live === false && code === EXIT_OFFLINE) {
            return new Result("offline", "python_webcast", EXIT_OFFLINE);
        }
    }
    
    if (code === EXIT_OFFLINE) {
        return new Result("offline", source, EXIT_OFFLINE);
    }
    
    const status = dependencyText(stdout, stderr) ? "dependency_missing" : "technical_error";
    return new Result(status, source, EXIT_TECHNICAL);
}

async function directMediaFallback(handle, timeout) {
    /** Resolve media without trusting TikTok's lagging profile live flag. */
    const candidates = [
        [
            "direct_streamlink",
            [
                "streamlink", "--stream-url",
                `https://www.tiktok.com/@${handle}/live`,
                "720p,best,480p,360p,worst"
            ]
        ],
        [
            "direct_yt_dlp",
            [
                "yt-dlp", "-g", "-f", "best[height<=720]/best",
                `https://www.tiktok.com/@${handle}/live`
            ]
        ]
    ];
    
    let available = false;
    
    for (const [method, command] of candidates) {
        const [code, stdout, stderr] = await runBounded(command, Math.min(timeout, 45));
        
        if (code === null && dependencyText(stderr)) {
            continue;
        }
        
        available = true;
        const data = jsonObject(stdout, stderr);
        const url = findUrl(stdout, data);
        
        if (code === 0 && url && await streamUrlIsPlayable(url, timeout)) {
            return new Result("live", method, 0, url);
        }
    }
    
    return new Result(
        available ? "technical_error" : "dependency_missing",
        "direct_media_fallbacks",
        EXIT_TECHNICAL
    );
}

async function nodeFallback(operation, handle, quality, timeout) {
    let candidates;
    
    if (operation === "check") {
        candidates = [
            ["playwright_enhanced", path.join(PW_ENHANCED, "tiktok-check-profile.js"), [handle]],
            ["playwright_basic", path.join(PW_BASIC, "tiktok-check-profile.js"), [handle]]
        ];
    } else {
        candidates = [
            ["playwright_streamlink_ytdlp", path.join(PW_ENHANCED, "tiktok-get-stream.js"), [handle, quality, "--json"]],
            ["playwright_network_basic", path.join(PW_BASIC, "tiktok-get-stream.js"), [handle, "--json"]]
        ];
    }
    
    const statuses = [];
    
    for (const [method, script, extra] of candidates) {
        const [code, stdout, stderr] = await runBounded(["node", script, ...extra], timeout);
        const data = jsonObject(stdout, stderr);
        const url = findUrl(stdout, data);
        
        const jsonDataString = JSON.stringify(data || {}, null, 0);
        if (restrictionText(stdout, stderr, jsonDataString)) {
            return new Result("restricted", method, EXIT_OFFLINE, null, null, null, null, data);
        }
        
        if (code === 0 && operation === "url" && url) {
            if (await streamUrlIsPlayable(url, timeout)) {
                const qualities = data ? qualitiesFromStreams(data.streams) : [];
                return new Result(
                    "live", method, 0, url,
                    null,
                    qualities.length > 0 ? qualities : null,
                    null,
                    data
                );
            }
            statuses.push("technical_error");
            continue;
        }
        
        if (data && (data.live === false || data.isLive === false)) {
            await recordIdentity(data);
            statuses.push("offline");
            continue;
        }
        
        if (code === 0 && operation === "check" && data) {
            const live = data.live !== undefined ? data.live : data.isLive;
            if (live === true) {
                return new Result("live", method, 0, null, null, null, null, data);
            }
        }
        
        const jsonDataString2 = JSON.stringify(data || {}, null, 0);
        if (offlineText(stdout, stderr, jsonDataString2)) {
            statuses.push("offline");
            continue;
        }
        
        statuses.push(dependencyText(stdout, stderr) ? "dependency_missing" : "technical_error");
    }
    
    if (statuses.length > 0 && statuses.every(item => item === "offline")) {
        return new Result("offline", "all_node_fallbacks", EXIT_OFFLINE);
    }
    
    if (statuses.length > 0 && statuses.every(item => item === "dependency_missing")) {
        return new Result("dependency_missing", "all_node_fallbacks", EXIT_TECHNICAL);
    }
    
    return new Result("technical_error", "all_available_methods", EXIT_TECHNICAL);
}

async function identitySync(handle, timeout) {
    /** Re-run the Python check to refresh the identity store; True on success. */
    const [code] = await runBounded(["bash", MONITOR, "check", handle], timeout);
    return [0, EXIT_OFFLINE].includes(code);
}

async function dispatch(args) {
    let slot = acquireDispatchSlot();
    let final;
    
    if (slot === null) {
        final = new Result("overloaded", "concurrency_preflight", EXIT_OVERLOADED);
    } else {
        try {
            const first = await pythonFirst(args.operation, args.handle, args.timeout);
            
            if (args.operation === "url" && first.status === "live" && first.url) {
                final = first;
            } else {
                let direct = null;
                if (args.operation === "url" && first.status === "offline") {
                    direct = await directMediaFallback(args.handle, args.timeout);
                }
                
                let fallback;
                if (direct !== null && direct.status === "live") {
                    fallback = direct;
                } else {
                    fallback = await nodeFallback(args.operation, args.handle, args.quality, args.timeout);
                }
                
                if (first.status === "offline" && fallback.status === "offline") {
                    // TikTok profile and webcast state can briefly lag a newly
                    // started stream. Require a delayed fresh resolution before
                    // publishing a terminal offline result.
                    await new Promise(resolve => setTimeout(resolve, OFFLINE_RECHECK_DELAY_SECONDS * 1000));
                    
                    const recheck = await pythonFirst(args.operation, args.handle, args.timeout);
                    if (recheck.status === "live") {
                        fallback = recheck;
                    } else if (recheck.status !== "offline") {
                        fallback = new Result(
                            "technical_error", "offline_recheck_inconclusive", EXIT_TECHNICAL
                        );
                    } else if (args.operation === "url") {
                        const directRecheck = await directMediaFallback(args.handle, args.timeout);
                        if (directRecheck.status === "live") {
                            fallback = directRecheck;
                        }
                    }
                }
                
                if (fallback.status === "offline" && first.status !== "offline") {
                    // A negative fallback cannot turn an unavailable or
                    // contradictory primary source into a terminal offline
                    // result. Publish uncertainty instead of a false negative.
                    final = new Result("technical_error", "source_disagreement", EXIT_TECHNICAL);
                } else if (["live", "offline", "restricted"].includes(fallback.status)) {
                    final = fallback;
                    if (!fallback.method.startsWith("python_")) {
                        let recorded = await recordIdentity(fallback.source_data);
                        if (!recorded) {
                            recorded = await identitySync(args.handle, Math.min(args.timeout, 20));
                        }
                        if (!recorded) {
                            console.error(
                                `# identity not recorded for @${args.handle}: ` +
                                "no embedded identity and python check failed"
                            );
                        }
                        if (fallback.status === "live") {
                            await enrichLiveResult(fallback);
                        }
                    }
                } else if (first.status === "live") {
                    final = first;
                } else {
                    final = fallback;
                }
            }
        } finally {
            if (slot) {
                try {
                    fs.unlinkSync(slot.path);
                } catch (error) {
                    // Ignore errors when releasing lock
                }
            }
        }
    }
    
    const payload = payloadFor(final);
    if (args.json || args.operation === "check" || final.status === "overloaded") {
        console.log(JSON.stringify(payload, null, 0));
    } else if (final.url) {
        console.log(final.url);
    }
    
    // Offline/restricted are successful domain results for structured tool
    // callers. Preserve the traditional semantic code inside the JSON payload,
    // but do not make OpenClaw render an expected result as a tool failure.
    if (args.json && ["offline", "restricted"].includes(final.status)) {
        return 0;
    }
    return final.exit_code;
}

function createParser() {
    const yargs = require('yargs');
    
    return yargs
        .usage('Usage: $0 <operation> <handle> [options]')
        .description('Single public entry point for one-shot TikTok LIVE requests.')
        .command('<operation> <handle>', 'Execute TikTok operation', (yargs) => {
            yargs.positional('operation', {
                describe: 'Operation to perform',
                choices: ['check', 'url'],
                type: 'string'
            }).positional('handle', {
                describe: 'TikTok handle',
                type: 'string',
                coerce: normalizeHandle
            });
        })
        .option('json', {
            describe: 'Output JSON format',
            type: 'boolean'
        })
        .option('quality', {
            describe: 'Stream quality',
            choices: [
                'ld', 'sd', 'hd', 'hd_60', 'uhd_60', 'origin', 'auto',
                '360p', '540p', '720p', '720p60', '1080p60', 'original'
            ],
            default: 'hd',
            type: 'string'
        })
        .option('timeout', {
            describe: 'Timeout in seconds',
            type: 'number',
            choices: Array.from({length: 120}, (_, i) => i + 1),
            default: 45
        })
        .help()
        .version(false);
}

if (require.main === module) {
    const argv = createParser().parse();
    dispatch(argv).then(process.exit).catch(console.error);
}

module.exports = { dispatch, createParser };
