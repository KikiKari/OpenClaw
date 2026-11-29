<?php
// abstraction-provenance: {"artifact_sha256": "b4e5b2ea0421fc17f8fb082a07ee8c4e000c3442cec8a85adda7645c91649131", "source_sha256": "fecaa7522aec9008996f5664c745893f7fb7a2a4a3134a9f2855acde7f79596c", "target_language": "php"}
// extract-tiktok-streamlink.sh — portiert nach php
// Quelle: shell, OpenClaw@gateway2:skills/tiktok-live-mon/scripts/extraction-methods/extract-tiktok-streamlink.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py
// Bounded fallback used by the enhanced extractor. Output is normalized again
// by tiktok-get-stream.js; standalone success must remain URL-only unless
// --json is requested. Exit 75 means preflight overload.
declare(strict_types=1);

function emit_json(array $data): void {
    $keys = ["success", "method", "username", "url", "quality", "author", "title", "error", "timestamp", "status"];
    $payload = [];
    foreach ($keys as $key) {
        if (isset($data[$key]) && $data[$key] !== "") {
            $payload[$key] = $data[$key];
        }
    }
    if (isset($payload["success"])) {
        $payload["success"] = strtolower($payload["success"]) === "true";
    }
    fwrite(STDERR, json_encode($payload, JSON_UNESCAPED_UNICODE) . "\n");
}

function validate_username(string $username): bool {
    return preg_match('/^[A-Za-z0-9._]{1,24}$/', $username) === 1;
}

function validate_quality(string $quality): bool {
    $valid_qualities = ["best", "worst", "original", "1080p60", "720p60", "720p", "540p", "360p", "auto"];
    return in_array($quality, $valid_qualities);
}

function get_load_per_cpu(): float {
    if (function_exists('sys_getloadavg')) {
        $load = sys_getloadavg();
        $cpu_count = intval(shell_exec('nproc') ?: 1);
        return $load[0] / max(1, $cpu_count);
    } else {
        // Fallback if sys_getloadavg is not available
        $load_avg = shell_exec('uptime');
        if (preg_match('/load average: ([0-9.]+)/', $load_avg, $matches)) {
            $load = floatval($matches[1]);
            $cpu_count = intval(shell_exec('nproc') ?: 1);
            return $load / max(1, $cpu_count);
        }
        return 0.0;
    }
}

function command_exists(string $command): bool {
    $which = strtoupper(substr(PHP_OS, 0, 3)) === 'WIN' ? 'where' : 'which';
    return shell_exec("$which $command") !== null;
}

function run_streamlink(string $url, string $selector, bool $json_output = false): array {
    $cmd = "streamlink " . ($json_output ? '--json' : '--stream-url') . " " . escapeshellarg($url) . " " . escapeshellarg($selector) . " 2>/dev/null";
    $output = shell_exec($cmd);
    return [
        'output' => $output,
        'exit_code' => $output === null ? 1 : 0
    ];
}

function parse_streamlink_json(string $json): array {
    $data = json_decode($json, true);
    if (json_last_error() !== JSON_ERROR_NONE) {
        return ['error' => 'invalid json'];
    }

    $url = $data['url'] ?? '';
    $streams = $data['streams'] ?? [];
    
    if (!$url && is_array($streams)) {
        $preferred_keys = array_merge(['best', 'worst'], array_keys($streams));
        foreach ($preferred_keys as $key) {
            if (isset($streams[$key]['url'])) {
                $url = $streams[$key]['url'];
                break;
            }
        }
    }
    
    $metadata = $data['metadata'] ?? [];
    
    return [
        'url' => $url,
        'author' => $metadata['author'] ?? '',
        'title' => $metadata['title'] ?? ''
    ];
}

// Main execution starts here
if ($argc < 2) {
    fwrite(STDERR, "Usage: php script.php <username> [quality] [--json]\n");
    exit(64);
}

$username = ltrim($argv[1], '@');
$quality = $argv[2] ?? 'best';
$json_flag = $argv[3] ?? '';

$timestamp = gmdate('Y-m-d\TH:i:s\Z');

if (!validate_username($username)) {
    emit_json([
        "success" => "false",
        "method" => "streamlink",
        "username" => $username,
        "url" => "",
        "quality" => $quality,
        "author" => "",
        "title" => "",
        "error" => "Invalid TikTok username",
        "timestamp" => $timestamp,
        "status" => "invalid_input"
    ]);
    exit(64);
}

if (!validate_quality($quality)) {
    emit_json([
        "success" => "false",
        "method" => "streamlink",
        "username" => $username,
        "url" => "",
        "quality" => $quality,
        "author" => "",
        "title" => "",
        "error" => "Invalid stream quality",
        "timestamp" => $timestamp,
        "status" => "invalid_input"
    ]);
    exit(64);
}

$load_per_cpu = get_load_per_cpu();
$max_load = getenv('TIKTOK_MAX_LOAD_PER_CPU') ?: 1.5;

if ($load_per_cpu > floatval($max_load)) {
    emit_json([
        "success" => "false",
        "method" => "streamlink",
        "username" => $username,
        "url" => "",
        "quality" => $quality,
        "author" => "",
        "title" => "",
        "error" => "host overloaded",
        "timestamp" => $timestamp,
        "status" => "overloaded"
    ]);
    exit(75);
}

if (!command_exists('streamlink')) {
    emit_json([
        "success" => "false",
        "method" => "streamlink",
        "username" => $username,
        "url" => "",
        "quality" => $quality,
        "author" => "",
        "title" => "",
        "error" => "streamlink not installed",
        "timestamp" => $timestamp,
        "status" => "dependency_missing"
    ]);
    exit(2);
}

$live_url = "https://www.tiktok.com/@{$username}/live";

$selectors = [
    "original" => "origin,uhd_60,hd_60,hd,sd,ld,best,worst",
    "auto" => "best,origin,uhd_60,hd_60,hd,sd,ld,worst",
    "1080p60" => "uhd_60,hd_60,hd,sd,ld,worst",
    "720p60" => "hd_60,hd,sd,ld,worst",
    "720p" => "hd,sd,ld,worst",
    "540p" => "sd,ld,worst",
    "360p" => "ld,worst"
];

$selector = $selectors[$quality] ?? $quality;

$result = run_streamlink($live_url, $selector, true);

if ($result['exit_code'] !== 0 || empty($result['output'])) {
    $fallback_result = run_streamlink($live_url, $selector, false);
    if ($fallback_result['exit_code'] !== 0 || empty($fallback_result['output'])) {
        emit_json([
            "success" => "false",
            "method" => "streamlink",
            "username" => $username,
            "url" => "",
            "quality" => $quality,
            "author" => "",
            "title" => "",
            "error" => "streamlink failed or no stream found",
            "timestamp" => $timestamp,
            "status" => "offline"
        ]);
        exit(1);
    }
    
    $url = trim($fallback_result['output']);
    if ($json_flag === "--json") {
        emit_json([
            "success" => "true",
            "method" => "streamlink",
            "username" => $username,
            "url" => $url,
            "quality" => $quality,
            "author" => "",
            "title" => "",
            "error" => "",
            "timestamp" => $timestamp,
            "status" => "live"
        ]);
    } else {
        echo $url . "\n";
    }
    exit(0);
}

$parsed = parse_streamlink_json($result['output']);

if (isset($parsed['error'])) {
    emit_json([
        "success" => "false",
        "method" => "streamlink",
        "username" => $username,
        "url" => "",
        "quality" => $quality,
        "author" => "",
        "title" => "",
        "error" => "invalid streamlink JSON",
        "timestamp" => $timestamp,
        "status" => "technical_error"
    ]);
    exit(2);
}

$url = $parsed['url'] ?? '';
$author = $parsed['author'] ?? '';
$title = $parsed['title'] ?? '';

if (empty($url)) {
    emit_json([
        "success" => "false",
        "method" => "streamlink",
        "username" => $username,
        "url" => "",
        "quality" => $quality,
        "author" => $author,
        "title" => $title,
        "error" => "could not extract stream URL",
        "timestamp" => $timestamp,
        "status" => "offline"
    ]);
    exit(1);
}

if ($json_flag === "--json") {
    emit_json([
        "success" => "true",
        "method" => "streamlink",
        "username" => $username,
        "url" => $url,
        "quality" => $quality,
        "author" => $author,
        "title" => $title,
        "error" => "",
        "timestamp" => $timestamp,
        "status" => "live"
    ]);
} else {
    echo $url . "\n";
}
?>
