<?php
// abstraction-provenance: {"artifact_sha256": "1e76cee88e60ec66bf6826e9312daf1049c022f8a6a25b570d5b5fb4e316088c", "source_sha256": "da9f4a716d86edcd44ac04784224125d56fa0437e967c7e89953e14ef6bae22c", "target_language": "php"}
// openclaw-node-autostart-termux.sh — portiert nach php
// Quelle: shell, Manager: openclaw-node-autostart-termux.sh
// Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py
/**
 * OpenClaw Node Mode Autostart für Termux (Node 4 - Redmi Note 11S)
 * Installiert nach: ~/.termux/boot/openclaw-node.php
 * Getestet mit: Termux + Android + OpenClaw
 */

$SESSION = 'openclaw-node';
$LOGFILE = getenv('HOME') . '/.openclaw/node.log';
$GATEWAY = '10.10.0.1';
$PORT = 18789;

// Log-Verzeichnis erstellen
if (!is_dir(dirname($LOGFILE))) {
    mkdir(dirname($LOGFILE), 0755, true);
}

// Prüfen ob tmux Session bereits läuft (tmux ist in Termux verfügbar)
if (shell_exec("tmux has-session -t '$SESSION' 2>/dev/null")) {
    $timestamp = date('Y-m-d H:i:s');
    $message = "[$timestamp] OpenClaw Node läuft bereits in tmux Session '$SESSION'";
    file_put_contents($LOGFILE, $message . PHP_EOL, FILE_APPEND);
    exit(0);
}

// Neue tmux Session erstellen und OpenClaw starten
$sessionCommand = sprintf(
    'tmux new-session -d -s %s -n "node" \'
        while true; do
            echo \'[$(date)] Starting OpenClaw Node Mode...\' | tee -a %s
            
            # Prüfe WireGuard Verbindung
            if ! ping -c 1 -W 3 %s >/dev/null 2>&1; then
                echo \'[$(date)] FEHLER: WireGuard Gateway %s nicht erreichbar!\' | tee -a %s
                echo \'[$(date)] Warte 10 Sekunden...\' | tee -a %s
                sleep 10
                continue
            fi
            
            # OpenClaw Node Mode starten
            openclaw node run --host %s --port %s 2>&1 | tee -a %s
            
            # Wenn der Prozess endet, warte und neustarten
            echo \'[$(date)] OpenClaw beendet. Neustart in 5 Sekunden...\' | tee -a %s
            sleep 5
        done
    \'',
    $SESSION,
    escapeshellarg($LOGFILE),
    escapeshellarg($GATEWAY),
    escapeshellarg($GATEWAY),
    escapeshellarg($LOGFILE),
    escapeshellarg($LOGFILE),
    escapeshellarg($GATEWAY),
    escapeshellarg($PORT),
    escapeshellarg($LOGFILE),
    escapeshellarg($LOGFILE)
);

shell_exec($sessionCommand);

$timestamp = date('Y-m-d H:i:s');
$message = "[$timestamp] OpenClaw Node Autostart aktiviert (tmux Session: $SESSION)";
file_put_contents($LOGFILE, $message . PHP_EOL, FILE_APPEND);

// Optional: tmux attach Hinweis falls interaktiv gestartet
if (stream_isatty(STDOUT)) {
    echo "OpenClaw Node Mode gestartet in tmux Session '$SESSION'";
    echo "Zum Anschauen: tmux attach -t $SESSION";
    echo "Log-Datei: $LOGFILE";
}
