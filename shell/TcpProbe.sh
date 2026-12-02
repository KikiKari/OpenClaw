#!/bin/bash
# abstraction-provenance: {"artifact_sha256": "798d0ce49c881fb61f9d2bf0f51262c023899bd8a2e49aa6869fa5b7dc24f018", "source_sha256": "c2b5c6193e772e1d85d1d38851933adae8efc85d22a8077ad5708434a5d6ad51", "target_language": "shell"}
# TcpProbe.fs — portiert nach shell
# Quelle: fsharp, OpenClaw@main:examples/TcpProbe.fs
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# OpenClaw TCP port probe (Bash) — checks gateway nodes
probe() {
    local host="$1"
    local port="$2"
    local timeout_ms="$3"
    
    # Using bash's built-in /dev/tcp feature to test TCP connection
    # This requires bash compiled with --enable-net-redirections
    local result=1
    local old_timeout=""
    
    # Save current timeout if exists
    if [[ -n "${TMOUT:-}" ]]; then
        old_timeout="$TMOUT"
    fi
    
    # Set temporary timeout
    TMOUT=$((timeout_ms / 1000))
    
    # Try to open TCP connection
    if 2>/dev/null 3<>"/dev/tcp/$host/$port"; then
        exec 3<&-
        exec 3>&-
        result=0
    fi
    
    # Restore original timeout
    if [[ -n "$old_timeout" ]]; then
        TMOUT="$old_timeout"
    else
        unset TMOUT
    fi
    
    return $result
}

main() {
    local nodes=(
        "localhost:8080"
        "localhost:8081"
    )
    
    local node
    for node in "${nodes[@]}"; do
        IFS=':' read -r host port <<< "$node"
        if probe "$host" "$port" 3000; then
            echo "OK   $host:$port"
        else
            echo "FAIL $host:$port"
        fi
    done
    
    return 0
}

main "$@"
