#!/bin/bash
# abstraction-provenance: {"artifact_sha256": "d3f5a10416b1bbf7f7d77b5de59648b683b48868d17d106fc91c8b669cfecf79", "source_sha256": "2650544865ea01173e95c95ab46c2656bb0aba4302c38b2eee3c272f18ba937d", "target_language": "shell"}
# backup_dbs.py — portiert nach shell
# Quelle: python, OpenClaw@gateway2:tmp/backup_dbs.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# Backup docs.db and tree.db with timestamp into /workspace/db/backups
workspace="${OPENCLAW_WORKSPACE:-/workspace}"
backup_dir="$workspace/db/backups"

# Ensure backup_dir exists
mkdir -p "$backup_dir"

timestamp=$(date '+%Y-%m-%d_%H-%M')

for db_name in docs.db tree.db; do
    src="$workspace/$db_name"
    if [[ -f "$src" ]]; then
        dest="$backup_dir/${timestamp}_${db_name}.bak"
        cp -p "$src" "$dest"
        echo "Backup created: $dest"
    else
        echo "Source db not found: $src"
    fi
done
