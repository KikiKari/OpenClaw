<?php
// abstraction-provenance: {"artifact_sha256": "f4df44f891b4f8856d44cee68e4d9b1b578fb9fc6848d415bf1bfa14b3fd13b3", "source_sha256": "47064dbc7b32c01d57d42222f8cc3ac7caf9c8d82b98029dc5fc6ecb0d32f2c9", "target_language": "php"}
// collect_ist_gateway_a.sh — portiert nach php
// Quelle: shell, OpenClaw@gateway1:scripts/collect_ist_gateway_a.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py
$BASE_DIR = getenv('HOME') . '/.openclaw';
$OUT_DIR = $BASE_DIR . '/workspace/vscode';
$NOW_UTC = gmdate('Y-m-d\TH:i:s\Z');
$NOW_LOCAL = date('Y-m-d H:i:s T');
$TS = date('Ymd-His');

if (!file_exists($OUT_DIR)) {
    mkdir($OUT_DIR, 0755, true);
}

$IST_FILE = $OUT_DIR . '/IST-ZUSTAND_GATEWAY-A_NODE1.md';
$INV_FILE = $OUT_DIR . '/ARTEFAKT-INVENTAR_GATEWAY-A_NODE1.md';
$CFG_FILE = $OUT_DIR . '/OPENCLAW-CONFIG-SNAPSHOT_GATEWAY-A_NODE1.md';
$ENV_FILE = $OUT_DIR . '/ENV-STATUS_GATEWAY-A_NODE1.md';
$RUN_FILE = $OUT_DIR . '/RUN-' . $TS . '.md';

$OPENCLAW_JSON = $BASE_DIR . '/openclaw.json';
$ENV_DOT = $BASE_DIR . '/.env';
$ENV_SYSTEMD = $BASE_DIR . '/gateway.systemd.env';
$VSCODE_DIR = $BASE_DIR . '/.vscode';

function safe_exec($cmd, $default = '') {
    $output = null;
    $return_var = 0;
    @exec($cmd, $output, $return_var);
    return $return_var === 0 ? implode("\n", $output) : $default;
}

$HOSTNAME_FQDN = safe_exec('hostname -f', gethostname());
$HOSTNAME_SHORT = gethostname();
$ARCH = php_uname('m');
$KERNEL = php_uname('r');
$OS_PRETTY = '';
if (file_exists('/etc/os-release')) {
    $lines = file('/etc/os-release', FILE_IGNORE_NEW_LINES);
    foreach ($lines as $line) {
        if (strpos($line, 'PRETTY_NAME=') === 0) {
            $OS_PRETTY = trim(substr($line, 12), '"');
            break;
        }
    }
}
$IPV4_ALL = safe_exec('hostname -I', '');
$PUBLIC_IP = safe_exec('timeout 4 curl -4 -s ifconfig.me', '(nicht ermittelt)');
$TAILSCALE_IP = safe_exec('tailscale ip -4 2>/dev/null | head -n1', '(nicht ermittelt)');
$OPENCLAW_VER = safe_exec('openclaw --version 2>/dev/null', '(nicht ermittelt)');
$NODE_VER = safe_exec('node -v 2>/dev/null', '(nicht ermittelt)');

// IST Zustand
$ist_content = <<<EOM
# IST-Zustand: Gateway A / Node 1

Stand (lokal): {$NOW_LOCAL}  
Stand (UTC): {$NOW_UTC}

## 1) Identitaet & System

- Gateway: **A**
- Node: **1**
- Hostname (short): `{$HOSTNAME_SHORT}`
- Hostname (FQDN): `{$HOSTNAME_FQDN}`
- Architektur: `{$ARCH}`
- Kernel: `{$KERNEL}`
- OS: `{$OS_PRETTY}`
- IPv4 (lokal): `{$IPV4_ALL}`
- Public IPv4: `{$PUBLIC_IP}`
- Tailscale IPv4: `{$TAILSCALE_IP}`
- OpenClaw Version: `{$OPENCLAW_VER}`
- Node.js Version: `{$NODE_VER}`

## 2) Arbeitsverzeichnisse

- Basis: `{$BASE_DIR}`
- Funktionell VSCode: `{$VSCODE_DIR}`
- Workspace Doku: `{$OUT_DIR}`

## 3) Kernartefakte (Existenz)

- `{$OPENCLAW_JSON}`: 
EOM;

$ist_content .= (file_exists($OPENCLAW_JSON) ? "vorhanden\n" : "fehlt\n");
$ist_content .= "- `{$ENV_DOT}`: " . (file_exists($ENV_DOT) ? "vorhanden\n" : "fehlt\n");
$ist_content .= "- `{$ENV_SYSTEMD}`: " . (file_exists($ENV_SYSTEMD) ? "vorhanden\n" : "fehlt\n");
$ist_content .= "- `{$BASE_DIR}/plugins/installs.json`: " . (file_exists("{$BASE_DIR}/plugins/installs.json") ? "vorhanden\n" : "fehlt\n");
$ist_content .= "- `{$BASE_DIR}/plugin-skills`: " . (is_dir("{$BASE_DIR}/plugin-skills") ? "vorhanden\n" : "fehlt\n");

file_put_contents($IST_FILE, $ist_content);

// Inventar
$inv_content = "# Artefakt-Inventar: Gateway A / Node 1\n\n";
$inv_content .= "Stand: {$NOW_LOCAL}\n\n";
$inv_content .= "## Top-Level in ~/.openclaw\n\n";
$inv_content .= '```text' . "\n";
if (is_dir($BASE_DIR)) {
    $items = scandir($BASE_DIR);
    foreach ($items as $item) {
        if ($item !== '.' && $item !== '..') {
            $inv_content .= "$item\n";
        }
    }
}
$inv_content .= "```\n\n";

$inv_content .= "## ~/.openclaw/.vscode\n\n";
$inv_content .= '```text' . "\n";
if (is_dir($VSCODE_DIR)) {
    $files = scandir($VSCODE_DIR);
    foreach ($files as $file) {
        if ($file !== '.' && $file !== '..') {
            $stat = stat($VSCODE_DIR . '/' . $file);
            $size = $stat['size'];
            $mtime = date('M d H:i', $stat['mtime']);
            $inv_content .= sprintf("%-20s %10d %s\n", $file, $size, $mtime);
        }
    }
} else {
    $inv_content .= "(nicht vorhanden)\n";
}
$inv_content .= "```\n\n";

$inv_content .= "## plugin-skills/\n\n";
$inv_content .= '```text' . "\n";
if (is_dir("{$BASE_DIR}/plugin-skills")) {
    $skills = scandir("{$BASE_DIR}/plugin-skills");
    foreach ($skills as $skill) {
        if ($skill !== '.' && $skill !== '..') {
            $inv_content .= "$skill\n";
        }
    }
} else {
    $inv_content .= "(nicht vorhanden)\n";
}
$inv_content .= "```\n\n";

$inv_content .= "## openclaw.json Backups\n\n";
$inv_content .= '```text' . "\n";
$backup_files = glob("{$BASE_DIR}/openclaw.json.bak*");
if ($backup_files) {
    foreach ($backup_files as $file) {
        $inv_content .= basename($file) . "\n";
    }
} else {
    $inv_content .= "(keine gefunden)\n";
}
$inv_content .= "```\n";

file_put_contents($INV_FILE, $inv_content);

// Config Snapshot
$cfg_content = "# OpenClaw Config Snapshot: Gateway A / Node 1\n\n";
$cfg_content .= "Stand: {$NOW_LOCAL}\n\n";
$cfg_content .= "## Schluesselpositionen (grep)\n\n";
$cfg_content .= '```text' . "\n";
if (file_exists($OPENCLAW_JSON)) {
    $content = file_get_contents($OPENCLAW_JSON);
    $lines = explode("\n", $content);
    $pattern = '/"(gateway|session|dmScope|auth|secrets|tools|plugins|profile|alsoAllow|denyCommands)"/';
    foreach ($lines as $num => $line) {
        if (preg_match($pattern, $line)) {
            $cfg_content .= ($num + 1) . ": " . trim($line) . "\n";
        }
    }
} else {
    $cfg_content .= "openclaw.json fehlt\n";
}
$cfg_content .= "```\n\n";

$cfg_content .= "## Ausschnitt gateway/session/auth\n\n";
$cfg_content .= '```json' . "\n";
if (file_exists($OPENCLAW_JSON)) {
    $lines = file($OPENCLAW_JSON);
    $start = 579;
    $end = 779;
    for ($i = $start; $i <= $end && isset($lines[$i]); $i++) {
        $cfg_content .= $lines[$i];
    }
} else {
    $cfg_content .= '{ "error": "openclaw.json fehlt" }' . "\n";
}
$cfg_content .= "```\n";

file_put_contents($CFG_FILE, $cfg_content);

// ENV Status
$env_content = "# ENV-Status: Gateway A / Node 1\n\n";
$env_content .= "Stand: {$NOW_LOCAL}\n\n";
$env_content .= "## Dateien\n\n";
$env_content .= '```text' . "\n";
if (file_exists($ENV_DOT) || file_exists($ENV_SYSTEMD)) {
    if (file_exists($ENV_DOT)) {
        $stat = stat($ENV_DOT);
        $size = $stat['size'];
        $mtime = date('M d H:i', $stat['mtime']);
        $env_content .= sprintf("%-30s %10d %s\n", basename($ENV_DOT), $size, $mtime);
    }
    if (file_exists($ENV_SYSTEMD)) {
        $stat = stat($ENV_SYSTEMD);
        $size = $stat['size'];
        $mtime = date('M d H:i', $stat['mtime']);
        $env_content .= sprintf("%-30s %10d %s\n", basename($ENV_SYSTEMD), $size, $mtime);
    }
}
$env_content .= "```\n\n";

$env_content .= "## .env (vollstaendig)\n\n";
$env_content .= '```dotenv' . "\n";
if (file_exists($ENV_DOT)) {
    $env_content .= file_get_contents($ENV_DOT);
} else {
    $env_content .= "# .env fehlt\n";
}
$env_content .= "```\n\n";

$env_content .= "## gateway.systemd.env (vollstaendig)\n\n";
$env_content .= '```dotenv' . "\n";
if (file_exists($ENV_SYSTEMD)) {
    $env_content .= file_get_contents($ENV_SYSTEMD);
} else {
    $env_content .= "# gateway.systemd.env fehlt\n";
}
$env_content .= "```\n";

file_put_contents($ENV_FILE, $env_content);

// Run File
$run_content = <<<EOM
# Laufprotokoll Gateway A / Node 1

- Zeit (lokal): {$NOW_LOCAL}
- Zeit (UTC): {$NOW_UTC}
- Script: collect_ist_gateway_a.php

## Erzeugte Dateien

- IST-ZUSTAND_GATEWAY-A_NODE1.md
- ARTEFAKT-INVENTAR_GATEWAY-A_NODE1.md
- OPENCLAW-CONFIG-SNAPSHOT_GATEWAY-A_NODE1.md
- ENV-STATUS_GATEWAY-A_NODE1.md
EOM;

file_put_contents($RUN_FILE, $run_content);

echo "OK: IST-Zustand erfasst.\n";
$files = scandir($OUT_DIR);
foreach ($files as $file) {
    if ($file !== '.' && $file !== '..') {
        echo "- $file\n";
    }
}

?>
