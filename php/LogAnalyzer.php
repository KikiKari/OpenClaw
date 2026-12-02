<?php
// abstraction-provenance: {"artifact_sha256": "e6e4cb238ebe5a141c04e3af7493002a9850b7290a4c9af0a45bbfe60819ea3e", "source_sha256": "ec25e54f5742292c5e08814a4c0a4fcad165fd0f2eee4607e9d5fe063f54f92f", "target_language": "php"}
// LogAnalyzer.fs — portiert nach php
// Quelle: fsharp, OpenClaw@main:examples/LogAnalyzer.fs
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py
// OpenClaw log analyzer (PHP) — parses gateway access logs from stdin

$pattern = '/^(\S+)\s+(INFO|WARN|ERROR)\s+(\S+)\s+(.+)$/';

$counts = [
    'INFO' => 0,
    'WARN' => 0,
    'ERROR' => 0
];

while (($line = fgets(STDIN)) !== false) {
    $line = rtrim($line, "\n");
    if (preg_match($pattern, $line, $matches)) {
        $level = $matches[2];
        $counts[$level]++;
        if ($level === 'ERROR') {
            echo "⚠ {$matches[1]} [{$matches[3]}] {$matches[4]}\n";
        }
    }
}

echo "\n--- Summary ---\n";
foreach (['ERROR', 'INFO', 'WARN'] as $level) {
    echo "$level: {$counts[$level]}\n";
}
