#!/bin/bash
# abstraction-provenance: {"artifact_sha256": "a2b3e7fae6db439711b98c5e44c165fb273b7c76de0c4325eea7757dda39a27f", "source_sha256": "88fbcda88e25b0a38b674d52fb246c3b91c66a08da5e4322085901c6ac8c9a99", "target_language": "shell"}
# __init__.py — portiert nach shell
# Quelle: python, OpenClaw@main:openclaw/__init__.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# This bash script mimics the Python module initialization
# Since bash doesn't have direct equivalents for Python imports,
# we'll simulate the concept by defining variables and functions
# that represent the module's public interface.

# Version information
__version__="0.1.0a1"

# In bash, we can't directly import other scripts like Python,
# but we can source them to make their functions available.
# Assuming client.sh and cluster.sh exist in the same directory:
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Source the client functionality
if [[ -f "${SCRIPT_DIR}/client.sh" ]]; then
    source "${SCRIPT_DIR}/client.sh"
else
    echo "Error: client.sh not found in ${SCRIPT_DIR}" >&2
    exit 1
fi

# Source the cluster functionality
if [[ -f "${SCRIPT_DIR}/cluster.sh" ]]; then
    source "${SCRIPT_DIR}/cluster.sh"
else
    echo "Error: cluster.sh not found in ${SCRIPT_DIR}" >&2
    exit 1
fi

# Define what is publicly available (similar to __all__)
# In bash context, this would be functions that should be considered public
# We're just documenting them here since bash doesn't have a direct equivalent
# Public functions:
# - GatewayClient (from client.sh)
# - ClusterManager (from cluster.sh)
