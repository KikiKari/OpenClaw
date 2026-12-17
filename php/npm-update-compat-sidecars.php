<?php
// abstraction-provenance: {"artifact_sha256": "26a652a331ff2a10d421e195e0e39a5b0de8200ffd0c222861e21f0623fca845", "source_sha256": "3b9927517aad75abcf1d27d3b40827fd972142596a540cc9b6ca17fc537e6e38", "target_language": "php"}
// npm-update-compat-sidecars.mjs — portiert nach php
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/lib/npm-update-compat-sidecars.mjs
// Erzeugt: 2026-12-17 durch ABSTRACTIONS_MANAGER.py
define('NPM_UPDATE_COMPAT_SIDECARS', [
    [
        'path' => 'dist/extensions/qa-channel/runtime-api.js',
        'content' => "// Compatibility stub for older OpenClaw updaters. The QA channel implementation is not packaged.\nexport {};\n",
    ],
    [
        'path' => 'dist/extensions/qa-lab/runtime-api.js',
        'content' => "// Compatibility stub for older OpenClaw updaters. The QA lab implementation is not packaged.\nexport {};\n",
    ],
]);

define('NPM_UPDATE_COMPAT_SIDECAR_PATHS', array_fill_keys(array_column(NPM_UPDATE_COMPAT_SIDECARS, 'path'), true));
