<?php
// abstraction-provenance: {"artifact_sha256": "b526951f6d710ec9482d770d160713e130316ab686cbd7ff1d85b7deab6b5dba", "source_sha256": "8621f6f7e524474de82b3d877ee62bbcbd9fa3b247b69c437b063b71fa995f5a", "target_language": "php"}
// ops-hub-heartbeat.js — portiert nach php
// Quelle: javascript, OpenClaw@gateway1:scripts/ops-hub-heartbeat.js
// auch in: OpenClaw@gateway2:scripts/ops-hub-heartbeat.js
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py
// Aktualisiere den Statusbericht mit aktueller Zeit
$statusPath = __DIR__ . '/../docs/ops-hub/status.md';

function updateHeartbeat() {
    global $statusPath;
    
    // Lese den Inhalt der Datei
    if (!file_exists($statusPath)) {
        fwrite(STDERR, "❌ Konnte status.md nicht finden: $statusPath\n");
        return;
    }
    
    $content = file_get_contents($statusPath);
    if ($content === false) {
        fwrite(STDERR, "❌ Konnte status.md nicht lesen\n");
        return;
    }

    // Aktuelles Datum und Uhrzeit in deutscher Zeitzone
    date_default_timezone_set('Europe/Berlin');
    $now = date('d.m.Y, H:i:s');
    
    // Ersetze die Zeile mit dem Heartbeat
    $updated = preg_replace(
        '/(Letzter Heartbeat:) [^\n]*/',
        '$1 ' . $now,
        $content
    );

    // Schreibe den aktualisierten Inhalt zurück
    if (file_put_contents($statusPath, $updated) === false) {
        fwrite(STDERR, "❌ Konnte status.md nicht schreiben\n");
    } else {
        echo "✅ Heartbeat aktualisiert: $now\n";
    }
}

updateHeartbeat();
