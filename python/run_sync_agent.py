#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "d57e8dc0008b9c637341a16acff1a07c7a768180edddd1c3ec9546902a8a0b7c", "source_sha256": "798b4e7a5cac0730fd574c00315844603ba1567a831b167368d86c9ceeba4b49", "target_language": "python"}
# run_sync_agent.go — portiert nach python
# Quelle: go, Manager: run_sync_agent.go
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

"""run_sync_agent.py — portiert nach go

Quelle: python, gateway-workspace
Erzeugt: 2026-11-15 durch ABSTRACTIONS_MANAGER.py
"""

import os
import subprocess
import sys
import tempfile

SRC = "/workspace/skills/clawhub-git-sync-agent/scripts/sync_agent.py"

def main():
    # Read the Python script
    with open(SRC, "r", encoding="utf-8") as f:
        content = f.read()

    if not os.path.exists(SRC):
        print(f"Error reading file {SRC}: {e}", file=sys.stderr)
        sys.exit(1)

    # Replace paths
    code = content.replace("/home/openclaw/.openclaw/workspace", "/workspace")

    # Create temporary file for modified script
    with tempfile.NamedTemporaryFile(
        mode="w", suffix=".py", delete=False, encoding="utf-8"
    ) as tmp_file:
        tmp_path = tmp_file.name
        try:
            tmp_file.write(code)
        finally:
            tmp_file.close()

    # Prepare arguments: python script path + original args
    args = [tmp_path] + sys.argv[1:]

    # Execute python script with arguments
    try:
        proc = subprocess.run(
            ["python3", *args],
            stdin=sys.stdin,
            stdout=sys.stdout,
            stderr=sys.stderr,
        )
    except Exception as e:
        print(f"Error executing script: {e}", file=sys.stderr)
        sys.exit(1)

    if proc.returncode != 0:
        sys.exit(proc.returncode)

if __name__ == "__main__":
    main()
