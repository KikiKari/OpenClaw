<?php
// abstraction-provenance: {"artifact_sha256": "c6b270e7ec60f73fd85f965777ef98c300fb9ba8ba6338953cd9ba2393b57baa", "source_sha256": "0d861748edb257fc44db6425a576fa977cd0d18c0ffb8eefa390f0b87a3116c8", "target_language": "php"}
// pplx-status.sh — portiert nach php
// Quelle: shell, OpenClaw@main:scripts/pplx-tools/pplx-status.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py
// Quick status of the codespace Perplexity daemon session.
$cfg = getenv('PERPLEXITY_CONFIG_DIR') ?: ($_SERVER['HOME'] ?? '') . '/.perplexity-mcp';
$profile = getenv('PERPLEXITY_PROFILE') ?: 'codespace';
$stat = "$cfg/profiles/$profile/daemon-status.json";

if (file_exists($stat)) {
    // Read and pretty-print JSON file
    $jsonContent = file_get_contents($stat);
    $jsonData = json_decode($jsonContent, true);
    if ($jsonData !== null) {
        echo json_encode($jsonData, JSON_PRETTY_PRINT | JSON_UNESCAPED_SLASHES) . "\n";
    } else {
        echo "Invalid JSON in $stat\n";
    }
} else {
    echo "no daemon-status.json at $stat\n";
}

echo "--- recent auth lines ---\n";

$logFile = "$cfg/daemon.log";
if (file_exists($logFile)) {
    $lines = file($logFile, FILE_IGNORE_NEW_LINES);
    if ($lines !== false) {
        // Filter lines matching the patterns (case-insensitive)
        $filteredLines = array_filter($lines, function($line) {
            return preg_match('/Authenticated as user|Account tier|Injected .* cookies|Reinit requested|not-logged-in/i', $line);
        });
        
        // Get last 6 lines
        $lastLines = array_slice($filteredLines, -6);
        
        foreach ($lastLines as $line) {
            echo $line . "\n";
        }
    }
}
?>
