# abstraction-provenance: {"artifact_sha256": "73655aa983daa4be2554a58bcc33838257bf4e580f0f7da35a736feb34930113", "source_sha256": "3b9927517aad75abcf1d27d3b40827fd972142596a540cc9b6ca17fc537e6e38", "target_language": "python"}
# npm-update-compat-sidecars.mjs — portiert nach python
# Quelle: javascript, Manager: npm-update-compat-sidecars.mjs
# Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

# -*- coding: utf-8 -*-
NPM_UPDATE_COMPAT_SIDECARS = [
    {
        "path": "dist/extensions/qa-channel/runtime-api.js",
        "content": "// Compatibility stub for older OpenClaw updaters. The QA channel implementation is not packaged.\nexport {};\n",
    },
    {
        "path": "dist/extensions/qa-lab/runtime-api.js",
        "content": "// Compatibility stub for older OpenClaw updaters. The QA lab implementation is not packaged.\nexport {};\n",
    },
]

NPM_UPDATE_COMPAT_SIDECAR_PATHS = set(entry["path"] for entry in NPM_UPDATE_COMPAT_SIDECARS)
