#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "623ae74699ae29d471b64e8ad2b8a8fc6c7a26cc6038d630437a67502d1ca4ef", "source_sha256": "8f5a5e68e254cb61f7209ea2a2d8e7ddce24d7df9e5b9b9fcb7af1b525ec5215", "target_language": "javascript"}
// run.sh — portiert nach javascript
// Quelle: shell, Manager: run.sh
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

'use strict';

const { execFileSync } = require('child_process');
const path = require('path');
const os = require('os');

const OPENROUTER_API_KEY = process.env.OPENROUTER_API_KEY;
const GITHUB_TOKEN = process.env.GITHUB_TOKEN;

if (!OPENROUTER_API_KEY) {
  throw new Error('OPENROUTER_API_KEY fehlt');
}

if (!GITHUB_TOKEN) {
  throw new Error('GITHUB_TOKEN fehlt');
}

const DEFAULT_INTERVAL_SECONDS = 43200;
const interval = Number(process.env.ABSTRACTIONS_INTERVAL_SECONDS ?? DEFAULT_INTERVAL_SECONDS);

if (!Number.isInteger(interval) || interval <= 0) {
  process.stderr.write('Ungültiges Laufintervall\n');
  process.exit(1);
}

process.on('SIGINT', () => process.exit(0));
process.on('SIGTERM', () => process.exit(0));

const managerPath = path.join(os.homedir(), 'app', 'ABSTRACTIONS_MANAGER.py');

function runManager() {
  try {
    execFileSync('python3', [managerPath], { stdio: 'ignore' });
    return true;
  } catch {
    process.stderr.write('Abstraction-Manager-Lauf fehlgeschlagen; Zustand bleibt erhalten\n');
    return false;
  }
}

let lastExitCode = 0;

function main() {
  const result = runManager();
  if (result) {
    process.stdout.write('Abstraction-Manager-Lauf abgeschlossen\n');
  }
  return result;
}

main();
