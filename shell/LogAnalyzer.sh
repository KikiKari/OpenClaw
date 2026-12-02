#!/bin/bash
# abstraction-provenance: {"artifact_sha256": "6c4facb1537d408fc209a268edf7f9f629dca011c58a145c3dd7f4e529b86575", "source_sha256": "ec25e54f5742292c5e08814a4c0a4fcad165fd0f2eee4607e9d5fe063f54f92f", "target_language": "shell"}
# LogAnalyzer.fs — portiert nach shell
# Quelle: fsharp, OpenClaw@main:examples/LogAnalyzer.fs
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# OpenClaw log analyzer (Bash) -- parses gateway access logs from stdin

# Assoziatives Array fuer die Zaehler initialisieren
declare -A counts
counts["INFO"]=0
counts["WARN"]=0
counts["ERROR"]=0

# Funktion zum Verarbeiten jeder Zeile
while IFS= read -r line || [[ -n "$line" ]]; do
    # Muster: ^(\S+)\s+(INFO|WARN|ERROR)\s+(\S+)\s+(.+)$
    if [[ $line =~ ^([^[:space:]]+)[[:space:]]+(INFO|WARN|ERROR)[[:space:]]+([^[:space:]]+)[[:space:]]+(.+)$ ]]; then
        timestamp="${BASH_REMATCH[1]}"
        level="${BASH_REMATCH[2]}"
        component="${BASH_REMATCH[3]}"
        message="${BASH_REMATCH[4]}"

        # Zaehler erhoehen
        ((counts["$level"]++))

        # Bei ERROR ausgeben
        if [[ "$level" == "ERROR" ]]; then
            echo "⚠ $timestamp [$component] $message"
        fi
    fi
done

echo ""
echo "--- Summary ---"
for level in "ERROR" "INFO" "WARN"; do
    echo "$level: ${counts[$level]}"
done

exit 0
