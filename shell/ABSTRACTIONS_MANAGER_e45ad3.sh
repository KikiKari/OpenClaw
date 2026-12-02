#!/bin/bash
# abstraction-provenance: {"artifact_sha256": "622d4759419065d1de71ec4cff0da66b08ac68e54563cc748b3c6f8fbc22c626", "source_sha256": "e45ad3f76644881e552858a435e133f2d7b303ae118b2ff872c4de7845436b6c", "target_language": "shell"}
# ABSTRACTIONS_MANAGER.py — portiert nach shell
# Quelle: python, OpenClaw@gateway2:ABSTRACTIONS_MANAGER.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# Kompatibilitaetseinstieg fuer den kanonischen Abstractions Manager.

KANONISCHER_MANAGER="/home/openclaw/.openclaw/workspace/abstractions/ABSTRACTIONS_MANAGER.py"

if [[ ! -f "$KANONISCHER_MANAGER" ]]; then
    echo "Kanonischer Abstractions Manager fehlt: $KANONISCHER_MANAGER" >&2
    exit 1
fi

exec python3 "$KANONISCHER_MANAGER" "$@"
