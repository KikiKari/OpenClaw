#!/usr/bin/env bash
# abstraction-provenance: {"artifact_sha256": "4cbca24f42fc6bc55c3fa12411de62f2b53db039d11bbd77f3602dfe3fc2bade", "source_sha256": "eaf7c1b9d4ce662922c771188667edd2de81df1b7322f1413bed8305d21ccde2", "target_language": "shell"}
# cli.js — portiert nach shell
# Quelle: javascript, OpenClaw@gateway1:skills/model-usage/cli.js
# auch in: OpenClaw@gateway2:skills/model-usage/cli.js
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# Bestimme das Verzeichnis, in dem sich dieses Skript befindet
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Füge das Skill-Verzeichnis zum PYTHONPATH hinzu, damit Module gefunden werden
export PYTHONPATH="${SCRIPT_DIR}:${PYTHONPATH:-}"

# Führe das Python-Skript mit allen übergebenen Argumenten aus
python3 -c "
import sys
sys.path.insert(0, '${SCRIPT_DIR}')
from index import ModelUsageSkill
skill = ModelUsageSkill()
skill.run(sys.argv[1:])
" "$@"
