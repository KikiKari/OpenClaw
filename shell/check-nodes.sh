#!/bin/bash
# abstraction-provenance: {"artifact_sha256": "8e8ae643f7bb64ae369a00792f2b7a80645838676300f118241cee5b3c1140b1", "source_sha256": "51f5b34ff6f398ed9eaabc321590a420a098ce02aa3fd8372b46d7bad8523c19", "target_language": "shell"}
# check-nodes.ps1 — portiert nach shell
# Quelle: powershell, OpenClaw@main:examples/check-nodes.ps1
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# Standardwerte für Nodes und Timeout
nodes=("http://localhost:8080" "http://localhost:8081")
timeout_seconds=5

# Überschreibe Standardwerte, falls Argumente übergeben wurden
if [[ $# -gt 0 ]]; then
    # Wenn das letzte Argument eine Zahl ist, wird es als Timeout interpretiert
    if [[ ${!#} =~ ^[0-9]+$ ]]; then
        timeout_seconds="${!#}"
        # Entferne das letzte Element (Timeout) aus den Nodes
        nodes=("${@:1:$#-1}")
    else
        # Alle Argumente sind Nodes
        nodes=("$@")
    fi
else
    # Keine Argumente übergeben, verwende Standardwerte
    nodes=("http://localhost:8080" "http://localhost:8081")
fi

# Funktion zum Prüfen eines Knotens
check_node() {
    local node=$1
    local timeout=$2
    local response
    local status_code

    # Führe den HTTP-Request mit curl durch
    if response=$(curl -s -o /dev/null -w "%{http_code}" --max-time "$timeout" "$node/health" 2>&1); then
        status_code=$response
        echo -e "\033[0;32mOK   $node -> $status_code\033[0m"  # Grün
    else
        echo -e "\033[0;31mFAIL $node -> $response\033[0m"  # Rot
    fi
}

# Iteriere über alle Nodes und prüfe sie
for node in "${nodes[@]}"; do
    check_node "$node" "$timeout_seconds"
done
