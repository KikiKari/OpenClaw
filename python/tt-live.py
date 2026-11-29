#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "4f263ec73871fff87c8c401201a3821ee63e4d61a8cf03d6c25e5a2ce8c810f0", "source_sha256": "e7e13a539e59c7952bacfa7da43ad153e7fbded31854b768a7094755c29ef158", "target_language": "python"}
# tt-live.sh — portiert nach python
# Quelle: shell, workspace@local:tiktok-monitor/tt-live.sh
# Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

# tt-live.py — TikTok LIVE monitor wrapper
# Separate browser-free SIGI/Webcast component; see workspace/TIKTOK-CURRENT.md.
#
# Dispatches subcommands to tt_live.py. The daemon subcommand is spawned in
# the background with nohup so it survives shell exit; check and url run in
# the foreground and pass through their exit codes.
#
# This wrapper is intentionally minimal. It does not parse subcommand flags;
# everything after the subcommand name is forwarded to tt_live.py untouched.

import os
import sys
import subprocess
import shutil
from pathlib import Path
from datetime import datetime


# ---------------------------------------------------------------------------
# Paths
# ---------------------------------------------------------------------------

def resolve_script_dir():
    """Resolve script directory robustly like the original bash version."""
    target = Path(__file__).resolve()
    return str(target.parent)


SCRIPT_DIR = resolve_script_dir()
PY_CORE = os.path.join(SCRIPT_DIR, "tt_live.py")

# Workspace root: env override or default. Mirrors tt_live.py's logic so the
# wrapper-managed log directory ends up under the same workspace.
WORKSPACE = os.environ.get("TT_LIVE_WORKSPACE", os.path.expanduser("~/.openclaw/workspace/tiktok-monitor"))
LOG_DIR = os.path.join(WORKSPACE, "logs")
EVENTS_DIR = os.path.join(WORKSPACE, "state", "tt-live")


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

def err(*args):
    """Print error message to stderr."""
    print(*args, file=sys.stderr)


def usage():
    """Print usage information."""
    print("""Usage:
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
                      Default: ~/.openclaw/workspace/tiktok-monitor""")


def require_python():
    """Check if python3 is available."""
    if not shutil.which("python3"):
        err("error: python3 not found on PATH")
        sys.exit(2)


def require_core():
    """Check if core Python script exists."""
    if not os.path.isfile(PY_CORE):
        err(f"error: tt_live.py not found at: {PY_CORE}")
        sys.exit(2)


# ---------------------------------------------------------------------------
# Dispatch
# ---------------------------------------------------------------------------

def main():
    if len(sys.argv) < 2:
        usage()
        sys.exit(0)

    command = sys.argv[1]

    if command == "check":
        require_python()
        require_core()
        args = [sys.executable, PY_CORE, "check"] + sys.argv[2:]
        os.execvp(sys.executable, args)

    elif command == "url":
        require_python()
        require_core()
        args = [sys.executable, PY_CORE, "url"] + sys.argv[2:]
        os.execvp(sys.executable, args)

    elif command == "daemon":
        require_python()
        require_core()

        if len(sys.argv) < 3:
            err("error: daemon requires a username argument")
            err("")
            usage()
            sys.exit(2)

        username = sys.argv[2]

        # Reject obviously malformed usernames so the log filename stays sane.
        # tt_live.py applies its own validation through TikTok's response.
        if username.startswith("-") or "/" in username or "\\" in username or username == "":
            err(f"error: invalid username argument: {username}")
            sys.exit(2)

        os.makedirs(LOG_DIR, exist_ok=True)

        ts = datetime.utcnow().strftime('%Y%m%dT%H%M%SZ')
        log_file = os.path.join(LOG_DIR, f"daemon-{username}-{ts}.log")

        # Prepare arguments for subprocess.Popen
        cmd = [sys.executable, PY_CORE, "daemon"] + sys.argv[2:]

        try:
            with open(log_file, "a") as log_f:
                proc = subprocess.Popen(
                    cmd,
                    stdout=log_f,
                    stderr=subprocess.STDOUT,
                    preexec_fn=os.setpgrp  # Equivalent to nohup behavior
                )
                daemon_pid = proc.pid

            # Brief liveness probe: wait briefly and check if process still exists
            import time
            time.sleep(1)
            if proc.poll() is not None:  # Process has terminated
                err("error: daemon exited immediately. Check log:")
                err(f"  {log_file}")
                sys.exit(2)

            # Report what the sub-agent / caller needs to find the daemon and its outputs
            print(f"pid={daemon_pid}")
            print(f"username={username}")
            print(f"workspace={WORKSPACE}")
            print(f"log={log_file}")
            print(f"events_dir={EVENTS_DIR}")
            sys.exit(0)

        except Exception as e:
            err(f"error: failed to spawn daemon: {e}")
            err(f"  {log_file}")
            sys.exit(2)

    elif command in ("help", "-h", "--help"):
        usage()
        sys.exit(0)

    else:
        err(f"error: unknown subcommand: {command}")
        err("")
        usage()
        sys.exit(2)


if __name__ == "__main__":
    main()
