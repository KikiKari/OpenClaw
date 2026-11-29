<?php
// abstraction-provenance: {"artifact_sha256": "3485e61946d59ff7a45678d2839583405f4f572b039ed6c1fe57cbc8dba1130c", "source_sha256": "b00f64d55d344bbcc351ae7ade12137f0d9293b556aa0881ede43bef5bcb778b", "target_language": "php"}
// extract-tiktok-yt-dlp.sh — portiert nach php
// Quelle: shell, OpenClaw@gateway2:skills/tiktok-live-mon/scripts/extraction-methods/extract-tiktok-yt-dlp.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py
// Bounded fallback used by the enhanced extractor. Temporary files are cleaned
// on every exit and output is normalized again by tiktok-get-stream.js.
// Standalone overload exits 75 before yt-dlp starts.

declare(strict_types=1);

function emit_json(array $data): void {
    $keys = ["success", "method", "username", "url", "format", "error", "timestamp", "status"];
    $payload = [];
    foreach ($keys as $key) {
        if (isset($data[$key]) && $data[$key] !== "") {
            $payload[$key] = $data[$key];
        }
    }
    if (isset($payload["success"])) {
        $payload["success"] = strtolower($payload["success"]) === "true";
    }
    echo json_encode($payload, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES) . "\n";
}

function validate_username(string $username): bool {
    return preg_match('/^[A-Za-z0-9._]{1,24}$/', $username) === 1;
}

function validate_format(string $format): bool {
    $valid_formats = [
        "hls-origin/hls-pull/hls-uhd_60/hls-hd_60/hls-hd/hls-sd/hls-ld/flv-origin/flv-hd/flv-ld",
        "hls-uhd_60/hls-hd_60/hls-hd/hls-sd/hls-ld/flv-hd/flv-ld",
        "hls-hd_60/hls-hd/hls-sd/hls-ld/flv-hd/flv-ld",
        "hls-hd/hls-sd/hls-ld/flv-hd/flv-sd/flv-ld",
        "hls-sd/hls-ld/flv-sd/flv-ld",
        "hls-ld/flv-ld",
        "hls-origin/hls-hd/hls-sd/hls-ld/hls-pull/flv-origin/flv-hd/flv-ld"
    ];
    return in_array($format, $valid_formats);
}

function get_load_per_cpu(): float {
    $load = sys_getloadavg();
    $cpu_count = max(1, (int) shell_exec('nproc 2>/dev/null || echo 1'));
    return $load[0] / $cpu_count;
}

function run_command(string $command, string &$stdout, string &$stderr): int {
    $descriptorspec = [
        1 => ["pipe", "w"], // stdout
        2 => ["pipe", "w"]  // stderr
    ];
    
    $process = proc_open($command, $descriptorspec, $pipes);
    
    if (!is_resource($process)) {
        return -1;
    }
    
    $stdout = stream_get_contents($pipes[1]);
    fclose($pipes[1]);
    
    $stderr = stream_get_contents($pipes[2]);
    fclose($pipes[2]);
    
    $exit_code = proc_close($process);
    return $exit_code;
}

function main(): void {
    global $argv;
    
    $username = ltrim($argv[1] ?? '', '@');
    $format = $argv[2] ?? 'best';
    $json_flag = $argv[3] ?? '';
    $timestamp = gmdate('Y-m-d\TH:i:s\Z');
    
    if (!validate_username($username)) {
        fwrite(STDERR, "Invalid TikTok username\n");
        exit(64);
    }
    
    if (!validate_format($format)) {
        fwrite(STDERR, "Invalid yt-dlp format\n");
        exit(64);
    }
    
    $load_per_cpu = get_load_per_cpu();
    $max_load = getenv('TIKTOK_MAX_LOAD_PER_CPU') ?: '1.5';
    
    if ($load_per_cpu > (float)$max_load) {
        emit_json([
            "success" => "false",
            "method" => "yt-dlp",
            "username" => $username,
            "url" => "",
            "format" => $format,
            "error" => "host overloaded",
            "timestamp" => $timestamp,
            "status" => "overloaded"
        ]);
        exit(75);
    }
    
    $which_yt_dlp = trim(shell_exec('which yt-dlp 2>/dev/null') ?? '');
    if (empty($which_yt_dlp)) {
        emit_json([
            "success" => "false",
            "method" => "yt-dlp",
            "username" => $username,
            "url" => "",
            "format" => $format,
            "error" => "yt-dlp not installed",
            "timestamp" => $timestamp,
            "status" => "dependency_missing"
        ]);
        exit(2);
    }
    
    $tmp_dir = tempnam(sys_get_temp_dir(), 'tiktok-yt-dlp');
    unlink($tmp_dir);
    mkdir($tmp_dir);
    
    register_shutdown_function(function() use ($tmp_dir) {
        if (file_exists($tmp_dir)) {
            exec("rm -rf " . escapeshellarg($tmp_dir));
        }
    });
    
    $live_url = "https://www.tiktok.com/@{$username}/live";
    $command = sprintf(
        'yt-dlp --no-warnings --dump-single-json --skip-download --format %s %s',
        escapeshellarg($format),
        escapeshellarg($live_url)
    );
    
    $stdout_file = $tmp_dir . '/stdout.json';
    $stderr_file = $tmp_dir . '/stderr.log';
    
    $exit_code = 0;
    $output = [];
    $errors = [];
    
    exec("$command 1>$stdout_file 2>$stderr_file", $output, $exit_code);
    
    if ($exit_code !== 0) {
        $stderr_content = file_get_contents($stderr_file);
        $error_message = substr($stderr_content, 0, 1000);
        
        $status = 'technical_error';
        $code = 2;
        
        if (preg_match('/not currently live|No live cdn found|not available|private video/i', $stderr_content)) {
            $status = 'offline';
            $code = 1;
        }
        
        emit_json([
            "success" => "false",
            "method" => "yt-dlp",
            "username" => $username,
            "url" => "",
            "format" => $format,
            "error" => $error_message,
            "timestamp" => $timestamp,
            "status" => $status
        ]);
        exit($code);
    }
    
    $json_data = json_decode(file_get_contents($stdout_file), true);
    $url = "";
    
    if (isset($json_data['url']) && is_string($json_data['url'])) {
        $candidates = [$json_data['url']];
    } else {
        $candidates = [];
    }
    
    if (isset($json_data['formats']) && is_array($json_data['formats'])) {
        foreach ($json_data['formats'] as $item) {
            if (isset($item['url']) && is_string($item['url'])) {
                $candidates[] = $item['url'];
            }
        }
    }
    
    foreach ($candidates as $value) {
        $low = strtolower($value);
        if (str_starts_with($value, 'https://') && 
            (str_contains($low, '.m3u8') || str_contains($low, '.flv')) && 
            !str_contains($low, 'only_audio=1')) {
            $url = $value;
            break;
        }
    }
    
    if (empty($url)) {
        emit_json([
            "success" => "false",
            "method" => "yt-dlp",
            "username" => $username,
            "url" => "",
            "format" => $format,
            "error" => "could not extract HTTPS video URL",
            "timestamp" => $timestamp,
            "status" => "offline"
        ]);
        exit(1);
    }
    
    if ($json_flag === "--json") {
        emit_json([
            "success" => "true",
            "method" => "yt-dlp",
            "username" => $username,
            "url" => $url,
            "format" => $format,
            "error" => "",
            "timestamp" => $timestamp,
            "status" => "live"
        ]);
    } else {
        echo "$url\n";
    }
}

main();
