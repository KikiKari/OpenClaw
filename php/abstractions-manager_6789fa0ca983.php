<?php
// abstraction-provenance: {"artifact_sha256": "235425ab03bd05f16a31522e16a66ab8f233b05eeef374eb807ad9a7fb7f188f", "source_sha256": "76a9327ec4d8b7b9abcabfcbbbf89350cb4a3a4fdc0c949a0b343fe059dc87a8", "target_language": "php"}
// abstractions-manager.sh — portiert nach php
// Quelle: shell, OpenClaw@gateway2:scripts/abstractions-manager.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py
declare(strict_types=1);

// Führe das externe Skript mit denselben Argumenten aus
$script = '/home/openclaw/.openclaw/scripts/abstractions-manager-cron.sh';
$args = $argv ?? [];
array_shift($args); // Entferne den Skriptnamen

// Baue den Befehl zusammen
$command = escapeshellcmd($script) . ' ' . implode(' ', array_map('escapeshellarg', $args));

// Führe den Befehl aus und leite alle Ausgaben direkt weiter
$returnCode = null;
passthru($command, $returnCode);

// Beende mit dem gleichen Exit-Code wie das aufgerufene Skript
exit($returnCode ?? 0);
?>
