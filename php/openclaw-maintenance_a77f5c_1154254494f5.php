<?php
// abstraction-provenance: {"artifact_sha256": "54cd6ca4a5a5c19d6787ce60b753569b494de82f4916a467b7ddc2aa52b856a0", "source_sha256": "a77f5c2629fe7fafac268cfbf2f0b3e77a194322aee8f9c06967eb6c33db043e", "target_language": "php"}
// openclaw-maintenance.sh — portiert nach php
// Quelle: shell, OpenClaw@gateway2:scripts/openclaw-maintenance.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py
$openclaw_bin = getenv('OPENCLAW_BIN') ?: ($_SERVER['HOME'] ?? '/tmp') . '/.local/bin/openclaw';

if (!file_exists($openclaw_bin) || !is_executable($openclaw_bin)) {
    fwrite(STDERR, "ERROR: OpenClaw binary not found: $openclaw_bin\n");
    exit(1);
}

echo "Using OpenClaw: " . shell_exec("$openclaw_bin --version");

// === 1. Service-/Config-Drift ===
shell_exec("$openclaw_bin doctor");

// === 2. Plugin-Stage (Registry refresh only; updates are explicit/manual) ===
shell_exec("$openclaw_bin plugins registry --refresh");
if (getenv('RUN_PLUGIN_UPDATE') === '1') {
    shell_exec("$openclaw_bin plugins update --all");
} else {
    echo "Skipping plugin update. Run with RUN_PLUGIN_UPDATE=1 to enable.\n";
}

// === 3. Tasks ===
shell_exec("$openclaw_bin tasks maintenance --apply");

// === 4. Sessions – alle Agents auf einmal ===
shell_exec("$openclaw_bin sessions cleanup --enforce --all-agents");

// === 5. Memory – status/index decken alle Agents ab ===
shell_exec("$openclaw_bin memory status --deep --fix");
shell_exec("$openclaw_bin memory index --force");

// === 6. Memory promote – MUSS pro Agent ===
foreach (['main', 'knecht', 'docs', 'ops-hub', 'cron'] as $agent) {
    shell_exec("$openclaw_bin memory promote --apply --agent $agent");
}

// === 7. Secrets ===
shell_exec("$openclaw_bin secrets reload");
