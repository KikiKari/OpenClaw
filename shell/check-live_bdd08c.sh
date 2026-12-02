#!/bin/bash
# abstraction-provenance: {"artifact_sha256": "654824ec0ab0434dafe981da19e65f831f13e1055e55376281896231cb89c976", "source_sha256": "bdd08cb7cb317990edf3c4e23730ea74210ea701ec4672659edbcc854c321666", "target_language": "shell"}
# check-live.js — portiert nach shell
# Quelle: javascript, OpenClaw@gateway2:tiktok-live-app/check-live.js
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# LEGACY PROTOTYPE: retained for history only.
# Use tiktok-monitor/tiktok_dispatch.py for operational checks.

USERNAME="${1:-example_creator}"

# Funktion zum Prüfen des Live-Status
check_live_status() {
    # Temporäre Dateien für die API-Antwort
    local temp_response="$(mktemp)"
    local temp_headers="$(mktemp)"
    
    # Bereinigung bei Beendigung
    trap 'rm -f "$temp_response" "$temp_headers"' EXIT
    
    # TikTok-API-Endpunkt für Rauminfo (ohne Websocket-Verbindung)
    # Dies ist eine vereinfachte Version ohne echte Echtzeitverbindung
    local url="https://www.tiktok.com/api/live/detail/?aid=1988&roomID=&uniqueId=${USERNAME}"
    
    # HTTP-Anfrage mit curl durchführen
    if ! curl -s -L -D "$temp_headers" -o "$temp_response" "$url" \
        -H 'User-Agent: Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36' \
        -H 'Accept: application/json'; then
        echo "Fehler beim Prüfen des Status: Netzwerkfehler" >&2
        return 1
    fi
    
    # Prüfen ob Antwort JSON enthält
    if ! grep -q 'content-type:.*application/json' "$temp_headers"; then
        echo "Fehler beim Prüfen des Status: Ungültige Antwort" >&2
        return 1
    fi
    
    # Status aus JSON parsen (vereinfacht)
    local is_live
    is_live=$(jq -r '.liveRoom?.status == 2 // false' "$temp_response" 2>/dev/null) || is_live="false"
    
    if [[ "$is_live" == "true" ]]; then
        local room_id viewer_count
        room_id=$(jq -r '.liveRoom.roomId // "unbekannt"' "$temp_response" 2>/dev/null) || room_id="unbekannt"
        viewer_count=$(jq -r '.liveRoom.userCount // "unbekannt"' "$temp_response" 2>/dev/null) || viewer_count="unbekannt"
        
        echo "✅ @${USERNAME} IST LIVE!"
        echo "Stream ID: $room_id"
        echo "Zuschauer: $viewer_count"
        echo "Startzeit: $(date '+%d.%m.%Y, %H:%M:%S')"
    else
        echo "❌ @${USERNAME} ist NICHT live."
    fi
}

# Hauptprogramm
main() {
    if check_live_status; then
        exit 0
    else
        exit 1
    fi
}

main "$@"
