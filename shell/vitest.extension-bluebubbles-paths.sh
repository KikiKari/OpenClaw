#!/bin/bash
# abstraction-provenance: {"artifact_sha256": "0583ec4f6554457a1681417a7c5739a3a489f89e87e30d75fb5a437e996ca28c", "source_sha256": "43f77ac633dfede0da6f52a4c6193b33a3465a1e55bd7195f692c92923b09b75", "target_language": "shell"}
# vitest.extension-bluebubbles-paths.mjs — portiert nach shell
# Quelle: javascript, Manager: vitest.extension-bluebubbles-paths.mjs
# Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# Die Wurzelverzeichnisse für BlueBubbles-Erweiterungstests
blueBubblesExtensionTestRoots=("extensions/bluebubbles")

# Prüft, ob ein gegebenes Verzeichnis ein BlueBubbles-Erweiterungswurzel ist
# Argument: $1 - Der Pfad, der geprüft werden soll
isBlueBubblesExtensionRoot() {
    local root="$1"
    for allowed_root in "${blueBubblesExtensionTestRoots[@]}"; do
        if [[ "$root" == "$allowed_root" ]]; then
            return 0 # True
        fi
    done
    return 1 # False
}
