#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "daa72d2316c101c2f43eab3068d7cd7a55906b12b8e41766704cd90cd151c581", "source_sha256": "cdf5f46c1eb4f1e08b194ba6eb5be7a98a372fa3fb25f81887dc7ac00e6f58b5", "target_language": "javascript"}
// setup-podman.sh — portiert nach javascript
// Quelle: shell, Manager: setup-podman.sh
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

'use strict';

const { dirname, join, existsSync } = require('node:path');
const { fileURLToPath } = require('node:url');
const { execFileSync } = require('node:child_process');

const rootDir = dirname(fileURLToPath(import.meta.url));
const scriptPath = join(rootDir, 'scripts', 'podman', 'setup.sh');

if (!existsSync(scriptPath)) {
  process.stderr.write(`Podman setup script not found at ${scriptPath}\n`);
  process.exit(1);
}

execFileSync(scriptPath, process.argv.slice(2), { stdio: 'inherit' });
