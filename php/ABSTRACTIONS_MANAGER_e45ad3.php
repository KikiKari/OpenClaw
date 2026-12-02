<?php
// abstraction-provenance: {"artifact_sha256": "a9b740e2f9c65857215bad7c600d38ccbd24597af669e2d0eb9993c7260e8558", "source_sha256": "e45ad3f76644881e552858a435e133f2d7b303ae118b2ff872c4de7845436b6c", "target_language": "php"}
// ABSTRACTIONS_MANAGER.py — portiert nach php
// Quelle: python, OpenClaw@gateway2:ABSTRACTIONS_MANAGER.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py
/**
 * Kompatibilitaetseinstieg fuer den kanonischen Abstractions Manager.
 */

$KANONISCHER_MANAGER = '/home/openclaw/.openclaw/workspace/abstractions/ABSTRACTIONS_MANAGER.py';

if (!file_exists($KANONISCHER_MANAGER)) {
    fwrite(STDERR, "Kanonischer Abstractions Manager fehlt: $KANONISCHER_MANAGER\n");
    exit(1);
}

// Führe das Python-Skript aus
$command = "python3 " . escapeshellarg($KANONISCHER_MANAGER);
passthru($command, $return_code);
exit($return_code);
?>
