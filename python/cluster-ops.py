#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "a4e04f7fad68939dd3b7d1f2362e2c1d790b937e56012040885f3a9fd321b380", "source_sha256": "0ddf6eb5c981851b5be274e42b67906239d67dd8aa2d938e70eea7372f07c614", "target_language": "python"}
# cluster-ops.sh — portiert nach python
# Quelle: shell, OpenClaw@main:examples/cluster-ops.sh
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# OpenClaw cluster operations — health check, restart, log tail

import os
import sys
import urllib.request
import urllib.error
from typing import List

NODES = os.environ.get('OPENCLAW_NODES', 'localhost:8080 localhost:8081').split()
TIMEOUT = 5

def usage():
    print("Usage: {} [health|restart|logs]".format(sys.argv[0]))
    sys.exit(1)

def health() -> bool:
    ok = 0
    fail = 0
    for node in NODES:
        try:
            req = urllib.request.Request("http://{}/health".format(node))
            resp = urllib.request.urlopen(req, timeout=TIMEOUT)
            resp.read()
            print("  OK    {}".format(node))
            ok += 1
        except Exception:
            print("  FAIL  {}".format(node))
            fail += 1
    
    print("--- {} OK / {} FAIL".format(ok, fail))
    return fail == 0

def restart():
    for node in NODES:
        print("Restarting {}...".format(node))
        try:
            req = urllib.request.Request("http://{}/admin/restart".format(node), method='POST')
            urllib.request.urlopen(req, timeout=TIMEOUT)
        except Exception:
            print("  WARNING: {} did not respond".format(node))

def logs(node=None):
    if node is None:
        node = NODES[0]
    
    print("Streaming logs from {} (Ctrl+C to stop)...".format(node))
    try:
        req = urllib.request.Request("http://{}/logs/stream".format(node))
        with urllib.request.urlopen(req) as response:
            while True:
                chunk = response.read(1024)
                if not chunk:
                    break
                sys.stdout.buffer.write(chunk)
                sys.stdout.flush()
    except KeyboardInterrupt:
        pass

if __name__ == "__main__":
    command = sys.argv[1] if len(sys.argv) > 1 else "health"
    
    if command == "health":
        success = health()
        sys.exit(0 if success else 1)
    elif command == "restart":
        restart()
    elif command == "logs":
        node_arg = sys.argv[2] if len(sys.argv) > 2 else None
        logs(node_arg)
    else:
        usage()
