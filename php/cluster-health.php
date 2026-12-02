<?php
// abstraction-provenance: {"artifact_sha256": "886b9504300186bdfcae73112fee7ec6c6e8004347164033c66a31317e72f73f", "source_sha256": "ec46d2422a1951b63649349b697bfc9daa2ecb303d4ee7467faac94de87c4ab8", "target_language": "php"}
// cluster-health.pl — portiert nach php
// Quelle: perl5, OpenClaw@main:examples/cluster-health.pl
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py
// OpenClaw Cluster Health Summary (PHP Port)

// Define node statuses as an associative array
$statuses = [
    'node1' => 200,
    'node2' => 200,
    'node3' => 503,
    'node4' => 200
];

function report($statuses) {
    foreach ($statuses as $node => $code) {
        echo "node " . $node . " -> HTTP " . $code . "\n";
    }
}

function availability($statuses) {
    $total = count($statuses);
    $ok_count = 0;
    
    foreach ($statuses as $code) {
        if ($code == 200) {
            $ok_count++;
        }
    }
    
    if ($total == 0) {
        return 0;
    }
    
    return intval(100 * $ok_count / $total);
}

function main() {
    global $statuses;
    
    report($statuses);
    $p = availability($statuses);
    echo "cluster availability: " . $p . " %\n";
}

main();

?>
