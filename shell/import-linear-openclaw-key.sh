#!/usr/bin/env bash
# abstraction-provenance: {"artifact_sha256": "5828c30f366ee0c64746e06c3c77b067c89842e8beb2c69ff4d6c477777d52a6", "source_sha256": "a8f632b705e82ee3f3dfc00972780ca43fc083d62c1b5cbe9de55545118c0768", "target_language": "shell"}
# import-linear-openclaw-key.py — portiert nach shell
# Quelle: python, Manager: import-linear-openclaw-key.py
# Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

value="${IMPORT_LINEAR_OPENCLAW:-}"
if [[ -z "$value" ]] || ! "$value" =~ ^lin_api_ ; then
    echo "A valid-looking Linear key was not supplied; nothing imported." >&2
    exit 1
fi

result=$(openclaw secrets store set LINEAR_OPENCLAW_API --kind secret --allow-host api.linear.app --value-file - <<<"$value") || {
    echo "Import failed; value withheld." >&2
    exit 1
}

echo "Stored LINEAR_OPENCLAW_API with Linear host restriction."
