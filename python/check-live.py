#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "cd5bfd2db4a785250a5fa1938d87ad343792781aa37b300e3fa0e394fd4dc214", "source_sha256": "c359490b2e3dc4b36d5ecbf94f7303d0eb3cb5cf5531b040dbb34c26499aa85d", "target_language": "python"}
# check-live.js — portiert nach python
# Quelle: javascript, OpenClaw@gateway1:tiktok-live-app/check-live.js
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

import sys
import asyncio
from datetime import datetime
import requests
import json

# @deprecated Legacy API probe. Not a canonical Live-status signal.
# See /home/openclaw/.openclaw/workspace/TIKTOK-CURRENT.md.

def get_room_info(username):
    """
    Holt Raum-Informationen für einen TikTok-Nutzer
    """
    # Entferne @ Zeichen vom Anfang des Nutzernamens
    clean_username = username.lstrip('@')
    
    # TikTok API Endpunkt für Raum-Informationen
    url = f"https://www.tiktok.com/api/live/detail/?aid=1988&roomID={clean_username}"
    
    headers = {
        'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36'
    }
    
    try:
        response = requests.get(url, headers=headers, timeout=10)
        response.raise_for_status()
        return response.json()
    except requests.RequestException as e:
        raise Exception(f"Netzwerkfehler: {str(e)}")

async def check_live_status():
    """
    Prüft den Live-Status eines TikTok-Nutzers
    """
    # Hole Nutzernamen aus Kommandozeilenargumenten oder verwende Standardwert
    username = sys.argv[1].lstrip('@') if len(sys.argv) > 1 else 'example_creator'
    
    try:
        # Hole Raum-Informationen
        data = get_room_info(username)
        
        # Prüfe ob Live-Status Informationen vorhanden sind
        if 'LiveRoomInfo' in data and data['LiveRoomInfo']:
            live_info = data['LiveRoomInfo']
            is_live = live_info.get('status') == 1  # 1 bedeutet live
            
            if is_live:
                print(f"✅ @{username} IST LIVE!")
                print(f"Stream ID: {live_info.get('roomId', 'unbekannt')}")
                print(f"Zuschauer: {live_info.get('viewerCount', 'unbekannt')}")
                print(f"Startzeit: {datetime.now().strftime('%d.%m.%Y, %H:%M:%S')}")
            else:
                print(f"❌ @{username} ist NICHT live.")
        else:
            # Fallback für andere Datenstruktur
            room_data = data.get('data', {})
            is_live = room_data.get('is_live', False)
            
            if is_live:
                print(f"✅ @{username} IST LIVE!")
                print(f"Stream ID: {room_data.get('room_id', 'unbekannt')}")
                print(f"Zuschauer: {room_data.get('viewer_count', 'unbekannt')}")
                print(f"Startzeit: {datetime.now().strftime('%d.%m.%Y, %H:%M:%S')}")
            else:
                print(f"❌ @{username} ist NICHT live.")
                
        sys.exit(0)
        
    except Exception as error:
        print(f"Fehler beim Prüfen des Status: {str(error)}")
        sys.exit(1)

if __name__ == "__main__":
    asyncio.run(check_live_status())
