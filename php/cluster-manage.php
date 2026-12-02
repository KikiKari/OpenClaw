<?php
// abstraction-provenance: {"artifact_sha256": "72b6e065d359943372ff54a19d87f7e8028e190a366966b375dc674668cf9a40", "source_sha256": "114fbf96a97520dcaaa500856f24e0a322ef5d74f968eb5c209a1df6a3b39a06", "target_language": "php"}
// cluster-manage.ps1 — portiert nach php
// Quelle: powershell, OpenClaw@main:examples/cluster-manage.ps1
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py
// OpenClaw cluster management — PHP

// CLI arguments
$options = getopt("", ["action::", "nodes::", "timeout::"]);
$action = $options['action'] ?? 'Health';
$nodesInput = $options['nodes'] ?? 'http://localhost:8080,http://localhost:8081';
$timeoutSec = (int)($options['timeout'] ?? 5);

// Parse nodes
$nodes = is_array($nodesInput) ? $nodesInput : explode(',', $nodesInput);

// Validate action
$validActions = ['Health', 'Restart', 'Logs', 'Status'];
if (!in_array($action, $validActions)) {
    fwrite(STDERR, "Invalid action: $action\n");
    exit(1);
}

/**
 * Send HTTP request to a node endpoint
 */
function invokeNodeRequest(string $uri, string $method = 'GET', int $timeout): array {
    $contextOptions = [
        'http' => [
            'method' => $method,
            'timeout' => $timeout,
            'ignore_errors' => true,
        ]
    ];
    
    $context = stream_context_create($contextOptions);
    $response = @file_get_contents($uri, false, $context);
    
    if ($response !== false) {
        $statusCode = 0;
        foreach ($http_response_header as $header) {
            if (preg_match('/HTTP\/\d\.\d\s+(\d+)/', $header, $matches)) {
                $statusCode = (int)$matches[1];
            }
        }
        return ['success' => true, 'statusCode' => $statusCode, 'body' => $response];
    } else {
        $error = error_get_last();
        return ['success' => false, 'statusCode' => 0, 'error' => $error['message'] ?? 'Unknown error'];
    }
}

switch ($action) {
    case 'Health':
        $results = [];
        foreach ($nodes as $node) {
            $url = rtrim($node, '/') . '/health';
            $r = invokeNodeRequest($url, 'GET', $timeoutSec);
            $results[] = [
                'node' => $node,
                'status' => $r['success'] ? 'OK' : 'FAIL',
                'code' => $r['statusCode']
            ];
        }
        
        // Print table
        printf("%-25s %-10s %-10s\n", "Node", "Status", "Code");
        printf("%-25s %-10s %-10s\n", str_repeat("-", 25), str_repeat("-", 10), str_repeat("-", 10));
        foreach ($results as $result) {
            printf("%-25s %-10s %-10d\n", $result['node'], $result['status'], $result['code']);
        }
        
        $failed = array_filter($results, function($r) { return $r['status'] === 'FAIL'; });
        if (count($failed) > 0) {
            fprintf(STDERR, "%d node(s) unreachable\n", count($failed));
            exit(1);
        }
        break;
        
    case 'Restart':
        foreach ($nodes as $node) {
            echo "Restarting $node...\n";
            $url = rtrim($node, '/') . '/admin/restart';
            $r = invokeNodeRequest($url, 'POST', $timeoutSec);
            if ($r['success']) {
                echo "  OK\n";
            } else {
                echo "  WARN: " . $r['error'] . "\n";
            }
        }
        break;
        
    case 'Status':
        foreach ($nodes as $node) {
            $url = rtrim($node, '/') . '/status';
            $r = invokeNodeRequest($url, 'GET', $timeoutSec);
            if ($r['success']) {
                echo "$node: " . $r['body'] . "\n";
            } else {
                echo "$node: " . $r['error'] . "\n";
            }
        }
        break;
}
?>
