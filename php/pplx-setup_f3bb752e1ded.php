<?php
// abstraction-provenance: {"artifact_sha256": "85543f1e6cbcde326bbc674d4ee38fa6e4472bf6ee10bb3def4f2516298601c9", "source_sha256": "d32ac11e0dc05ad59745834c2a59aec92d846417b8f7f07d0d21d66ae469c743", "target_language": "php"}
// pplx-setup.sh — portiert nach php
// Quelle: shell, OpenClaw@main:scripts/pplx-tools/pplx-setup.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py
// One-time (idempotent): make sure the Perplexity VS Code extension daemon can
// find a Chromium. The daemon uses its OWN bundled patchright, which pins a
// specific chromium revision; install exactly that revision.

$extpr = trim(shell_exec('ls -d "$HOME"/.vscode-remote/extensions/nskha.perplexity-vscode-*/dist/node_modules/patchright 2>/dev/null | sort -V | tail -1') ?? '');

if (empty($extpr)) {
    echo "[setup] extension patchright not found — is the Perplexity extension installed?\n";
    exit(0);
}

$exp = trim(shell_exec("node -e \"const {chromium}=require('$extpr');console.log(chromium.executablePath())\" 2>/dev/null") ?? '');

if (!empty($exp) && is_executable($exp)) {
    echo "[setup] daemon browser already present: $exp\n";
    exit(0);
}

echo "[setup] installing matching chromium for the extension daemon (expected: " . ($exp ?: 'unknown') . ")...\n";
shell_exec("node \"$extpr/cli.js\" install chromium");
echo "[setup] done.\n";
?>
