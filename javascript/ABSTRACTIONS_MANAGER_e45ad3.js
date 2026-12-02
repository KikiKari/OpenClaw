#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "76f8818b3ed761042d8f93581cc05c9a3183eecbaa8015f15fbf5ce737612d69", "source_sha256": "e45ad3f76644881e552858a435e133f2d7b303ae118b2ff872c4de7845436b6c", "target_language": "javascript"}
// ABSTRACTIONS_MANAGER.py — portiert nach javascript
// Quelle: python, OpenClaw@gateway2:ABSTRACTIONS_MANAGER.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

/** Kompatibilitaetseinstieg fuer den kanonischen Abstractions Manager. */

const path = require('path');
const fs = require('fs');

const KANONISCHER_MANAGER = path.join('/home/openclaw/.openclaw/workspace/abstractions/ABSTRACTIONS_MANAGER.py');

if (require.main === module) {
    if (!fs.existsSync(KANONISCHER_MANAGER) || !fs.statSync(KANONISCHER_MANAGER).isFile()) {
        console.error(`Kanonischer Abstractions Manager fehlt: ${KANONISCHER_MANAGER}`);
        process.exit(1);
    }
    
    // Führe die Python-Datei als Hauptmodul aus
    require('child_process').execSync(`python3 "${KANONISCHER_MANAGER}"`, {
        stdio: 'inherit'
    });
}
