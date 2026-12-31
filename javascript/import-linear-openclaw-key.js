#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "7674907413296d58fe899bb2b8697002e788522e330e968a58e508e4c11a482c", "source_sha256": "a8f632b705e82ee3f3dfc00972780ca43fc083d62c1b5cbe9de55545118c0768", "target_language": "javascript"}
// import-linear-openclaw-key.py — portiert nach javascript
// Quelle: python, Manager: import-linear-openclaw-key.py
// Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

'use strict';

const { execFileSync } = require('child_process');
const os = require('os');

const value = process.env.IMPORT_LINEAR_OPENCLAW;

if (!value || !value.startsWith('lin_api_')) {
  process.exit('A valid-looking Linear key was not supplied; nothing imported.');
}

try {
  execFileSync('openclaw', ['secrets', 'store', 'set', 'set', 'LINEAR_OPENCLAW_API', '--kind', 'secret', '--allow-host', 'api.linear.app', '--value-file', '-'], {
    input: value,
    encoding: 'utf8',
    maxBuffer: 1024 * 1024 * 1024,
  });
} catch (error) {
  process.exit('Import failed; value withheld.');
}

console.log('Stored LINEAR_OPENCLAW_API with Linear host restriction.');
