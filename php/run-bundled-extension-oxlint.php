<?php
// abstraction-provenance: {"artifact_sha256": "5a0d290ae4d19fff0a9f068ad97e0c22bf2156e06e66abf2573d241cf31f87a0", "source_sha256": "d5650cfb8db68c031d8713854213c5cf622d344b7896036c45c4dbb2560b1314", "target_language": "php"}
// run-bundled-extension-oxlint.mjs — portiert nach php
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/run-bundled-extension-oxlint.mjs
// Erzeugt: 2026-12-25 durch ABSTRACTIONS_MANAGER.py
require_once __DIR__ . '/lib/run-extension-oxlint.php';

runExtensionOxlint([
    'roots' => ['extensions'],
    'toolName' => 'oxlint-bundled-extensions',
    'lockName' => 'oxlint-bundled-extensions',
    'tempDirPrefix' => 'openclaw-bundled-extension-oxlint-',
    'emptyMessage' => 'No bundled extension files found.',
]);
