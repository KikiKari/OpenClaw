<?php
// abstraction-provenance: {"artifact_sha256": "118911a8353e3011197b6f11f08ff8c8a889cb3b0701aed2e7e638652f5a8a9e", "source_sha256": "1a472288a0369d1ab50d7682ef1fd8fb0f3252b751dcc14dceeea89b1522ec52", "target_language": "php"}
// ABSTRACTIONS_MANAGER.py — portiert nach php
// Quelle: python, OpenClaw@gateway2:skills/script-abstractions-manager/scripts/ABSTRACTIONS_MANAGER.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py
/**
 * Skill-Einstieg fuer den kanonischen Abstractions Manager.
 */

$KANONISCHER_MANAGER = "/home/openclaw/.openclaw/workspace/abstractions/ABSTRACTIONS_MANAGER.py";

if (basename(__FILE__) == basename($_SERVER['SCRIPT_NAME'])) {
    if (!file_exists($KANONISCHER_MANAGER)) {
        exit("Kanonischer Abstractions Manager fehlt: " . $KANONISCHER_MANAGER . "\n");
    }
    
    // Führe die Python-Datei direkt aus
    $command = "python3 " . escapeshellarg($KANONISCHER_MANAGER);
    passthru($command, $return_code);
    exit($return_code);
}
?>
