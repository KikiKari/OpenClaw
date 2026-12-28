#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "dd2f8ff48717df76d6254aa73e5830d2d872660462865861ba9fce71514b8561", "source_sha256": "dc92d263a4de2bfcfe000c77725080966bf593f19606aaea55eceb9a6e1286b5", "target_language": "javascript"}
// abstractions-manager-cron.sh — portiert nach javascript
// Quelle: shell, workspace@local:scripts/abstractions-manager-cron.sh
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

'use strict';

const fs = require('node:fs');
const os = require('node:os');
const { spawn } = require('node:child_process');

const SCRIPT_NAME = 'abstractions-manager-cron';

// export PATH="/home/openclaw/.local/bin:/usr/local/bin:/usr/bin:/bin"
process.env.PATH = '/home/openclaw/.local/bin:/usr/local/bin:/usr/bin:/bin';

const ENV_FILE = '/home/openclaw/.openclaw/.env';

// Minimaler .env-Parser (Bordmittel): Kommentare, "export "-Praefix,
// einfache/doppelte Anfuehrungszeichen und Escape-Sequenzen.
function parseEnvFile(content) {
  const result = Object.create(null);

  for (const rawLine of content.split(/\r?\n/)) {
    let line = rawLine.trim();
    if (line === '' || line.startsWith('#')) continue;
    if (line.startsWith('export ')) line = line.slice('export '.length).trim();

    const eq = line.indexOf('=');
    if (eq === -1) continue;

    const key = line.slice(0, eq).trim();
    if (!/^[A-Za-z_][A-Za-z0-9_]*$/.test(key)) continue;

    let value = line.slice(eq + 1).trim();

    if (value.length >= 2 && (value[0] === '"' || value[0] === "'")) {
      const quote = value[0];
      if (value[value.length - 1] === quote) {
        value = value.slice(1, -1);
        if (quote === '"') {
          value = value.replace(/\\(.)/g, (match, ch) => {
            switch (ch) {
              case 'n': return '\n';
              case 't': return '\t';
              case 'r': return '\r';
              case '"': return '"';
              case '\\': return '\\';
              case '$': return '$';
              default: return match;
            }
          });
        }
      }
    } else {
      // Nicht quotierter Wert: Kommentar am Zeilenende abschneiden
      const hash = value.indexOf(' #');
      if (hash !== -1) value = value.slice(0, hash).trim();
    }

    result[key] = value;
  }

  return result;
}

// set -a; . /home/openclaw/.openclaw/.env; set +a
let envContent;
try {
  envContent = fs.readFileSync(ENV_FILE, 'utf8');
} catch (err) {
  console.error(`${SCRIPT_NAME}: ${ENV_FILE}: ${err.message}`);
  process.exit(1);
}

const envVars = parseEnvFile(envContent);
for (const key of Object.keys(envVars)) {
  process.env[key] = envVars[key];
}

// : "${OPENROUTER_API_KEY:?OPENROUTER_API_KEY fehlt}"
if (!process.env.OPENROUTER_API_KEY) {
  console.error(`${SCRIPT_NAME}: OPENROUTER_API_KEY: OPENROUTER_API_KEY fehlt`);
  process.exit(1);
}

// export GITHUB_TOKEN="${GITHUB_TOKEN:-${GH_TOKEN:-${GH_ACCESS_TOKEN:-}}}"
process.env.GITHUB_TOKEN =
  process.env.GITHUB_TOKEN ||
  process.env.GH_TOKEN ||
  process.env.GH_ACCESS_TOKEN ||
  '';

// exec /usr/bin/flock --wait 900 <lock> /usr/bin/python3 <script> "$@"
const child = spawn(
  '/usr/bin/flock',
  [
    '--wait',
    '900',
    '/home/openclaw/.openclaw/locks/abstractions-manager.lock',
    '/usr/bin/python3',
    '/home/openclaw/.openclaw/workspace/skills/script-abstractions-manager/scripts/ABSTRACTIONS_MANAGER.py',
    ...process.argv.slice(2),
  ],
  { stdio: 'inherit', env: process.env }
);

// Signale an den Kindprozess weiterreichen (Ersatz fuer exec)
for (const signal of ['SIGINT', 'SIGTERM', 'SIGHUP', 'SIGQUIT']) {
  process.on(signal, () => {
    try {
      child.kill(signal);
    } catch {
      /* Kindprozess bereits beendet */
    }
  });
}

child.on('error', (err) => {
  console.error(`${SCRIPT_NAME}: ${err.message}`);
  process.exit(127);
});

child.on('exit', (code, signal) => {
  if (signal) {
    const num = (os.constants.signals && os.constants.signals[signal]) || 0;
    process.exit(128 + num);
  }
  process.exit(code === null ? 0 : code);
});
