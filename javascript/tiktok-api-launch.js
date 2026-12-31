#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "bc028e5cfc00ff911a17c4a0535cfa08977723c5a946272c6b845f455ea0cc82", "source_sha256": "072969e1b74e8cfaaa56104b38ef147c111ed633046506b6b538440187e1b7a7", "target_language": "javascript"}
// tiktok-api-launch.sh — portiert nach javascript
// Quelle: shell, Manager: tiktok-api-launch.sh
// Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

import { existsSync } from 'fs';
import { fileURLToPath } from 'url';
import { dirname, resolve } from 'path';

const __filename = fileURLToPath(import.meta.url);
const __dirname = dirname(__filename);

const WORKDIR = '/home/openclaw/.openclaw/workspace/tiktok-live-app';

try {
  if (!existsSync(WORKDIR)) {
    console.error(`Working dir ${WORKDIR} not found`);
    process.exit(1);
  }

  const appPyPath = resolve(WORKDIR, 'app.py');
  const serverJsPath = resolve(WORKDIR, 'server.js');
  const indexJsPath = resolve(WORKDIR, 'index.js');

  if (existsSync(appPyPath)) {
    require('child_process').execSync('/usr/bin/python3', {
      stdio: 'inherit',
      cwd: WORKDIR
    });
  } else if (existsSync(serverJsPath)) {
    require('child_process').execSync('/usr/bin/node', {
      stdio: 'inherit',
      cwd: WORKDIR,
      args: ['server.js']
    });
  } else if (existsSync(indexJsPath)) {
    require('child_process').execSync('/usr/bin/node', {
      stdio: 'inherit',
      cwd: WORKDIR,
      args: ['index.js']
    });
  } else {
    console.error(`No supported entrypoint (app.py, server.js, index.js) found in ${WORKDIR}`);
    process.exit(2);
  }
} catch (error) {
  process.exit(1);
}
