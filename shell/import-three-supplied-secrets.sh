#!/usr/bin/env bash
# abstraction-provenance: {"artifact_sha256": "2e47031745bc55baf7755ec6e082b84aefa30959cf3c41923a58f2e24ed1b74f", "source_sha256": "6da2ae66917d8b555cc83f4ac75518a06847a1958663a861ccc73ef6b1bf7242", "target_language": "shell"}
# import-three-supplied-secrets.py — portiert nach shell
# Quelle: python, Manager: import-three-supplied-secrets.py
# Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

VECTEEZY_API="${IMPORT_VECTEEZY_API}"
AIRTABLE_KEY="${IMPORT_AIRTABLE_KEY}"
FIGMA_API="${IMPORT_FIGMA_API}"

if [ -z "$VECTEEZY_API" ] || [ -z "$AIRTABLE_KEY" ] || [ -z "$FIGMA_API" ]; then
    echo "A supplied value is missing; nothing imported." >&2
    exit 1
fi

payload="${VECTEEZY_API}=\"${VECTEEZY_API}\"
${AIRTABLE_KEY}=\"${AIRTABLE_KEY}\"
${FIGMA_API}=\"${FIGMA_API}\""

if ! openclaw secrets store import --from - --kind secret --yes <<< "$payload"; then
    echo "Import failed; values withheld." >&2
    exit 1
fi

echo "Imported: VECTEEZY_API, AIRTABLE_KEY, FIGMA_API"
