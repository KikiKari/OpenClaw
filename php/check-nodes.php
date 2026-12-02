<?php
// abstraction-provenance: {"artifact_sha256": "1ea2adfc767eca2660fe05866cca1e275d28058995a9a33b23cd64023754e336", "source_sha256": "51f5b34ff6f398ed9eaabc321590a420a098ce02aa3fd8372b46d7bad8523c19", "target_language": "php"}
// check-nodes.ps1 — portiert nach php
// Quelle: powershell, OpenClaw@main:examples/check-nodes.ps1
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py
function check_nodes($nodes = ["http://localhost:8080", "http://localhost:8081"], $timeoutSeconds = 5) {
    foreach ($nodes as $node) {
        $url = "$node/health";
        $context = stream_context_create([
            'http' => [
                'timeout' => $timeoutSeconds,
                'method' => 'GET'
            ]
        ]);
        
        $result = @file_get_contents($url, false, $context);
        
        if ($result !== false) {
            $statusCode = get_http_response_code($http_response_header);
            echo "OK   $node -> $statusCode\n";
        } else {
            $error = error_get_last();
            echo "FAIL $node -> " . ($error ? $error['message'] : 'Unknown error') . "\n";
        }
    }
}

function get_http_response_code($headers) {
    if (is_array($headers)) {
        $statusLine = $headers[0];
        preg_match('/\d{3}/', $statusLine, $matches);
        return isset($matches[0]) ? $matches[0] : 'Unknown';
    }
    return 'Unknown';
}

// Standardwerte wie im PowerShell-Skript
$nodes = ["http://localhost:8080", "http://localhost:8081"];
$timeoutSeconds = 5;

// Prüfung auf Kommandozeilenargumente
if ($argc > 1) {
    $nodes = [];
    for ($i = 1; $i < $argc; $i++) {
        if (strpos($argv[$i], '--timeout=') === 0) {
            $timeoutSeconds = intval(substr($argv[$i], 10));
        } else {
            $nodes[] = $argv[$i];
        }
    }
}

check_nodes($nodes, $timeoutSeconds);

?>
