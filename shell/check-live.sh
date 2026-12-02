#!/bin/bash
# abstraction-provenance: {"artifact_sha256": "35528a13d31b79236d365a075ac0836d84be2c03be2a44b751ffa277f9a2a74c", "source_sha256": "c359490b2e3dc4b36d5ecbf94f7303d0eb3cb5cf5531b040dbb34c26499aa85d", "target_language": "shell"}
# check-live.js — portiert nach shell
# Quelle: javascript, OpenClaw@gateway1:tiktok-live-app/check-live.js
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# @deprecated Legacy API probe. Not a canonical Live-status signal.
# See /home/openclaw/.openclaw/workspace/TIKTOK-CURRENT.md.

# TikTok username (remove leading @ symbols)
username="${1#@}"

# Default fallback if no username provided
if [[ -z "$username" ]]; then
    username="example_creator"
fi

# Function to check live status using curl
check_live_status() {
    # Fetch room info from TikTok's web API
    local response
    response=$(curl -s -L \
        --compressed \
        -H "User-Agent: Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36" \
        -H "Accept: application/json" \
        -H "Referer: https://www.tiktok.com/" \
        "https://www.tiktok.com/@${username}/live" \
    ) || {
        echo "Fehler beim Prüfen des Status: Netzwerkfehler" >&2
        exit 1
    }

    # Check if user exists and has live stream data
    if [[ "$response" == *"\"liveRoom\""* ]] && [[ "$response" == *"\"status\":\"live\""* ]]; then
        # Extract basic info using grep + sed (fallback approach)
        local stream_id=""
        local viewer_count=""
        
        # Try to extract stream ID
        stream_id=$(echo "$response" | grep -o '"roomId":"[^"]*' | cut -d'"' -f4 || echo "")
        
        # Try to extract viewer count  
        viewer_count=$(echo "$response" | grep -o '"viewerCount":[0-9]*' | cut -d':' -f2 || echo "")
        
        echo "✅ @$username IST LIVE!"
        echo "Stream ID: ${stream_id:-unbekannt}"
        echo "Zuschauer: ${viewer_count:-unbekannt}"
        echo "Startzeit: $(date '+%d.%m.%Y, %H:%M:%S')"
    else
        echo "❌ @$username ist NICHT live."
    fi
    
    exit 0
}

# Error handling wrapper
{
    check_live_status
} || {
    echo "Fehler beim Prüfen des Status: Unbekannter Fehler" >&2
    exit 1
}
