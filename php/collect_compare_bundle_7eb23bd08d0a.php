<?php
// abstraction-provenance: {"artifact_sha256": "79306a68de45d4637e85965c3861ca9ba1b70679a3429d019fd53e0a0855d708", "source_sha256": "5aa602a80e57cbc63f54485d4cd66e205c54bd9f32bc03434218ff9bd388b3ab", "target_language": "php"}
// collect_compare_bundle.sh — portiert nach php
// Quelle: shell, OpenClaw@gateway1:scripts/collect_compare_bundle.sh
// auch in: OpenClaw@gateway2:scripts/collect_compare_bundle.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py
$ROOT = "/home/openclaw/.openclaw";
$OUT_DIR = "$ROOT/workspace/vscode/compare";
$TRANSFER_DIR = "$OUT_DIR/transfer";
$MD_FILE = "$OUT_DIR/local-gateway-config.md";
$TREE_FILE = "$OUT_DIR/tree.txt";
$BACKUP_FILE = "/home/openclaw/openclaw-backup.tar.gz";
$NOW_LOCAL = date('Y-m-d H:i:s T');
$NOW_UTC = gmdate('Y-m-d\TH:i:s\Z');
$HOST = gethostname();

$OPENCLAW_JSON = "$ROOT/openclaw.json";
$EXEC_APPROVALS_JSON = "$ROOT/exec-approvals.json";
$GATEWAY_SYSTEMD_ENV = "$ROOT/gateway.systemd.env";
$DOT_ENV = "$ROOT/.env";
$CONFIG_DIR = "$ROOT/.config";
$AGENTS_DIR = "$ROOT/agents";

if (!is_dir($OUT_DIR)) {
    mkdir($OUT_DIR, 0777, true);
}
if (!is_dir($TRANSFER_DIR)) {
    mkdir($TRANSFER_DIR, 0777, true);
}

if (!function_exists('shell_exec') || !@shell_exec('which tree')) {
    fwrite(STDERR, "Fehler: 'tree' ist nicht installiert.\n");
    exit(1);
}

function append_file_verbatim($label, $path, $lang = "text") {
    global $MD_FILE;
    $content = "\n## $label\n\nPfad: `$path`\n\n```$lang\n";
    if (file_exists($path)) {
        $content .= file_get_contents($path);
    } else {
        $content .= "[FEHLT] $path";
    }
    $content .= "\n```\n";
    file_put_contents($MD_FILE, $content, FILE_APPEND);
}

function append_env_verbatim() {
    global $MD_FILE;
    $content = "\n## Umgebungsvariablen (env)\n\n```text\n";
    foreach ($_ENV as $key => $value) {
        $content .= "$key=$value\n";
    }
    $content .= "```\n";
    file_put_contents($MD_FILE, $content, FILE_APPEND);
}

function append_dir_files_verbatim($section, $dir) {
    global $MD_FILE;
    $content = "\n## $section\n\n";
    if (!is_dir($dir)) {
        $content .= "[FEHLT] $dir\n";
        file_put_contents($MD_FILE, $content, FILE_APPEND);
        return;
    }
    $content .= "Basisverzeichnis: `$dir`\n";
    file_put_contents($MD_FILE, $content, FILE_APPEND);

    $iterator = new RecursiveIteratorIterator(new RecursiveDirectoryIterator($dir));
    $files = [];
    foreach ($iterator as $file) {
        if ($file->isFile()) {
            $files[] = $file->getPathname();
        }
    }
    sort($files);

    foreach ($files as $f) {
        $file_content = "\n### Datei: `$f`\n\n```text\n";
        $file_content .= file_get_contents($f);
        $file_content .= "\n```\n";
        file_put_contents($MD_FILE, $file_content, FILE_APPEND);
    }
}

$header = "# Lokaler Gateway-Konfigurationsstand\n\nGeneriert: $NOW_LOCAL\nUTC: $NOW_UTC\nHost: $HOST\n\nDiese Datei enthaelt den lokalen Stand mit unveraenderten Inhalten.\n";
file_put_contents($MD_FILE, $header);

append_file_verbatim("openclaw.json", $OPENCLAW_JSON, "json");
append_file_verbatim("exec-approvals.json", $EXEC_APPROVALS_JSON, "json");
append_file_verbatim("gateway.systemd.env", $GATEWAY_SYSTEMD_ENV, "dotenv");
append_file_verbatim(".env", $DOT_ENV, "dotenv");
append_env_verbatim();
append_dir_files_verbatim(".config (alle Dateien rekursiv)", $CONFIG_DIR);
append_dir_files_verbatim("agents (alle Dateien rekursiv)", $AGENTS_DIR);

$output = shell_exec("tree -a -L 6 " . escapeshellarg($ROOT));
file_put_contents($TREE_FILE, $output);

exec("openclaw backup create --output " . escapeshellarg($BACKUP_FILE) . " --verify", $backup_output, $backup_result);
if ($backup_result !== 0) {
    fwrite(STDERR, "Backup-Befehl fehlgeschlagen.\n");
    exit(1);
}

copy($BACKUP_FILE, "$OUT_DIR/" . basename($BACKUP_FILE));

echo "OK\n";
echo "Erzeugt:\n";
echo "- $MD_FILE\n";
echo "- $TREE_FILE\n";
echo "- $BACKUP_FILE\n";
echo "- $TRANSFER_DIR (leer)\n";
