#!/bin/bash
# abstraction-provenance: {"artifact_sha256": "5bc237990683d07937fccd384688249ad622798b1dbfe151b568989ff6bb7244", "source_sha256": "9dae1ae02d88adc12af0be33e04a09bc63a03cbd30c5de42bce72544cac8891d", "target_language": "shell"}
# GatewayConnector.java — portiert nach shell
# Quelle: java, OpenClaw@main:examples/GatewayConnector.java
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# Standard-URL, falls keine angegeben ist
url="${1:-http://localhost:8080}"

# Führe einen HTTP GET Request auf /health aus und erhalte den Statuscode
# Verwende curl mit einem Timeout von 5 Sekunden
status=$(curl --max-time 5 -s -o /dev/null -w "%{http_code}" "$url/health" || echo "000")

echo "Gateway $url -> HTTP $status"
