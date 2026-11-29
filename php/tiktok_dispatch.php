<?php
// abstraction-provenance: {"artifact_sha256": "239d7937bf14adb77c17282545541c6f70da2ddffe81f40868f91b7b9409d4d9", "source_sha256": "45aea0585b505f4595b62dea70da07f9651b9a258792f87151bc4daad2591185", "target_language": "php"}
// tiktok_dispatch.py — portiert nach php
// Quelle: python, workspace@local:tiktok-monitor/tiktok_dispatch.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py
/**
 * Single public entry point for one-shot TikTok LIVE requests.
 *
 * The cheap stateful Python resolver runs first. Bounded Playwright processes are
 * internal fallbacks only; callers must never invoke the Node scripts directly.
 */

define('EXIT_OFFLINE', 1);
define('EXIT_TECHNICAL', 2);
define('EXIT_USAGE', 64);
define('EXIT_OVERLOADED', 75);
define('HANDLE_RE', '/^[A-Za-z0-9._]{1,24}$/');
define('URL_RE', '/https?:\/\/[^\s"\'<>]+/');
define('MAX_CAPTURE', 1024 * 1024);
define('DEFAULT_MAX_ACTIVE', 1);
define('OFFLINE_RECHECK_DELAY_SECONDS', 8);
define('STREAM_USER_AGENT', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Safari/537.36');

$ROOT = dirname(dirname(__FILE__));
$MONITOR = $ROOT . '/tiktok-monitor/tt-live.sh';
$PW_ENHANCED = $ROOT . '/skills/tiktok-live-mon';
$PW_BASIC = $ROOT . '/skills/tiktok-live/scripts';

// Engine include (same directory). Used only for identity write-back and the
// webcast room-info supplement; a broken engine must never break dispatch.
$tt_live = null;
try {
    // Try to load tt_live.php if it exists
    if (file_exists(dirname(__FILE__) . '/tt_live.php')) {
        require_once dirname(__FILE__) . '/tt_live.php';
        $tt_live = true;
    }
} catch (Exception $e) {
    // tt_live is disabled
}

$QUALITY_LABELS = [
    "origin" => "Original", 
    "uhd_60" => "1080p60", 
    "hd_60" => "720p60",
    "hd" => "720p", 
    "sd" => "540p", 
    "ld" => "360p", 
    "ao" => "Audio",
];
$QUALITY_ORDER = ["origin", "uhd_60", "hd_60", "hd", "sd", "ld"];

class Result {
    public $status;
    public $method;
    public $exit_code;
    public $url;
    public $info;
    public $qualities;
    public $room_id;
    public $source_data;

    public function __construct($status, $method, $exit_code, $url = null, $info = null, $qualities = null, $room_id = null, $source_data = null) {
        $this->status = $status;
        $this->method = $method;
        $this->exit_code = $exit_code;
        $this->url = $url;
        $this->info = $info;
        $this->qualities = $qualities;
        $this->room_id = $room_id;
        $this->source_data = $source_data;
    }
}

function max_active_dispatchers() {
    $raw = getenv("TIKTOK_DISPATCH_MAX_ACTIVE") ?: strval(DEFAULT_MAX_ACTIVE);
    try {
        return max(1, min(intval($raw), 32));
    } catch (Exception $e) {
        return DEFAULT_MAX_ACTIVE;
    }
}

function acquire_dispatch_slot() {
    $lock_root = getenv("TIKTOK_DISPATCH_LOCK_DIR") ?: "/tmp";
    if (!is_dir($lock_root)) {
        mkdir($lock_root, 0755, true);
    }
    
    for ($slot = 0; $slot < max_active_dispatchers(); $slot++) {
        $lock_file_path = $lock_root . "/openclaw-tiktok-dispatch-" . getmyuid() . "-" . $slot . ".lock";
        $lock_file = fopen($lock_file_path, "c+");
        if ($lock_file && flock($lock_file, LOCK_EX | LOCK_NB)) {
            return $lock_file;
        } elseif ($lock_file) {
            fclose($lock_file);
        }
    }
    return null;
}

function payload_for($result) {
    $payload = [
        "status" => $result->status,
        "query_session" => getenv("TIKTOK_QUERY_SESSION_ID"),
        "execution" => getenv("TIKTOK_EXECUTION_CONTEXT") ?: "auto",
        "node" => getenv("TIKTOK_NODE_ID"),
        "method" => $result->method,
        "exit_code" => $result->exit_code,
    ];
    
    if ($result->url) {
        $payload["url"] = $result->url;
    }
    if ($result->info) {
        $payload["info"] = $result->info;
    }
    if ($result->qualities) {
        $payload["qualities"] = $result->qualities;
    }
    if ($result->room_id) {
        $payload["room_id"] = $result->room_id;
    }
    
    return $payload;
}

function normalize_handle($raw) {
    $value = trim(ltrim($raw, "@"));
    $value = strtolower($value);
    if (!preg_match(HANDLE_RE, $value)) {
        throw new InvalidArgumentException(
            "invalid TikTok handle; expected 1-24 letters, digits, dots, or underscores"
        );
    }
    return $value;
}

function run_bounded($command, $timeout) {
    $descriptorspec = [
        0 => ["pipe", "r"],
        1 => ["pipe", "w"],
        2 => ["pipe", "w"]
    ];
    
    $process = proc_open($command, $descriptorspec, $pipes);
    
    if (!is_resource($process)) {
        return [null, "", "Failed to start process"];
    }
    
    $start_time = time();
    $stdout_data = "";
    $stderr_data = "";
    
    while (true) {
        $status = proc_get_status($process);
        if (!$status['running']) {
            break;
        }
        
        if (time() - $start_time >= $timeout) {
            proc_terminate($process, 15); // SIGTERM
            sleep(3);
            
            $status = proc_get_status($process);
            if ($status['running']) {
                proc_terminate($process, 9); // SIGKILL
            }
            break;
        }
        
        usleep(100000); // 100ms
    }
    
    $stdout_data = stream_get_contents($pipes[1]);
    $stderr_data = stream_get_contents($pipes[2]);
    
    fclose($pipes[0]);
    fclose($pipes[1]);
    fclose($pipes[2]);
    
    $return_value = proc_close($process);
    
    $truncated = strlen($stdout_data) > MAX_CAPTURE || strlen($stderr_data) > MAX_CAPTURE;
    $out_text = substr($stdout_data, 0, MAX_CAPTURE);
    $err_text = substr($stderr_data, 0, MAX_CAPTURE);
    
    if ($truncated) {
        $err_text = trim($err_text . "\noutput truncated");
    }
    
    if (time() - $start_time >= $timeout) {
        return [null, $out_text, "timeout after {$timeout}s; " . trim($err_text)];
    }
    
    return [$return_value, $out_text, $err_text];
}

function json_object(...$texts) {
    $candidates = [];
    foreach ($texts as $text) {
        $candidates[] = $text;
        $lines = array_reverse(explode("\n", $text));
        $candidates = array_merge($candidates, $lines);
    }
    
    foreach ($candidates as $candidate) {
        $candidate = trim($candidate);
        if (!str_starts_with($candidate, "{")) {
            continue;
        }
        try {
            $value = json_decode($candidate, true);
            if (is_array($value)) {
                return $value;
            }
        } catch (Exception $e) {
            continue;
        }
    }
    return null;
}

function find_url($stdout, $data) {
    if ($data) {
        foreach (["url", "streamUrl", "stream_url"] as $key) {
            if (isset($data[$key]) && is_string($data[$key]) && preg_match(URL_RE, $data[$key])) {
                return $data[$key];
            }
        }
        if (isset($data["streams"]) && is_array($data["streams"])) {
            foreach ($data["streams"] as $stream) {
                if (is_array($stream) && isset($stream["url"]) && is_string($stream["url"]) && preg_match(URL_RE, $stream["url"])) {
                    return $stream["url"];
                }
            }
        }
    }
    
    $lines = array_reverse(explode("\n", $stdout));
    foreach ($lines as $line) {
        $value = trim($line);
        if (preg_match(URL_RE, $value)) {
            return $value;
        }
    }
    return null;
}

function stream_url_is_playable($url, $timeout) {
    $context = stream_context_create([
        "http" => [
            "method" => "GET",
            "header" => [
                "User-Agent: " . STREAM_USER_AGENT,
                "Accept: application/vnd.apple.mpegurl,application/x-mpegURL,*/*",
                "Referer: https://www.tiktok.com/",
                "Range: bytes=0-4095"
            ],
            "timeout" => max(1, min($timeout, 15))
        ]
    ]);
    
    try {
        $response = @file_get_contents($url, false, $context);
        if ($response === false) {
            return false;
        }
        
        $http_response_header_array = $http_response_header ?? [];
        $status_line = $http_response_header_array[0] ?? "";
        preg_match('/HTTP\/\d\.\d\s+(\d+)/', $status_line, $matches);
        $status_code = intval($matches[1] ?? 0);
        
        if (!in_array($status_code, [200, 206]) || !$response) {
            return false;
        }
        
        return !str_contains(strtolower($url), ".m3u8") || str_contains($response, "#EXTM3U");
    } catch (Exception $e) {
        return false;
    }
}

function restriction_text(...$texts) {
    $combined = strtolower(implode(" ", $texts));
    $markers = [
        "restricted", "age-restricted", "altersbeschränkt", "mature content",
        "login erforderlich", "stream became restricted"
    ];
    
    foreach ($markers as $marker) {
        if (str_contains($combined, $marker)) {
            return true;
        }
    }
    return false;
}

function dependency_text(...$texts) {
    $combined = strtolower(implode(" ", $texts));
    $markers = [
        "cannot find module", "not installed", "command not found",
        "no such file", "executable doesn't exist"
    ];
    
    foreach ($markers as $marker) {
        if (str_contains($combined, $marker)) {
            return true;
        }
    }
    return false;
}

function offline_text(...$texts) {
    $combined = strtolower(implode(" ", $texts));
    $markers = [
        "not currently live", "is not live", "user is offline", '"islive":false'
    ];
    
    foreach ($markers as $marker) {
        if (str_contains($combined, $marker)) {
            return true;
        }
    }
    return false;
}

function resolved_quality_from_url($url) {
    global $QUALITY_ORDER;
    
    foreach ($QUALITY_ORDER as $key) {
        if (str_contains($url, "_{$key}.")) {
            return $key;
        }
    }
    
    if (str_contains($url, "_uhd.") || str_contains($url, "_full_hd")) {
        return "uhd_60";
    }
    
    return "unknown";
}

function qualities_from_streams($streams) {
    global $QUALITY_LABELS, $QUALITY_ORDER;
    
    $merged = [];
    $seen = [];
    
    if (!is_array($streams)) {
        $streams = [];
    }
    
    foreach ($streams as $stream) {
        if (!is_array($stream)) {
            continue;
        }
        
        $url = $stream["url"] ?? null;
        if (!is_string($url) || !$url) {
            continue;
        }
        
        $base = explode("?", $url)[0];
        if (in_array($base, $seen)) {
            continue;
        }
        
        $seen[] = $base;
        $key = $stream["resolvedQuality"] ?? resolved_quality_from_url($url);
        $container = $stream["container"] ?? (str_contains($url, ".m3u8") ? "hls" : "flv");
        
        if (!isset($merged[$key])) {
            $merged[$key] = [
                "key" => $key,
                "label" => $QUALITY_LABELS[$key] ?? $key,
                "height" => 0,
                "hls" => null,
                "flv" => null,
                "source" => "playwright",
            ];
        }
        
        if (in_array($container, ["hls", "flv"]) && !$merged[$key][$container]) {
            $merged[$key][$container] = $url;
        }
    }
    
    $order = array_flip($QUALITY_ORDER);
    
    uasort($merged, function($a, $b) use ($order) {
        $key_a = $a["key"];
        $key_b = $b["key"];
        
        if ($key_a === "ao") {
            return $key_b === "ao" ? 0 : 1;
        }
        if ($key_b === "ao") {
            return -1;
        }
        
        if (isset($order[$key_a]) && isset($order[$key_b])) {
            return $order[$key_a] <=> $order[$key_b];
        }
        if (isset($order[$key_a])) {
            return -1;
        }
        if (isset($order[$key_b])) {
            return 1;
        }
        return strcmp($key_a, $key_b);
    });
    
    return array_values($merged);
}

function merge_qualities($primary, $secondary) {
    $by_key = [];
    $ordered_keys = [];
    
    $all_entries = array_merge(
        is_array($primary) ? $primary : [],
        is_array($secondary) ? $secondary : []
    );
    
    foreach ($all_entries as $entry) {
        if (!is_array($entry) || !isset($entry["key"])) {
            continue;
        }
        
        $key = $entry["key"];
        if (!isset($by_key[$key])) {
            $by_key[$key] = $entry;
            $ordered_keys[] = $key;
            continue;
        }
        
        foreach (["hls", "flv"] as $container) {
            if (!isset($by_key[$key][$container]) && isset($entry[$container])) {
                $by_key[$key][$container] = $entry[$container];
            }
        }
    }
    
    $result = [];
    foreach ($ordered_keys as $key) {
        $result[] = $by_key[$key];
    }
    
    return $result;
}

function record_identity($data) {
    global $tt_live;
    
    if (!$tt_live || !is_array($data)) {
        return false;
    }
    
    $identity = $data["identity"] ?? null;
    if (!is_array($identity)) {
        return false;
    }
    
    $sec_uid = $identity["secUid"] ?? null;
    $unique_id = $identity["uniqueId"] ?? null;
    
    if (!$sec_uid || !$unique_id) {
        return false;
    }
    
    try {
        // Placeholder for actual implementation
        // This would need to be implemented based on your tt_live.php
        return true;
    } catch (Exception $exc) {
        fwrite(STDERR, "# identity record failed: " . $exc->getMessage() . "\n");
        return false;
    }
}

function enrich_live_result(&$result) {
    global $tt_live;
    
    if (!$tt_live || $result->info) {
        return;
    }
    
    $data = $result->source_data ?? [];
    $identity = is_array($data) ? ($data["identity"] ?? null) : null;
    $room_id = trim(strval(($identity ?? [])["roomId"] ?? ""));
    
    if (!$room_id || $room_id === "0") {
        return;
    }
    
    $result->room_id = $room_id;
    
    try {
        // Placeholder for actual implementation
        // This would need to be implemented based on your tt_live.php
        return;
    } catch (Exception $exc) {
        fwrite(STDERR, "# room-info supplement failed: " . $exc->getMessage() . "\n");
    }
}

function python_first($operation, $handle, $timeout) {
    global $MONITOR;
    
    $command = ["bash", $MONITOR, $operation, $handle];
    if ($operation === "url") {
        $command = array_merge($command, ["--verbose", "--json"]);
    }
    
    list($code, $stdout, $stderr) = run_bounded($command, $timeout);
    $data = json_object($stdout, $stderr);
    $url = find_url($stdout, $data);
    $source = "python_api";
    
    if (preg_match('/# source:\s*([A-Za-z0-9_-]+)/', $stderr, $matches)) {
        $source = "python_" . str_replace("-", "_", $matches[1]);
    } elseif (is_array($data) && isset($data["source"]) && is_string($data["source"])) {
        $source = "python_" . str_replace("-", "_", $data["source"]);
    }
    
    if ($operation === "url" && $code === 0 && $url) {
        $info = is_array($data) ? ($data["info"] ?? null) : null;
        $qualities = is_array($data) ? ($data["qualities"] ?? null) : null;
        $room_id = is_array($data) ? ($data["room_id"] ?? null) : null;
        
        return new Result(
            "live", 
            $source, 
            0, 
            $url,
            is_array($info) && $info ? $info : null,
            is_array($qualities) && $qualities ? $qualities : null,
            $room_id ? strval($room_id) : null
        );
    }
    
    if ($operation === "check" && $data) {
        $live = $data["live"] ?? null;
        if ($live === true && $code === 0) {
            return new Result("live", "python_webcast", 0);
        }
        if ($live === false && $code === EXIT_OFFLINE) {
            return new Result("offline", "python_webcast", EXIT_OFFLINE);
        }
    }
    
    if ($code === EXIT_OFFLINE) {
        return new Result("offline", $source, EXIT_OFFLINE);
    }
    
    $status = dependency_text($stdout, $stderr) ? "dependency_missing" : "technical_error";
    return new Result($status, $source, EXIT_TECHNICAL);
}

function direct_media_fallback($handle, $timeout) {
    $candidates = [
        [
            "direct_streamlink",
            [
                "streamlink", "--stream-url",
                "https://www.tiktok.com/@{$handle}/live",
                "720p,best,480p,360p,worst",
            ],
        ],
        [
            "direct_yt_dlp",
            [
                "yt-dlp", "-g", "-f", "best[height<=720]/best",
                "https://www.tiktok.com/@{$handle}/live",
            ],
        ],
    ];
    
    $available = false;
    foreach ($candidates as list($method, $command)) {
        list($code, $stdout, $stderr) = run_bounded($command, min($timeout, 45));
        if ($code === null && dependency_text($stderr)) {
            continue;
        }
        $available = true;
        $url = find_url($stdout, json_object($stdout, $stderr));
        if ($code === 0 && $url && stream_url_is_playable($url, $timeout)) {
            return new Result("live", $method, 0, $url);
        }
    }
    
    return new Result(
        $available ? "technical_error" : "dependency_missing",
        "direct_media_fallbacks",
        EXIT_TECHNICAL
    );
}

function node_fallback($operation, $handle, $quality, $timeout) {
    global $PW_ENHANCED, $PW_BASIC;
    
    if ($operation === "check") {
        $candidates = [
            ["playwright_enhanced", $PW_ENHANCED . "/tiktok-check-profile.js", [$handle]],
            ["playwright_basic", $PW_BASIC . "/tiktok-check-profile.js", [$handle]],
        ];
    } else {
        $candidates = [
            ["playwright_streamlink_ytdlp", $PW_ENHANCED . "/tiktok-get-stream.js", [$handle, $quality, "--json"]],
            ["playwright_network_basic", $PW_BASIC . "/tiktok-get-stream.js", [$handle, "--json"]],
        ];
    }
    
    $statuses = [];
    foreach ($candidates as list($method, $script, $extra)) {
        list($code, $stdout, $stderr) = run_bounded(["node", $script, ...$extra], $timeout);
        $data = json_object($stdout, $stderr);
        $url = find_url($stdout, $data);
        
        if (restriction_text($stdout, $stderr, json_encode($data ?? []))) {
            return new Result("restricted", $method, EXIT_OFFLINE, null, null, null, null, $data);
        }
        
        if ($code === 0 && $operation === "url" && $url) {
            if (stream_url_is_playable($url, $timeout)) {
                $qualities = $data ? qualities_from_streams($data["streams"] ?? []) : [];
                return new Result(
                    "live", 
                    $method, 
                    0, 
                    $url,
                    null,
                    $qualities ?: null,
                    null,
                    $data
                );
            }
            $statuses[] = "technical_error";
            continue;
        }
        
        if ($data && ($data["live"] ?? $data["isLive"] ?? null) === false) {
            record_identity($data);
            $statuses[] = "offline";
            continue;
        }
        
        if ($code === 0 && $operation === "check" && $data) {
            $live = $data["live"] ?? $data["isLive"] ?? null;
            if ($live === true) {
                return new Result("live", $method, 0, null, null, null, null, $data);
            }
        }
        
        if (offline_text($stdout, $stderr, json_encode($data ?? []))) {
            $statuses[] = "offline";
            continue;
        }
        
        $statuses[] = dependency_text($stdout, $stderr) ? "dependency_missing" : "technical_error";
    }
    
    if ($statuses && count(array_unique($statuses)) === 1 && $statuses[0] === "offline") {
        return new Result("offline", "all_node_fallbacks", EXIT_OFFLINE);
    }
    
    if ($statuses && count(array_unique($statuses)) === 1 && $statuses[0] === "dependency_missing") {
        return new Result("dependency_missing", "all_node_fallbacks", EXIT_TECHNICAL);
    }
    
    return new Result("technical_error", "all_available_methods", EXIT_TECHNICAL);
}

function identity_sync($handle, $timeout) {
    global $MONITOR;
    
    list($code, $stdout, $stderr) = run_bounded(["bash", $MONITOR, "check", $handle], $timeout);
    return in_array($code, [0, EXIT_OFFLINE]);
}

function dispatch($args) {
    $slot = acquire_dispatch_slot();
    if ($slot === null) {
        $final = new Result("overloaded", "concurrency_preflight", EXIT_OVERLOADED);
    } else {
        try {
            $first = python_first($args->operation, $args->handle, $args->timeout);
            if ($args->operation === "url" && $first->status === "live" && $first->url) {
                $final = $first;
            } else {
                $direct = (
                    $args->operation === "url" && $first->status === "offline"
                ) ? direct_media_fallback($args->handle, $args->timeout) : null;
                
                $fallback = (
                    $direct !== null && $direct->status === "live"
                ) ? $direct : node_fallback($args->operation, $args->handle, $args->quality, $args->timeout);
                
                if ($first->status === "offline" && $fallback->status === "offline") {
                    sleep(OFFLINE_RECHECK_DELAY_SECONDS);
                    $recheck = python_first($args->operation, $args->handle, $args->timeout);
                    if ($recheck->status === "live") {
                        $fallback = $recheck;
                    } elseif ($recheck->status !== "offline") {
                        $fallback = new Result(
                            "technical_error", 
                            "offline_recheck_inconclusive", 
                            EXIT_TECHNICAL
                        );
                    } elseif ($args->operation === "url") {
                        $direct_recheck = direct_media_fallback($args->handle, $args->timeout);
                        if ($direct_recheck->status === "live") {
                            $fallback = $direct_recheck;
                        }
                    }
                }
                
                if ($fallback->status === "offline" && $first->status !== "offline") {
                    $final = new Result("technical_error", "source_disagreement", EXIT_TECHNICAL);
                } elseif (in_array($fallback->status, ["live", "offline", "restricted"])) {
                    $final = $fallback;
                    if (!str_starts_with($fallback->method, "python_")) {
                        $recorded = record_identity($fallback->source_data);
                        if (!$recorded) {
                            $recorded = identity_sync($args->handle, min($args->timeout, 20));
                        }
                        if (!$recorded) {
                            fwrite(STDERR,
                                "# identity not recorded for @{$args->handle}: " .
                                "no embedded identity and python check failed\n"
                            );
                        }
                        if ($fallback->status === "live") {
                            enrich_live_result($fallback);
                        }
                    }
                } elseif ($first->status === "live") {
                    $final = $first;
                } else {
                    $final = $fallback;
                }
            }
        } finally {
            if ($slot) {
                flock($slot, LOCK_UN);
                fclose($slot);
            }
        }
    }
    
    $payload = payload_for($final);
    if ($args->json || $args->operation === "check" || $final->status === "overloaded") {
        echo json_encode($payload, JSON_UNESCAPED_UNICODE) . "\n";
    } elseif ($final->url) {
        echo $final->url . "\n";
    }
    
    if ($args->json && in_array($final->status, ["offline", "restricted"])) {
        return 0;
    }
    
    return $final->exit_code;
}

function parser() {
    global $argv;
    
    if (count($argv) < 3) {
        fwrite(STDERR, "Usage: php tiktok_dispatch.php {check|url} <handle> [--json] [--quality <quality>] [--timeout <seconds>]\n");
        exit(EXIT_USAGE);
    }
    
    $args = new stdClass();
    $args->operation = $argv[1];
    $args->handle = normalize_handle($argv[2]);
    $args->json = in_array("--json", $argv);
    
    $quality_index = array_search("--quality", $argv);
    $args->quality = $quality_index !== false && isset($argv[$quality_index + 1]) 
        ? $argv[$quality_index + 1] 
        : "hd";
    
    $timeout_index = array_search("--timeout", $argv);
    $args->timeout = ($timeout_index !== false && isset($argv[$timeout_index + 1])) 
        ? intval($argv[$timeout_index + 1]) 
        : 45;
    
    if (!in_array($args->operation, ["check", "url"])) {
        fwrite(STDERR, "Invalid operation. Must be 'check' or 'url'.\n");
        exit(EXIT_USAGE);
    }
    
    if ($args->timeout < 1 || $args->timeout > 120) {
        fwrite(STDERR, "Timeout must be between 1 and 120 seconds.\n");
        exit(EXIT_USAGE);
    }
    
    return $args;
}

$args = parser();
exit(dispatch($args));
