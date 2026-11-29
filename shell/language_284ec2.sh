#!/usr/bin/env bash
# abstraction-provenance: {"artifact_sha256": "c23628f5b053dc3501e053d849bc4c1cb837f266eda4eaa262837105ac9b2167", "source_sha256": "284ec2c382680f4605fc6954ec4962a60c68e2698a3daa2fc72ac627fbe3a14b", "target_language": "shell"}
# language.css — portiert nach shell
# Quelle: css, Projects@abstractions:css/language.css
# Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

if [[ $# -ne 1 ]]; then
  echo "Usage: $0 output_file" >&2
  exit 1
fi

output="$1"
content=$(cat language.css)
printf '%s\n' "$content" >"$output"
