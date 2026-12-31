#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "53be673d0146cc3d7ee12e88b81fc7a54aba3562b2a71498bcfdd04d1f3eb560", "source_sha256": "95615daf15acdd0cdb8f7ee4c511a1482058ef3793d285e75dace6c512c7b768", "target_language": "javascript"}
// docker-setup.sh — portiert nach javascript
// Quelle: shell, Manager: docker-setup.sh
// Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

const path = require('path');
const fs = require('fs');

// Bestimmt das Verzeichnis des aktuellen Skripts
const ROOT_DIR = path.dirname(process.argv[1]);
const SCRIPT_PATH = path.join(ROOT_DIR, 'scripts', 'docker', 'setup.sh');

// Prüft, ob die Datei existiert
if (!fs.existsSync(SCRIPT_PATH)) {
  console.error(`Docker setup script not found at ${SCRIPT_PATH}`);
  process.exit(1);
}

// Führt das Zielskript aus, übergibt alle Argumente
try {
  const { spawn } = require('child_process');
  const child = spawn('/bin/bash', [SCRIPT_PATH, ...process.argv.slice(2)], {
    stdio: 'inherit'
  });

  child.on('error', (err) => {
    console.error('Failed to start the setup script:', err);
    process.exit(1);
  });

  child.on('close', (code) => {
    process.exit(code);
  });
} catch (error) {
  console.error('Error executing setup script:', error);
  process.exit(1);
}
