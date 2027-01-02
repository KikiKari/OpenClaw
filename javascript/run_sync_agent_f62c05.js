#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "e62fae7c452b8085fbac456231825df73451c856d26f2754d5078a8f8eeb9f15", "source_sha256": "f62c05806bb6c0b32b571b5a2dc2e87d9b7a68e819dda36da75b6f76ffa478ce", "target_language": "javascript"}
// run_sync_agent.sh — portiert nach javascript
// Quelle: shell, Manager: run_sync_agent.sh
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

// abstraction-provenance: {"artifact_sha256": "de9900f7c490c9960f8408cdfb5e50c0313d73cef8c322b2db312f8b6e9f980c", "source_sha256": "f0a06da41ce49899ff38006fbb000208dc616b2b3aa7114e02d1872712549a43", "target_language": "javascript"}
// run_sync_agent.py — portiert nach JavaScript
// Quelle: python, gateway-workspace
// Erzeugt: 2026-11-15 durch ABSTRACTIONS_MANAGER.py

'use strict';

const { spawn } = require('child_process');
const fs = require('fs');
const os = require('os');
const path = require('path');

const SRC = '/workspace/skills/clawhub-git-sync-agent/scripts/sync_agent.py';
const TEMP_SRC = path.join(os.tmpdir(), 'run_sync_agent.js');

function main() {
  if (!fs.existsSync(SRC)) {
    console.error(`Fehler: Quelldatei nicht gefunden: ${SRC}`);
    process.exit(1);
  }

  const tempSrc = fs.readFileSync(SRC, 'utf8')
    .replace('/home/openclaw/.openclaw/workspace', '/workspace');

  fs.writeFileSync(TEMP_SRC, tempSrc);

  const pythonPath = process.env.PYTHONPATH || '/workspace/scripts';
  const python = spawn('python3', [tempSrc, ...process.argv.slice(2)], {
    env: { ...process.env, PYTHONPATH: `${pythonPath}:${process.env.PYTHONPATH || ''}` },
    stdio: 'inherit',
  });

  python.on('exit', (code) => process.exit(code));
}

main();
