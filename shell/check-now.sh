#!/bin/bash
# abstraction-provenance: {"artifact_sha256": "05245063f1750358334910c9fc1d48c009d1275cfcafe402f96b3f92d6314f81", "source_sha256": "aba9e4133d8c25ec468afdd7084ad0ebd41e058279a5f476f96412f6ab86f87f", "target_language": "shell"}
# check-now.js — portiert nach shell
# Quelle: javascript, OpenClaw@gateway1:tiktok-live-app/check-now.js
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# @deprecated Legacy API probe. Not a canonical Live-status signal.
# See /home/openclaw/.openclaw/workspace/TIKTOK-CURRENT.md.

username="${1:-example_creator}"
username="${username#@}"

# Funktion zum Abrufen der Rauminfo und Stream-URLs
get_stream_url() {
    # Da es keine direkte Bash-Bibliothek für TikTok Live gibt,
    # verwenden wir curl und jq zur API-Abfrage
    
    local base_url="https://www.tiktok.com/@${username}/live"
    
    # Versuche, die Live-Raum-ID zu extrahieren
    local room_id
    room_id=$(curl -sL "${base_url}" | \
        grep -o '"roomId":"[^"]*"' | \
        head -1 | \
        cut -d'"' -f4)
    
    # Wenn keine Raum-ID gefunden wurde, ist der Streamer offline
    if [[ -z "${room_id:-}" ]]; then
        echo "OFFLINE"
        return 0
    fi
    
    # Baue die API-URL für Rauminformationen
    local api_url="https://webcast.tiktok.com/webcast/room/info/?room_id=${room_id}"
    
    # Hole die Raumdaten
    local response
    response=$(curl -s "${api_url}")
    
    # Prüfe, ob der Stream live ist
    local is_live
    is_live=$(echo "${response}" | jq -r '.data.status' 2>/dev/null || echo "")
    
    if [[ "${is_live}" == "2" ]]; then
        # Stream ist live - hole URLs
        local flv_url hls_url rtmp_url
        
        # Extrahiere FLV URL
        flv_url=$(echo "${response}" | jq -r '.data.stream_url.flv_pull_url.FULL_HD1' 2>/dev/null || echo "NOT_FOUND")
        
        # Extrahiere HLS URL
        hls_url=$(echo "${response}" | jq -r '.data.stream_url.hls_pull_url.FULL_HD1' 2>/dev/null || echo "NOT_FOUND")
        
        # RTMP URL ist normalerweise nicht direkt verfügbar, setzen wir auf NOT_FOUND
        rtmp_url="NOT_FOUND"
        
        echo "FLV_URL: ${flv_url}"
        echo "HLS_URL: ${hls_url}"
        echo "RTMP_URL: ${rtmp_url}"
    else
        echo "OFFLINE"
    fi
}

# Fehlerbehandlung
trap 'echo "ERROR: Script terminated unexpectedly"; exit 1' ERR

# Hauptausführung
if ! command -v curl >/dev/null 2>&1 || ! command -v jq >/dev/null 2>&1; then
    echo "ERROR: Required tools missing (curl or jq)"
    exit 1
fi

get_stream_url
exit 0
