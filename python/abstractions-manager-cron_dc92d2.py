#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "71772d7e0bac24d9f88681c94d110335b442f348024fb521310d7ad30e74678e", "source_sha256": "dc92d263a4de2bfcfe000c77725080966bf593f19606aaea55eceb9a6e1286b5", "target_language": "python"}
# abstractions-manager-cron.sh — portiert nach python
# Quelle: shell, workspace@local:scripts/abstractions-manager-cron.sh
# Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

import errno
import fcntl
import os
import sys
import time

os.environ["PATH"] = "/home/openclaw/.local/bin:/usr/local/bin:/usr/bin:/bin"

# set -a: alle zugewiesenen Variablen exportieren
env_file = "/home/openclaw/.openclaw/.env"
try:
    with open(env_file, "r", encoding="utf-8") as fh:
        for raw_line in fh:
            line = raw_line.strip()
            if not line or line.startswith("#"):
                continue
            if line.startswith("export "):
                line = line[len("export "):].lstrip()
            if "=" not in line:
                continue
            key, _, value = line.partition("=")
            key = key.strip()
            value = value.strip()
            if len(value) >= 2 and value[0] == value[-1] and value[0] in ("'", '"'):
                value = value[1:-1]
            os.environ[key] = value
except OSError as exc:
    sys.stderr.write(f"{env_file}: {exc.strerror}\n")
    sys.exit(1)

if not os.environ.get("OPENROUTER_API_KEY"):
    sys.stderr.write("OPENROUTER_API_KEY fehlt\n")
    sys.exit(1)

os.environ["GITHUB_TOKEN"] = (
    os.environ.get("GITHUB_TOKEN")
    or os.environ.get("GH_TOKEN")
    or os.environ.get("GH_ACCESS_TOKEN")
    or ""
)

lock_path = "/home/openclaw/.openclaw/locks/abstractions-manager.lock"
try:
    lock_fd = os.open(lock_path, os.O_RDWR | os.O_CREAT, 0o644)
except OSError as exc:
    sys.stderr.write(f"flock: {exc.strerror}\n")
    sys.exit(1)
os.set_inheritable(lock_fd, True)

# flock --wait 900: bis zu 900 Sekunden auf die exklusive Sperre warten
deadline = time.monotonic() + 900
while True:
    try:
        fcntl.flock(lock_fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        break
    except OSError as exc:
        if exc.errno not in (errno.EACCES, errno.EAGAIN):
            raise
        if time.monotonic() >= deadline:
            sys.stderr.write("flock: Zeitüberschreitung beim Warten auf die Sperre\n")
            sys.exit(1)
        time.sleep(0.1)

script = "/home/openclaw/.openclaw/workspace/skills/script-abstractions-manager/scripts/ABSTRACTIONS_MANAGER.py"
try:
    os.execv("/usr/bin/python3", ["/usr/bin/python3", script, *sys.argv[1:]])
except OSError as exc:
    sys.stderr.write(f"exec: {exc.strerror}\n")
    sys.exit(1)
