#!/usr/bin/env bash
# abstraction-provenance: {"artifact_sha256": "5285314c12ac2c76f5b696b9d0a104f1ab47e8fcbd2bf386ee44fdde096ef26d", "source_sha256": "772ccf243e38e74e8ff1dae4c030baec55ac363b783f983ab79831585dbefe61", "target_language": "shell"}
# vitest.extension-diffs-paths.mjs — portiert nach shell
# Quelle: javascript, Manager: vitest.extension-diffs-paths.mjs
# Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# Array of test roots for the diffs extension
diffs_extension_test_roots=("extensions/diffs")

# Function to check if a given root is a diffs extension root
is_diffs_extension_root() {
  local root="$1"
  
  # Check if any element in diffs_extension_test_roots matches the input root
  for test_root in "${diffs_extension_test_roots[@]}"; do
    if [[ "$root" == "$test_root" ]]; then
      return 0
    fi
  done
  
  return 1
}
