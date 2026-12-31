#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "c994cfb41873bd8c06be2d62a362bc2bd9e02562b32e88a2ac85b5f544393e1a", "source_sha256": "f7a76c5c3640a654941302a74483ed8a4f96f262c1a99d2bcf71a750adf4df23", "target_language": "javascript"}
// import-supplied-alternates.py — portiert nach javascript
// Quelle: python, Manager: import-supplied-alternates.py
// Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

/**
 * Imports distinctly labeled alternative credentials from the supplied file.
 */
const fs = require('node:fs');
const path = require('node:path');
const { execFileSync } = require('node:child_process');

const INPUT_FILE = path.join(
  '/home/openclaw/.openclaw/workspace/media/inbound',
  'openclaw-staged-4a0f3da0-ea5e-41ad-8527-5aa869e3cd3c',
  'input-pasted-text-1794659088476---c114e4ae-c1fe-4fd6-af63-306d179bafb7.txt',
);

const patterns = {
  ELEVENLABS_CODEX_API_KEY: /^für codex:\s*(sk_[A-Za-z0-9]+)\s*$/gm,
  GH_CODEX_FINE_GRAINED_PAT: /^Codex=(github_pat_[A-Za-z0-9_]+)\s*$/gm,
  BANANA_TOKEN_ALT: /^ALT BANANA_TOKEN="([^"\n]+)"/gm,
  CLAUDE_SECRET_VAULT: /^claude secret-vault\s*\n([^\s]+)/gm,
  LINEAR_API_ATTACHMENT: /^(lin_api_[A-Za-z0-9]+)\s*$/gm,
  LINEAR_API_ALT: /^Linear_API="([^"\n]+)"/gm,
};

const values = {};
for (const [name, pattern] of Object.entries(patterns)) {
  const matches = [...text.matchAll(pattern)];
  if (matches.length !== 1) {
    throw new Error(`Unable to uniquely identify ${name}; no import performed.`);
  }
  values[name] = matches[0][1];
}

const payload = Object.entries(values)
  .sort(([name]) => name)
  .map(([name, value]) => `${name}=${JSON.stringify(value)}\n`)
  .join('');

execFileSync(
  'openclaw',
  ['secrets', 'store', 'import', '--from', '-', '--kind', 'secret', '--yes'],
  { input: payload, encoding: 'utf8' },
);

console.log('Imported: ' + Object.values(values).sort().join(', '));
