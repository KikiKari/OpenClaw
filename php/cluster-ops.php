<?php
// abstraction-provenance: {"artifact_sha256": "5ae8c7a0314efb3a45647bee23f112e9d45d2be863082dd773e7d477eec1702f", "source_sha256": "0ddf6eb5c981851b5be274e42b67906239d67dd8aa2d938e70eea7372f07c614", "target_language": "php"}
// cluster-ops.sh — portiert nach php
// Quelle: shell, OpenClaw@main:examples/cluster-ops.sh
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py
// OpenClaw cluster operations — health check, restart, log tail

$NODES = explode(' ', $_ENV['OPENCLAW_NODES'] ?? 'localhost:8080 localhost:8081');
$TIMEOUT = 5;

function usage() {
    global $argv;
    fwrite(STDERR, "Usage: {$argv[0]} [health|restart|logs]\n");
    exit(1);
}

function health() {
    global $NODES, $TIMEOUT;
    $ok = 0;
    $fail = 0;
    
    foreach ($NODES as $node) {
        $url = "http://$node/health";
        $context = stream_context_create([
            'http' => [
                'timeout' => $TIMEOUT,
                'method' => 'GET',
                'ignore_errors' => true
            ]
        ]);
        
        $result = @file_get_contents($url, false, $context);
        $statusCode = 0;
        if (isset($http_response_header)) {
            $statusCode = intval(substr($http_response_header[0], 9, 3));
        }
        
        if ($result !== false && $statusCode >= 200 && $statusCode < 300) {
            echo "  OK    $node\n";
            $ok++;
        } else {
            echo "  FAIL  $node\n";
            $fail++;
        }
    }
    
    echo "--- $ok OK / $fail FAIL\n";
    exit($fail === 0 ? 0 : 1);
}

function restart() {
    global $NODES;
    
    foreach ($NODES as $node) {
        echo "Restarting $node...\n";
        $url = "http://$node/admin/restart";
        $context = stream_context_create([
            'http' => [
                'method' => 'POST',
                'ignore_errors' => true
            ]
        ]);
        
        $result = @file_get_contents($url, false, $context);
        if ($result === false) {
            echo "  WARNING: $node did not respond\n";
        }
    }
}

function logs($nodeArg = null) {
    global $NODES;
    
    $node = $nodeArg ?: $NODES[0];
    echo "Streaming logs from $node (Ctrl+C to stop)...\n";
    
    $url = "http://$node/logs/stream";
    $context = stream_context_create([
        'http' => [
            'method' => 'GET'
        ]
    ]);
    
    $stream = fopen($url, 'r', false, $context);
    if ($stream) {
        while (!feof($stream)) {
            echo fread($stream, 8192);
            flush();
        }
        fclose($stream);
    }
}

$command = $argv[1] ?? 'health';

switch ($command) {
    case 'health':
        health();
        break;
    case 'restart':
        restart();
        break;
    case 'logs':
        $nodeArg = $argv[2] ?? null;
        logs($nodeArg);
        break;
    default:
        usage();
}
