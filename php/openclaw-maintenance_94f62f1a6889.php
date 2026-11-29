<?php
// abstraction-provenance: {"artifact_sha256": "8f649b06f016cb5a7591655f5d416a27fe044f7aa1ab89df4a043e561f1037e1", "source_sha256": "2a9ca592fdc915cfb281aa77dde9f07ffd3de83ce5abb8d87c77d46668d75dd6", "target_language": "php"}
// openclaw-maintenance.sh — portiert nach php
// Quelle: shell, OpenClaw@gateway1:scripts/openclaw-maintenance.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py
// === 1. Service-/Config-Drift ===
exec('openclaw doctor', $output, $return_var);
if ($return_var !== 0) {
    echo "Error executing 'openclaw doctor'\n";
}

// === 2. Plugin-Stage (aktive Varianten, NICHT plugins doctor) ===
exec('openclaw plugins registry --refresh', $output, $return_var);
if ($return_var !== 0) {
    echo "Error executing 'openclaw plugins registry --refresh'\n";
}

exec('openclaw plugins update --all', $output, $return_var);
if ($return_var !== 0) {
    echo "Error executing 'openclaw plugins update --all'\n";
}

// === 3. Tasks ===
exec('openclaw tasks maintenance --apply', $output, $return_var);
if ($return_var !== 0) {
    echo "Error executing 'openclaw tasks maintenance --apply'\n";
}

// === 4. Sessions – alle Agents auf einmal ===
exec('openclaw sessions cleanup --enforce --all-agents', $output, $return_var);
if ($return_var !== 0) {
    echo "Error executing 'openclaw sessions cleanup --enforce --all-agents'\n";
}

// === 5. Memory – status/index decken alle Agents ab ===
exec('openclaw memory status --deep --fix', $output, $return_var);
if ($return_var !== 0) {
    echo "Error executing 'openclaw memory status --deep --fix'\n";
}

exec('openclaw memory index --force', $output, $return_var);
if ($return_var !== 0) {
    echo "Error executing 'openclaw memory index --force'\n";
}

// === 6. Memory promote – MUSS pro Agent ===
$agents = ['main', 'knecht', 'docs', 'ops-hub', 'cron'];
foreach ($agents as $agent) {
    exec("openclaw memory promote --apply --agent " . escapeshellarg($agent), $output, $return_var);
    if ($return_var !== 0) {
        echo "Error executing 'openclaw memory promote --apply --agent $agent'\n";
    }
}

// === 7. Secrets ===
exec('openclaw secrets reload', $output, $return_var);
if ($return_var !== 0) {
    echo "Error executing 'openclaw secrets reload'\n";
}

?>
