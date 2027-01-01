#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "e48ec92f06c5266b001f477fd788d1b4ad90f892cda50fa3d8689c40b58aa131", "source_sha256": "1f77fc80808b4319820c203b7520ebcb8066832006aba1fc94e1ff34d765169d", "target_language": "javascript"}
// test-install-sh-e2e-docker.sh — portiert nach javascript
// Quelle: shell, Manager: test-install-sh-e2e-docker.sh
// Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

'use strict';

const { execFileSync } = require('child_process');
const path = require('path');
const os = require('os');

const ROOT_DIR = path.resolve(
  path.dirname(require.resolve(__filename)),
  '..',
);

const IMAGE_NAME = process.env.OPENCLAW_INSTALL_E2E_IMAGE || 'openclaw-install-e2e:local';
const INSTALL_URL = process.env.OPENCLAW_INSTALL_URL || 'https://openclaw.bot/install.sh';

const OPENAI_API_KEY = process.env.OPENAI_API_KEY || '';
const ANTHROPIC_API_KEY = process.env.ANTHROPIC_API_KEY || '';
const ANTHROPIC_API_TOKEN = process.env.ANTHROPIC_API_TOKEN || '';
const OPENCLAW_E2E_MODELS = process.env.OPENCLAW_E2E_MODELS || '';

console.log('==> Build image:', IMAGE_NAME);
execFileSync(
  'docker',
  ['build', '-t', IMAGE_NAME, '-f', path.join(ROOT_DIR, 'scripts', 'docker', 'install-sh-e2e', 'Dockerfile'), ROOT_DIR, 'scripts', 'docker'],
  { stdio: 'inherit' },
);

console.log('==> Run E2E installer test');
execFileSync(
  'docker',
  [
    'run', '--rm',
    '-e', `OPENCLAW_INSTALL_URL=${INSTALL_URL}`,
    '-e', `OPENCLAW_INSTALL_TAG=${process.env.OPENCLAW_INSTALL_TAG || 'latest'}`,
    '-e', `OPENCLAW_E2E_MODELS=${OPENCLAW_E2E_MODELS}`,
    '-e', `OPENCLAW_INSTALL_E2E_PREVIOUS=${process.env.OPENCLAW_INSTALL_E2E_PREVIOUS || ''}`,
    '-e', `OPENCLAW_INSTALL_E2E_SKIP_PREVIOUS=${process.env.OPENCLAW_INSTALL_E2E_SKIP_PREVIOUS || '0'}`,
    '-e', 'OPENCLAW_NO_ONBOARD=1',
    '-e', `OPENAI_API_KEY=${OPENAI_API_KEY}`,
    '-e', `ANTHROPIC_API_KEY=${ANTHROPIC_API_KEY}`,
    '-e', `ANTHROPIC_API_TOKEN=${ANTHROPIC_API_TOKEN}`,
    IMAGE_NAME,
  ],
  { stdio: 'inherit' },
);
