<?php
// abstraction-provenance: {"artifact_sha256": "e555779b5b815fdba1f653ed495b1de648841b0545288899b747a855b3de0aef", "source_sha256": "580708ba8136a21db9caeff52911141c9a4f2ed6daed6f9b9dacaaf4beae3f0b", "target_language": "php"}
// setup-xvfb-node2.sh — portiert nach php
// Quelle: shell, OpenClaw@gateway1:scripts/setup-xvfb-node2.sh
// auch in: OpenClaw@gateway2:scripts/setup-xvfb-node2.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py
// Xvfb Setup für Node 2 (Netcup VPS)
// Erstellt: 2026-04-09

echo "=== Xvfb + Chromium Setup für Node 2 ===\n";

// Update & Install
exec('sudo apt-get update', $output, $return);
if ($return !== 0) {
    fwrite(STDERR, "Fehler bei apt-get update\n");
    exit(1);
}

$packages = [
    'xvfb',
    'chromium-browser',
    'chromium-chromedriver',
    'fonts-liberation',
    'libappindicator3-1',
    'libasound2',
    'libatk-bridge2.0-0',
    'libatk1.0-0',
    'libcups2',
    'libgtk-3-0',
    'libnspr4',
    'libnss3',
    'libxss1',
    'xdg-utils'
];

$cmd = 'sudo apt-get install -y ' . implode(' ', $packages);
exec($cmd, $output, $return);
if ($return !== 0) {
    fwrite(STDERR, "Fehler bei der Paketinstallation\n");
    exit(1);
}

// Xvfb Systemd Service erstellen
$serviceContent = <<< 'EOF'
[Unit]
Description=X Virtual Framebuffer
After=network.target

[Service]
Type=simple
User=openclaw
ExecStart=/usr/bin/Xvfb :99 -screen 0 1920x1080x24 -ac +extension GLX +render -noreset
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF;

$file = '/etc/systemd/system/xvfb.service';
$tempFile = tempnam(sys_get_temp_dir(), 'xvfb');
file_put_contents($tempFile, $serviceContent);

exec("sudo cp {$tempFile} {$file}", $output, $return);
unlink($tempFile);

if ($return !== 0) {
    fwrite(STDERR, "Fehler beim Schreiben des Systemd-Service\n");
    exit(1);
}

// Service aktivieren
exec('sudo systemctl daemon-reload', $output, $return);
if ($return !== 0) {
    fwrite(STDERR, "Fehler bei systemctl daemon-reload\n");
    exit(1);
}

exec('sudo systemctl enable xvfb', $output, $return);
if ($return !== 0) {
    fwrite(STDERR, "Fehler bei systemctl enable xvfb\n");
    exit(1);
}

exec('sudo systemctl start xvfb', $output, $return);
if ($return !== 0) {
    fwrite(STDERR, "Fehler bei systemctl start xvfb\n");
    exit(1);
}

echo "=== Xvfb läuft auf DISPLAY :99 ===\n";
echo "Chromium Version:\n";
exec('chromium-browser --version 2>&1', $output, $return);
if ($return === 0) {
    echo implode(' ', $output) . "\n";
} else {
    echo "Chromium nicht gefunden\n";
}

echo "=== Setup abgeschlossen ===\n";
?>
