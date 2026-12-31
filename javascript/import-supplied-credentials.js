#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "cb9b77645769f92af1fba9bc261343698aca1f3ab763f4063bbe1f04fe59795c", "source_sha256": "bd89903a646c30ca13daa56aed045df7e71e454a63acb059c94617066ae79fee", "target_language": "javascript"}
// import-supplied-credentials.py — portiert nach javascript
// Quelle: python, Manager: import-supplied-credentials.py
// Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

/**
 * Imports missing, explicitly named credentials from the supplied attachment.
 */
import { execFileSync } from 'node:child_process';
import { readFile } from 'node:fs/promises';
import { join } from 'node:path';
import { dirname, fileURLToPath } from 'node:url';

const __dirname = dirname(fileURLToPath(import.meta.url));
const source = join(__dirname, '..', 'media', 'inbound', 'openclaw-staged-4a0f3da0-ea5e-41ad-8527-5aa869e3cd3c', 'input-pasted-text-1794659088476---c114e4ae-c1fe-4fd6-af63-306d179bafb7.txt');

const needed = new Set(['NVIDIA_CODEX_KEY', 'GH_CODEX_PAT', 'OPENAI_ADMIN', 'TAILSCALE_ADMIN', 'VERCEL_KEY', 'VERCEL_CODEX']);
const entries = new Map();
const admin = [];

for (const line of (await readFile(source, 'utf8')).split('\n')) {
  const m = line.match(/^\s*([A-Z][A-Z0-9_]*)\s*[=:]\s*("[^"\n]*")\s*$/);
  if (!m) continue;
  const [, name, value] = m;
  if (needed.has(name)) entries.set(name, value);
  else if (name === 'CLAUDE_ADMIN') admin.push(value);
}

if (admin.length !== 2 || admin[0] === admin[1]) {
  process.exit('Ambiguous Claude admin credentials; no import performed.');
}
entries.set('CLAUDE_ADMIN', admin[0]);
entries.set('CLAUDE_SERVICE_ACCOUNT', admin[1]);

if (new Set(entries.keys()).toString() !== [...needed, 'CLAUDE_ADMIN', 'CLAUDE_SERVICE_ACCOUNT'].sort().join(',')) {
  process.exit('A named source credential is missing; no import performed.');
}

const payload = [...entries.entries()]
  .sort(([name]) => name)
  .map(([name, value]) => `${name}=${value}`)
  .join('\n') + '\n';

try {
  execFileSync('openclaw', ['secrets', 'store', 'import', '--from', '-', '--kind', 'secret', '--yes'], {
    input: payload,
    encoding: 'utf8',
    maxBuffer: 1024 * 1024 * 64,
  });
} catch (error) {
  process.exit('Import failed; credential values withheld.');
}

process.stdout.write('Imported: ' + [...entries.keys()].sort().join(', '));
process.stdout.write('\n');
