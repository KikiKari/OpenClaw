<?php
// abstraction-provenance: {"artifact_sha256": "6dbd80fe70a583ab962ea9149ee505d384c45d7e9fb9660b6ce800b6c9a981db", "source_sha256": "f0a06da41ce49899ff38006fbb000208dc616b2b3aa7114e02d1872712549a43", "target_language": "php"}
// run_sync_agent.py — portiert nach php
// Quelle: python, workspace@local:scripts/run_sync_agent.py
// Erzeugt: 2026-12-26 durch ABSTRACTIONS_MANAGER.py
/**
 * Launcher: führt sync_agent.php mit Container-Pfaden (/workspace) aus.
 */

$SRC = "/workspace/skills/clawhub-git-sync-agent/scripts/sync_agent.php";

$code = file_get_contents($SRC);

$code = str_replace(
    "/home/openclaw/.openclaw/workspace",
    "/workspace",
    $code
);

$argv = array_merge(array($SRC), $argv);

eval($code);
