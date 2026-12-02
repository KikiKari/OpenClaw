#!/bin/bash
# abstraction-provenance: {"artifact_sha256": "917244643243fd59c84df468436fd58223749d89b4ebf562bf555b2db1fe55ee", "source_sha256": "4014e0481a6bcdf0b187f24f14803d9cc8965cd80dd501cbf5b9be069c10712a", "target_language": "shell"}
# cluster-status.rb — portiert nach shell
# Quelle: ruby, OpenClaw@main:examples/cluster-status.rb
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# Standardwert für OPENCLAW_NODES falls nicht gesetzt
NODES=${OPENCLAW_NODES:-"localhost:8080,localhost:8081"}

# Funktion zur Prüfung eines Knotens
check_node() {
    local host="$1"
    local port="${2:-8080}"
    local node_status=0
    local ok=false
    local error_msg=""

    # Versuche HTTP-Anfrage mit curl
    if response=$(curl -s -o /dev/null -w "%{http_code}" --connect-timeout 3 --max-time 3 "http://$host:$port/health" 2>/dev/null); then
        node_status=$response
        if [[ $response -eq 200 ]]; then
            ok=true
        fi
    else
        error_msg="Connection failed"
    fi

    # Ergebnis als assoziatives Array zurückgeben (simuliert durch Variablen)
    echo "$host:$port,$node_status,$ok,$error_msg"
}

# Hauptlogik
IFS=',' read -ra NODE_ARRAY <<< "$NODES"
results=()

for node in "${NODE_ARRAY[@]}"; do
    IFS=':' read -ra parts <<< "$node"
    host="${parts[0]}"
    port="${parts[1]:-8080}"
    results+=("$(check_node "$host" "$port")")
done

# Ausgabe der Ergebnisse
for result in "${results[@]}"; do
    IFS=',' read -ra fields <<< "$result"
    node="${fields[0]}"
    status="${fields[1]}"
    ok="${fields[2]}"
    
    if [[ "$ok" == "true" ]]; then
        echo "✓ $node — $status"
    else
        echo "✗ $node — $status"
    fi
done
