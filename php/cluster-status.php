<?php
// abstraction-provenance: {"artifact_sha256": "586748982ac2637b708e1c94480abaf23e3c6eab6ac027dda24b3d764e3b979c", "source_sha256": "4014e0481a6bcdf0b187f24f14803d9cc8965cd80dd501cbf5b9be069c10712a", "target_language": "php"}
// cluster-status.rb — portiert nach php
// Quelle: ruby, OpenClaw@main:examples/cluster-status.rb
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py
$nodes = getenv('OPENCLAW_NODES') ?: 'localhost:8080,localhost:8081';
$NODES = explode(',', $nodes);

function check_node($host, $port) {
    $context = stream_context_create([
        'http' => [
            'timeout' => 3,
            'method' => 'GET'
        ]
    ]);
    
    $url = "http://{$host}:{$port}/health";
    
    try {
        $response = @file_get_contents($url, false, $context);
        if ($response === false) {
            throw new Exception("Connection failed");
        }
        
        $statusCode = 0;
        if (isset($http_response_header)) {
            $statusLine = $http_response_header[0];
            preg_match('/HTTP\/\d\.\d\s+(\d+)/', $statusLine, $matches);
            $statusCode = isset($matches[1]) ? (int)$matches[1] : 0;
        }
        
        return [
            'node' => "{$host}:{$port}",
            'status' => $statusCode,
            'ok' => $statusCode === 200
        ];
    } catch (Exception $e) {
        return [
            'node' => "{$host}:{$port}",
            'status' => 0,
            'ok' => false,
            'error' => $e->getMessage()
        ];
    }
}

$results = [];
foreach ($NODES as $n) {
    $parts = explode(':', $n);
    $host = $parts[0];
    $port = isset($parts[1]) ? $parts[1] : '8080';
    $results[] = check_node($host, $port);
}

foreach ($results as $r) {
    $symbol = $r['ok'] ? '✓' : '✗';
    echo "{$symbol} {$r['node']} — {$r['status']}\n";
}
