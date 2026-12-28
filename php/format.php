<?php
// abstraction-provenance: {"artifact_sha256": "ab4773b49bdd386b09461e2276cd9222242e40eda6361d006468b198de0d9013", "source_sha256": "ed82b1410f121f3b1436d54099143d7010035ba702c64f21d2669fce9dd3f2ae", "target_language": "php"}
// format.sh — portiert nach php
// Quelle: shell, workspace@local:skills/github-clones/openclaw/Swabble/scripts/format.sh
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py
$root = dirname(__DIR__) . '/';
$config = $root . '.swiftformat';
exec('swiftformat --config ' . escapeshellarg($config) . ' ' . escapeshellarg($root . 'Sources'), $output, $returnCode);
exit($returnCode);
