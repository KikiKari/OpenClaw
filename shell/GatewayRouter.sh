#!/bin/bash
# abstraction-provenance: {"artifact_sha256": "05598aa03ae5ab5f42b3caf7a38e03d115889ea27ba83d1f30792865bc08912c", "source_sha256": "892119212006951803be1acaf07f1b8a5e812a5dea30f1b780f9d1d935ea8b4f", "target_language": "shell"}
# GatewayRouter.fs — portiert nach shell
# Quelle: fsharp, OpenClaw@main:examples/GatewayRouter.fs
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# OpenClaw gateway router — upstream node selection (port of nginx-gateway)
nodes=("gateway1.openclaw.internal" "gateway2.openclaw.internal")

get_node() {
    local index=$((RANDOM % ${#nodes[@]}))
    echo "${nodes[$index]}"
}

main() {
    echo "OpenClaw routing to: $(get_node)"
    return 0
}

main "$@"
