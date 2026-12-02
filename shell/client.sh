#!/bin/bash
# abstraction-provenance: {"artifact_sha256": "9b367fb8cfd5b74efd5f96a9a569bc1a1a7f30213efb8551a56da43fc5a08758", "source_sha256": "f7457ec6452a4969ad6708091f75664b03dee50579a9e0760734e91cbf81285d", "target_language": "shell"}
# client.py — portiert nach shell
# Quelle: python, OpenClaw@main:openclaw/client.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# HTTP client for a single OpenClaw gateway node.

# Globals for configuration
CLIENT_URL=""
CLIENT_TIMEOUT=5

# Initialize the client with URL and optional timeout
gateway_client_init() {
    local url="$1"
    local timeout="${2:-5}"
    CLIENT_URL="${url%/}"  # Entfernt abschließende Schrägstriche
    CLIENT_TIMEOUT="$timeout"
}

# Check health of the gateway
health() {
    local response
    response=$(curl -s --max-time "$CLIENT_TIMEOUT" "${CLIENT_URL}/health")
    echo "$response"
}

# Send payload to specified endpoint
send() {
    local payload="$1"
    local endpoint="${2:-/api/agent}"
    local response
    
    response=$(curl -s \
        --max-time "$CLIENT_TIMEOUT" \
        -H "Content-Type: application/json" \
        -d "$payload" \
        -X POST \
        "${CLIENT_URL}${endpoint}")
    
    echo "$response"
}
