<?php
// abstraction-provenance: {"artifact_sha256": "5bbcb5b2d023059029d1420c9230ee215887cfb1f8c753fcf6d9a943f48d77c8", "source_sha256": "b2b002bec47846f7cfa5b0d63d41193bca1173b893884b0339d8263cd9abbc6a", "target_language": "php"}
// check_alive.py — portiert nach php
// Quelle: python, OpenClaw@gateway1:tiktok-monitor/check_alive.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py
/**
 * check_alive.php — One-shot TikTok room liveness check.
 *
 * Part of the separate browser-free tiktok-monitor component.
 * Standalone tool. PHP port of the browser-console check_alive snippet.
 * Takes a numeric room_id, calls webcast/room/check_alive, prints the
 * result as a flat JSON object to stdout.
 *
 * Self-contained: no import of tt_live.php, no shared helpers.
 *
 * Usage:
 *   php check_alive.php <room_id>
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
// Constants — match tt_live.php's values, intentionally duplicated to keep
// this tool standalone. If tt_live.php's constants change, mirror them here.
// ---------------------------------------------------------------------------

const REQUEST_TIMEOUT_SEC = 15;
const TT_AID = "1988"; // TikTok webcast app id

const USER_AGENT = 
    "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 " .
    "(KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36";

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

function now_iso(): string {
    // UTC ISO 8601 with trailing Z, second precision.
    return gmdate("Y-m-d\TH:i:s\Z");
}

function http_get(string $url): array {
    /**
     * GET a URL via cURL. Returns [status, body].
     * Returns [0, ''] on URL/network/timeout errors.
     */
    $headers = [
        "User-Agent: " . USER_AGENT,
        "Accept: text/html,application/json,*/*",
        "Accept-Language: en-US,en;q=0.9",
        "Referer: https://www.tiktok.com/",
    ];

    $ch = curl_init();
    curl_setopt_array($ch, [
        CURLOPT_URL => $url,
        CURLOPT_HTTPHEADER => $headers,
        CURLOPT_RETURNTRANSFER => true,
        CURLOPT_TIMEOUT => REQUEST_TIMEOUT_SEC,
        CURLOPT_FOLLOWLOCATION => true,
        CURLOPT_MAXREDIRS => 5,
        CURLOPT_SSL_VERIFYPEER => true,
        CURLOPT_USERAGENT => USER_AGENT,
    ]);

    $body = curl_exec($ch);
    $status = curl_getinfo($ch, CURLINFO_HTTP_CODE);

    if ($body === false || curl_errno($ch)) {
        curl_close($ch);
        return [0, ""];
    }

    curl_close($ch);
    return [$status, $body];
}

function check_alive(string $roomId): ?bool {
    /**
     * Call webcast/room/check_alive for a single room_id.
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
    $url = "https://webcast.tiktok.com/webcast/room/check_alive/?aid=" . TT_AID . "&room_ids=" . urlencode($roomId);
    [$status, $body] = http_get($url);

    if ($status !== 200 || !$body) {
        return null;
    }

    $envelope = json_decode($body, true);
    if (json_last_error() !== JSON_ERROR_NONE) {
        return null;
    }

    $items = $envelope["data"] ?? [];
    if (!$items) {
        return null;
    }

    $first = $items[0] ?? [];
    return !empty($first["alive"]);
}

// ---------------------------------------------------------------------------
// main
// ---------------------------------------------------------------------------

function main(array $argv): int {
    if (count($argv) !== 2) {
        fwrite(STDERR, "usage: check_alive.php <room_id>\n");
        return 2;
    }

    $roomId = trim($argv[1]);
    if (!$roomId || !ctype_digit($roomId)) {
        fwrite(STDERR, "error: invalid room_id (must be numeric): " . var_export($argv[1], true) . "\n");
        return 2;
    }

    $alive = check_alive($roomId);
    if ($alive === null) {
        fwrite(STDERR, "error: failed to check room_id $roomId (HTTP, parse, or empty response)\n");
        return 2;
    }

    $out = [
        "room_id" => $roomId,
        "alive" => $alive,
        "checked_at" => now_iso(),
    ];

    echo json_encode($out, JSON_PRETTY_PRINT | JSON_UNESCAPED_UNICODE) . "\n";
    return $alive ? 0 : 1;
}

exit(main($argv));
