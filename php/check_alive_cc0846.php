<?php
// abstraction-provenance: {"artifact_sha256": "e8a457da8cff05d8a7dfc2f0f02b5605499ccb6f9fc1256f339ceb3181a0a79d", "source_sha256": "cc0846b5b7cd039e07cf8556c16bf6203d0b3f74068f6f2da7f81cc273bbf377", "target_language": "php"}
// check_alive.py — portiert nach php
// Quelle: python, OpenClaw@gateway2:tiktok-monitor/check_alive.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py
/**
 * check_alive.php — One-shot TikTok room liveness check.
 *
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
    /*
     * GET a URL via cURL. Returns [status, body_bytes].
     * Returns [0, ''] on URL/network/timeout errors.
     */
    $headers = [
        "User-Agent: " . USER_AGENT,
        "Accept: text/html,application/json,*/*",
        "Accept-Language: en-US,en;q=0.9",
        "Referer: https://www.tiktok.com/",
    ];

    $ch = curl_init();
    curl_setopt($ch, CURLOPT_URL, $url);
    curl_setopt($ch, CURLOPT_HTTPHEADER, $headers);
    curl_setopt($ch, CURLOPT_RETURNTRANSFER, true);
    curl_setopt($ch, CURLOPT_TIMEOUT, REQUEST_TIMEOUT_SEC);
    curl_setopt($ch, CURLOPT_FOLLOWLOCATION, true);
    curl_setopt($ch, CURLOPT_MAXREDIRS, 5);

    $body = curl_exec($ch);
    $status = curl_getinfo($ch, CURLINFO_HTTP_CODE);

    if (curl_errno($ch)) {
        curl_close($ch);
        return [0, ""];
    }

    curl_close($ch);
    return [$status, $body ?: ""];
}

function check_alive(string $room_id): ?bool {
    /*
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
    $url = "https://webcast.tiktok.com/webcast/room/check_alive/?aid=" . TT_AID . "&room_ids=" . urlencode($room_id);
    [$status, $body] = http_get($url);

    if ($status !== 200 || $body === "") {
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
    if (!is_array($first)) {
        return null;
    }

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

    $room_id = trim($argv[1]);
    if ($room_id === "" || !ctype_digit($room_id)) {
        fwrite(STDERR, "error: invalid room_id (must be numeric): " . var_export($argv[1], true) . "\n");
        return 2;
    }

    $alive = check_alive($room_id);
    if ($alive === null) {
        fwrite(STDERR, "error: failed to check room_id {$room_id} (HTTP, parse, or empty response)\n");
        return 2;
    }

    $out = [
        "room_id"    => $room_id,
        "alive"      => $alive,
        "checked_at" => now_iso(),
    ];

    echo json_encode($out, JSON_PRETTY_PRINT | JSON_UNESCAPED_UNICODE) . "\n";
    return $alive ? 0 : 1;
}

exit(main($argv));
