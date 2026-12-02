#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "143ee719fccb91e195d432758b2c6167c6722e6e2a720da0174a049a66de120d", "source_sha256": "cc0846b5b7cd039e07cf8556c16bf6203d0b3f74068f6f2da7f81cc273bbf377", "target_language": "javascript"}
// check_alive.py — portiert nach javascript
// Quelle: python, OpenClaw@gateway2:tiktok-monitor/check_alive.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

/**
 * check_alive.js — One-shot TikTok room liveness check.
 *
 * Standalone tool. JavaScript port of the browser-console check_alive snippet.
 * Takes a numeric room_id, calls webcast/room/check_alive, prints the
 * result as a flat JSON object to stdout.
 *
 * Self-contained: no import of tt_live.js, no shared helpers.
 *
 * Usage:
 *   check_alive.js <room_id>
 *
 * Exit codes:
 *   0  room is alive
 *   1  room is NOT alive (offline / ended)
 *   2  error: usage, validation, HTTP fetch, or parse failure
 *
 * stdout: one JSON object with these fields:
 *   room_id     (string, as passed in)
 *   alive       (bool)
 *   checked_at  (UTC ISO 8601, second precision)
 */

// ---------------------------------------------------------------------------
// Constants — match tt_live.js's values, intentionally duplicated to keep
// this tool standalone. If tt_live.js's constants change, mirror them here.
// ---------------------------------------------------------------------------

const REQUEST_TIMEOUT_MS = 15000;
const TT_AID = "1988"; // TikTok webcast app id

const USER_AGENT = (
    "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 " +
    "(KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36"
);

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

function nowIso() {
    /** UTC ISO 8601 with trailing Z, second precision. */
    return new Date().toISOString().slice(0, 19) + "Z";
}

async function httpGet(url) {
    /**
     * GET a URL via fetch. Returns [status, bodyBuffer].
     * Returns [0, Buffer.alloc(0)] on URL/network/timeout errors.
     */
    const controller = new AbortController();
    const timeoutId = setTimeout(() => controller.abort(), REQUEST_TIMEOUT_MS);

    const headers = {
        "User-Agent": USER_AGENT,
        "Accept": "text/html,application/json,*/*",
        "Accept-Language": "en-US,en;q=0.9",
        "Referer": "https://www.tiktok.com/",
    };

    try {
        const resp = await fetch(url, {
            method: "GET",
            headers: headers,
            signal: controller.signal,
        });
        clearTimeout(timeoutId);
        const buffer = Buffer.from(await resp.arrayBuffer());
        return [resp.status, buffer];
    } catch (err) {
        clearTimeout(timeoutId);
        return [0, Buffer.alloc(0)];
    }
}

async function checkAlive(roomId) {
    /**
     * Call webcast/room/check_alive for a single roomId.
     *
     * Endpoint:
     *   https://webcast.tiktok.com/webcast/room/check_alive/?aid=1988&room_ids=<id>
     *
     * Response shape:
     *   { "data": [ { "alive": bool, "room_id": int } ], "status_code": 0, ... }
     *
     * Returns:
     *   true   if data[0].alive is truthy
     *   false  if data[0] exists and alive is falsy
     *   null   on any failure (non-200, JSON decode error, empty data array)
     */
    const url = `https://webcast.tiktok.com/webcast/room/check_alive/?aid=${TT_AID}&room_ids=${roomId}`;
    const [status, body] = await httpGet(url);
    if (status !== 200 || body.length === 0) {
        return null;
    }
    let envelope;
    try {
        envelope = JSON.parse(body.toString("utf8"));
    } catch (err) {
        return null;
    }
    const items = envelope?.data || [];
    if (items.length === 0) {
        return null;
    }
    const first = items[0] || {};
    return Boolean(first.alive);
}

// ---------------------------------------------------------------------------
// main
// ---------------------------------------------------------------------------

async function main(argv) {
    if (argv.length !== 3) {
        process.stderr.write("usage: check_alive.js <room_id>\n");
        return 2;
    }

    const roomId = argv[2].trim();
    if (!roomId || !/^\d+$/.test(roomId)) {
        process.stderr.write(
            `error: invalid room_id (must be numeric): ${JSON.stringify(argv[2])}\n`
        );
        return 2;
    }

    const alive = await checkAlive(roomId);
    if (alive === null) {
        process.stderr.write(
            `error: failed to check room_id ${roomId} ` +
            `(HTTP, parse, or empty response)\n`
        );
        return 2;
    }

    const out = {
        room_id: roomId,
        alive: alive,
        checked_at: nowIso(),
    };
    process.stdout.write(JSON.stringify(out, null, 2) + "\n");
    return alive ? 0 : 1;
}

// ---------------------------------------------------------------------------
// Entry point
// ---------------------------------------------------------------------------

main(process.argv).then(code => process.exit(code)).catch(err => {
    console.error("Unexpected error:", err);
    process.exit(2);
});
