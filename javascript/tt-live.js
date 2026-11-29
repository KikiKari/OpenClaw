#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "9ef54d9474e0d4028b8411085bfd4450acc8e6bf1775f327bfe3d446c7e1e05a", "source_sha256": "e7e13a539e59c7952bacfa7da43ad153e7fbded31854b768a7094755c29ef158", "target_language": "javascript"}
// tt-live.sh — portiert nach javascript
// Quelle: shell, workspace@local:tiktok-monitor/tt-live.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

import { spawn, execSync } from 'child_process';
import { existsSync, mkdirSync } from 'fs';
import { dirname, resolve } from 'path';
import { fileURLToPath } from 'url';

// ---------------------------------------------------------------------------
// Paths
// ---------------------------------------------------------------------------

const __filename = fileURLToPath(import.meta.url);
const __dirname = dirname(__filename);

const SCRIPT_DIR = resolve(__dirname);
const PY_CORE = resolve(SCRIPT_DIR, 'tt_live.py');

// Workspace root: env override or default. Mirrors tt_live.py's logic so the
// wrapper-managed log directory ends up under the same workspace.
const WORKSPACE = process.env.TT_LIVE_WORKSPACE || resolve(process.env.HOME, '.openclaw/workspace/tiktok-monitor');
const LOG_DIR = resolve(WORKSPACE, 'logs');
const EVENTS_DIR = resolve(WORKSPACE, 'state/tt-live');

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

function err(...args) {
  console.error(...args);
}

function usage() {
  const msg = `\
Usage:
  tt-live.sh check  <username> [--room-info]
  tt-live.sh url    <username> [--verbose|-v] [--json]
  tt-live.sh daemon <username> [--hours N] [--poll-min M]
  tt-live.sh help | --help | -h

Subcommands:
  check    One-shot live status check; JSON to stdout.
           --room-info: when live, add an 'info' object (title, viewers, …).
           Exit 0 = live, 1 = offline, 2 = error.

  url      Resolve current m3u8 stream URL.
           Default: bare URL to stdout. --json: one JSON object
           {url, source, room_id, unique_id, nickname, info, qualities}.
           Exit 0 = ok, 1 = offline, 2 = error.

  daemon   Spawn a background daemon that polls the user for --hours hours
           (default 24) at --poll-min minute intervals (minimum 10).
           Prints pid, log path, workspace, and events dir to stdout.
           Exit 0 = spawned, 2 = spawn failed.

Environment:
  TT_LIVE_WORKSPACE   Workspace root.
                      Default: ~/.openclaw/workspace/tiktok-monitor
`;
  process.stdout.write(msg);
}

function require_python() {
  try {
    execSync('python3 --version', { stdio: 'ignore' });
  } catch (e) {
    err("error: python3 not found on PATH");
    process.exit(2);
  }
}

function require_core() {
  if (!existsSync(PY_CORE)) {
    err(`error: tt_live.py not found at: ${PY_CORE}`);
    process.exit(2);
  }
}

// ---------------------------------------------------------------------------
// Dispatch
// ---------------------------------------------------------------------------

const args = process.argv.slice(2);
const subcommand = args[0];

switch (subcommand) {
  case 'check':
    require_python();
    require_core();
    {
      const child = spawn('python3', [PY_CORE, 'check', ...args.slice(1)], {
        stdio: 'inherit'
      });
      child.on('close', (code) => {
        process.exit(code);
      });
    }
    break;

  case 'url':
    require_python();
    require_core();
    {
      const child = spawn('python3', [PY_CORE, 'url', ...args.slice(1)], {
        stdio: 'inherit'
      });
      child.on('close', (code) => {
        process.exit(code);
      });
    }
    break;

  case 'daemon':
    require_python();
    require_core();

    if (args.length < 2) {
      err("error: daemon requires a username argument");
      err("");
      usage();
      process.exit(2);
    }

    // Capture username for the log filename only; do NOT consume it from args
    // because tt_live.py daemon still expects it as the first positional.
    const USERNAME = args[1];

    // Reject obviously malformed usernames so the log filename stays sane.
    // tt_live.py applies its own validation through TikTok's response.
    if (USERNAME.startsWith('-') || USERNAME.includes('/') || USERNAME.includes('\\') || USERNAME === "") {
      err(`error: invalid username argument: ${USERNAME}`);
      process.exit(2);
    }

    mkdirSync(LOG_DIR, { recursive: true });

    const TS = new Date().toISOString().replace(/[:\-]/g, '').replace(/\..+/, '');
    const LOG_FILE = resolve(LOG_DIR, `daemon-${USERNAME}-${TS}.log`);

    // Spawn the daemon process detached so it survives shell exit
    const child = spawn('python3', [PY_CORE, 'daemon', ...args.slice(1)], {
      detached: true,
      stdio: ['ignore', 'ignore', 'ignore']
    });

    const DAEMON_PID = child.pid;

    // Brief liveness probe: if the daemon failed to start (missing module,
    // syntax error, immediate fetch failure with exit 2) it'll be gone in
    // about a second. Wait briefly, then verify the process still exists.
    setTimeout(() => {
      let alive = true;
      try {
        process.kill(DAEMON_PID, 0);
      } catch (e) {
        alive = false;
      }

      if (!alive) {
        err("error: daemon exited immediately. Check log:");
        err(`  ${LOG_FILE}`);
        process.exit(2);
      }

      // Report what the sub-agent / caller needs to find the daemon and its
      // outputs. The events file is named <sec_uid>.events inside EVENTS_DIR;
      // the sub-agent should run \`tt-live.sh check <user>\` to learn sec_uid.
      console.log(`pid=${DAEMON_PID}`);
      console.log(`username=${USERNAME}`);
      console.log(`workspace=${WORKSPACE}`);
      console.log(`log=${LOG_FILE}`);
      console.log(`events_dir=${EVENTS_DIR}`);
      process.exit(0);
    }, 1000);
    break;

  case 'help':
  case '-h':
  case '--help':
  case undefined:
    usage();
    process.exit(0);
    break;

  default:
    err(`error: unknown subcommand: ${subcommand}`);
    err("");
    usage();
    process.exit(2);
    break;
}
