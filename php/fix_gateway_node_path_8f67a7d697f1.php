<?php
// abstraction-provenance: {"artifact_sha256": "d383eaa6641f8a7efb4b2615bd531cce4b99525c5eb0f872555d87aac4a84bc2", "source_sha256": "04518825207cd6ef771c2d840daf0a025f3144f4e384f1d13b46e016570f59df", "target_language": "php"}
// fix_gateway_node_path.sh — portiert nach php
// Quelle: shell, OpenClaw@gateway1:scripts/fix_gateway_node_path.sh
// auch in: OpenClaw@gateway2:scripts/fix_gateway_node_path.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py
// Backup der originalen Service-Datei
$date = date('Ymd_His');
$source = '/etc/systemd/system/openclaw-gateway.service';
$backup = "/etc/systemd/system/openclaw-gateway.service.backup-{$date}";

if (!copy($source, $backup)) {
    die("Fehler beim Erstellen des Backups: {$backup}\n");
}

// Korrektur des Node.js Pfads in der Service-Datei
// Annahme: Node.js ist unter /usr/bin/node verfügbar (wie von 'which node' gezeigt)
$content = file_get_contents($source);
if ($content === false) {
    die("Fehler beim Lesen der Service-Datei: {$source}\n");
}

$updatedContent = str_replace(
    '/home/openclaw/.nvm/versions/node/v22.22.2/bin/node',
    '/usr/bin/node',
    $content
);

if (file_put_contents($source, $updatedContent) === false) {
    die("Fehler beim Schreiben der aktualisierten Service-Datei: {$source}\n");
}

// Service neu laden und neu starten
echo "Reloade Systemd-Daemon...\n";
exec('systemctl daemon-reload', $output, $returnVar);
if ($returnVar !== 0) {
    die("Fehler beim Neuladen des Systemd-Daemons\n");
}

echo "Starte openclaw-gateway neu...\n";
exec('systemctl restart openclaw-gateway', $output, $returnVar);
if ($returnVar !== 0) {
    die("Fehler beim Neustarten des openclaw-gateway Services\n");
}

// Status prüfen
echo "Prüfe Status des openclaw-gateway Services:\n";
exec('systemctl status openclaw-gateway --no-pager', $statusOutput, $returnVar);
foreach ($statusOutput as $line) {
    echo $line . "\n";
}
