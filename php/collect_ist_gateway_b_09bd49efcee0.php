<?php
// abstraction-provenance: {"artifact_sha256": "a827edcd7b0a7c94b97b165f6ee6b6742907d4c1da401dff27d564bc3f0de138", "source_sha256": "da890cc26fb848b78b6a85373d6cfa4e08f6e7c2002921e1c0247960b8b361d7", "target_language": "php"}
// collect_ist_gateway_b.sh — portiert nach php
// Quelle: shell, OpenClaw@gateway2:scripts/collect_ist_gateway_b.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py
$baseDir = getenv('HOME') . '/.openclaw';
$outDir = $baseDir . '/workspace/vscode';

// Zeitstempel generieren
$nowUtc = gmdate('Y-m-d\TH:i:s\Z');
$nowLocal = date('Y-m-d H:i:s T');
$ts = date('Ymd-His');

// Ausgabeverzeichnis erstellen
if (!file_exists($outDir)) {
    mkdir($outDir, 0777, true);
}

// Dateipfade definieren
$istFile = $outDir . '/IST-ZUSTAND_GATEWAY-B_NODE7.md';
$invFile = $outDir . '/ARTEFAKT-INVENTAR_GATEWAY-B_NODE7.md';
$cfgFile = $outDir . '/OPENCLAW-CONFIG-SNAPSHOT_GATEWAY-B_NODE7.md';
$envFile = $outDir . '/ENV-STATUS_GATEWAY-B_NODE7.md';
$runFile = $outDir . '/RUN-' . $ts . '.md';

$openclawJson = $baseDir . '/openclaw.json';
$envDot = $baseDir . '/.env';
$envSystemd = $baseDir . '/gateway.systemd.env';
$vscodeDir = $baseDir . '/.vscode';

// Systeminformationen sammeln
$hostnameFqdn = trim(shell_exec('hostname -f 2>/dev/null || hostname')) ?: gethostname();
$hostnameShort = gethostname();
$arch = php_uname('m');
$kernel = php_uname('r');
$osPretty = '';
if (file_exists('/etc/os-release')) {
    $lines = file('/etc/os-release', FILE_IGNORE_NEW_LINES);
    foreach ($lines as $line) {
        if (strpos($line, 'PRETTY_NAME=') === 0) {
            $osPretty = trim(substr($line, 13), '"');
            break;
        }
    }
}
$ipv4All = trim(shell_exec('hostname -I 2>/dev/null | xargs')) ?: '';

// Öffentliche IP ermitteln
$publicIp = '';
$cmdPublicIp = 'timeout 4 curl -4 -s ifconfig.me 2>/dev/null';
$publicIp = trim(shell_exec($cmdPublicIp)) ?: '(nicht ermittelt)';

// Tailscale IP ermitteln
$tailscaleIp = '';
$cmdTailscaleIp = 'timeout 4 tailscale ip -4 2>/dev/null | head -n1';
$tailscaleIp = trim(shell_exec($cmdTailscaleIp)) ?: '(nicht ermittelt)';

// Versionsinformationen
$openclawVer = trim(shell_exec('openclaw --version 2>/dev/null')) ?: '(nicht ermittelt)';
$nodeVer = trim(shell_exec('node -v 2>/dev/null')) ?: '(nicht ermittelt)';

// IST-Zustand Datei erstellen
$istContent = <<<EOF
# IST-Zustand: Gateway B / Node 7

Stand (lokal): {$nowLocal}  
Stand (UTC): {$nowUtc}

## 1) Identität & System

- Gateway: **B**
- Node: **7**
- Hostname (short): `{$hostnameShort}`
- Hostname (FQDN): `{$hostnameFqdn}`
- Architektur: `{$arch}`
- Kernel: `{$kernel}`
- OS: `{$osPretty}`
- IPv4 (lokal): `{$ipv4All}`
- Public IPv4: `{$publicIp}`
- Tailscale IPv4: `{$tailscaleIp}`
- OpenClaw Version: `{$openclawVer}`
- Node.js Version: `{$nodeVer}`

## 2) Arbeitsverzeichnisse

- Basis: `{$baseDir}`
- Funktionell VSCode: `{$vscodeDir}`
- Workspace Doku: `{$outDir}`

## 3) Kernartefakte (Existenz)

- `{$openclawJson}`: {file_exists($openclawJson) ? 'vorhanden' : 'fehlt'}
- `{$envDot}`: {file_exists($envDot) ? 'vorhanden' : 'fehlt'}
- `{$envSystemd}`: {file_exists($envSystemd) ? 'vorhanden' : 'fehlt'}
- `{$baseDir}/plugins/installs.json`: {file_exists($baseDir . '/plugins/installs.json') ? 'vorhanden' : 'fehlt'}
- `{$baseDir}/plugin-skills`: {file_exists($baseDir . '/plugin-skills') ? 'vorhanden' : 'fehlt'}

## 4) Hinweis

Diese Datei wird bei jedem Lauf neu geschrieben.
Zusätzlich wird ein Laufprotokoll als `RUN-*.md` erzeugt.
EOF;

file_put_contents($istFile, $istContent);

// Artefakt-Inventar Datei erstellen
ob_start();

echo "# Artefakt-Inventar: Gateway B / Node 7\n";
echo "\n";
echo "Stand: {$nowLocal}\n";
echo "\n";
echo "## Top-Level in ~/.openclaw\n";
echo "\n";
echo '```text' . "\n";
if (is_dir($baseDir)) {
    $files = scandir($baseDir);
    foreach ($files as $file) {
        if ($file !== '.' && $file !== '..') {
            echo $file . "\n";
        }
    }
}
echo '```' . "\n";
echo "\n";
echo "## ~/.openclaw/.vscode\n";
echo "\n";
echo '```text' . "\n";
if (is_dir($vscodeDir)) {
    echo shell_exec('ls -la ' . escapeshellarg($vscodeDir));
} else {
    echo "(nicht vorhanden)\n";
}
echo '```' . "\n";
echo "\n";
echo "## plugin-skills/\n";
echo "\n";
echo '```text' . "\n";
if (is_dir($baseDir . '/plugin-skills')) {
    $skillFiles = scandir($baseDir . '/plugin-skills');
    foreach ($skillFiles as $file) {
        if ($file !== '.' && $file !== '..') {
            echo $file . "\n";
        }
    }
} else {
    echo "(nicht vorhanden)\n";
}
echo '```' . "\n";
echo "\n";
echo "## openclaw.json Backups\n";
echo "\n";
echo '```text' . "\n";
$backupFiles = glob($baseDir . '/openclaw.json.bak*');
if (!empty($backupFiles)) {
    foreach ($backupFiles as $backup) {
        echo basename($backup) . "\n";
    }
} else {
    echo "(keine gefunden)\n";
}
echo '```' . "\n";

$invContent = ob_get_clean();
file_put_contents($invFile, $invContent);

// OpenClaw Config Snapshot Datei erstellen
ob_start();

echo "# OpenClaw Config Snapshot: Gateway B / Node 7\n";
echo "\n";
echo "Stand: {$nowLocal}\n";
echo "\n";
echo "## Schlüsselpositionen (grep)\n";
echo "\n";
echo '```text' . "\n";
if (file_exists($openclawJson)) {
    $content = file_get_contents($openclawJson);
    $lines = explode("\n", $content);
    $pattern = '/("gateway"|"session"|"dmScope"|"auth"|"secrets"|"tools"|"plugins"|"profile"|"alsoAllow"|"denyCommands")/';
    foreach ($lines as $lineNum => $line) {
        if (preg_match($pattern, $line)) {
            echo ($lineNum + 1) . ': ' . $line . "\n";
        }
    }
} else {
    echo "openclaw.json fehlt\n";
}
echo '```' . "\n";
echo "\n";
echo "## Ausschnitt gateway/session/auth (ungefiltert, betriebsnah)\n";
echo "\n";
echo '```json' . "\n";
if (file_exists($openclawJson)) {
    $lines = file($openclawJson, FILE_IGNORE_NEW_LINES);
    $start = 579; // 0-basiert, entspricht Zeile 580
    $end = 779;  // 0-basiert, entspricht Zeile 780
    for ($i = $start; $i <= $end && $i < count($lines); $i++) {
        echo $lines[$i] . "\n";
    }
} else {
    echo "{ \"error\": \"openclaw.json fehlt\" }\n";
}
echo '```' . "\n";

$cfgContent = ob_get_clean();
file_put_contents($cfgFile, $cfgContent);

// ENV-Status Datei erstellen
ob_start();

echo "# ENV-Status: Gateway B / Node 7\n";
echo "\n";
echo "Stand: {$nowLocal}\n";
echo "\n";
echo "## Dateien\n";
echo "\n";
echo '```text' . "\n";
if (file_exists($envDot) || file_exists($envSystemd)) {
    if (file_exists($envDot)) {
        echo shell_exec('ls -la ' . escapeshellarg($envDot));
    }
    if (file_exists($envSystemd)) {
        echo shell_exec('ls -la ' . escapeshellarg($envSystemd));
    }
}
echo '```' . "\n";
echo "\n";
echo "## .env (vollständig, ungefiltert)\n";
echo "\n";
echo '```dotenv' . "\n";
if (file_exists($envDot)) {
    echo file_get_contents($envDot);
} else {
    echo "# .env fehlt\n";
}
echo '```' . "\n";
echo "\n";
echo "## gateway.systemd.env (vollständig, ungefiltert)\n";
echo "\n";
echo '```dotenv' . "\n";
if (file_exists($envSystemd)) {
    echo file_get_contents($envSystemd);
} else {
    echo "# gateway.systemd.env fehlt\n";
}
echo '```' . "\n";

$envContent = ob_get_clean();
file_put_contents($envFile, $envContent);

// Laufprotokoll Datei erstellen
$runContent = <<<EOF
# Laufprotokoll Gateway B / Node 7

- Zeit (lokal): {$nowLocal}
- Zeit (UTC): {$nowUtc}
- Script: {$_SERVER['SCRIPT_FILENAME']}

## Erzeugte Dateien

- IST-ZUSTAND_GATEWAY-B_NODE7.md
- ARTEFAKT-INVENTAR_GATEWAY-B_NODE7.md
- OPENCLAW-CONFIG-SNAPSHOT_GATEWAY-B_NODE7.md
- ENV-STATUS_GATEWAY-B_NODE7.md

EOF;

file_put_contents($runFile, $runContent);

// Erfolgsmeldung ausgeben
echo "OK: IST-Zustand erfasst.\n";
echo "Ausgabeordner: {$outDir}\n";
echo "Dateien:\n";

if (is_dir($outDir)) {
    $files = scandir($outDir);
    foreach ($files as $file) {
        if ($file !== '.' && $file !== '..') {
            echo "- {$file}\n";
        }
    }
}

?>
