#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "29bf6f0223c539c8ad9e14de533afa99aa6ec780bc24b67981d8848519fabb2b", "source_sha256": "bdd08cb7cb317990edf3c4e23730ea74210ea701ec4672659edbcc854c321666", "target_language": "python"}
# check-live.js — portiert nach python
# Quelle: javascript, OpenClaw@gateway2:tiktok-live-app/check-live.js
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# LEGACY PROTOTYPE: retained for history only.
# Use tiktok-monitor/tiktok_dispatch.py for operational checks.

import sys
import asyncio
from datetime import datetime
try:
    from TikTokLive import TikTokLiveClient
    from TikTokLive.types.events import WebcastRoomUserSeqEvent
except ImportError:
    print("Fehler: TikTokLive-Bibliothek nicht gefunden.")
    print("Installation: pip install TikTokLive")
    sys.exit(1)

username = sys.argv[1] if len(sys.argv) > 1 else 'example_creator'

# Stelle sicher, dass der Username mit @ beginnt
if not username.startswith('@'):
    username = '@' + username

client = TikTokLiveClient(unique_id=username)

async def check_live_status():
    try:
        # Verbindung herstellen und Rauminfo abrufen
        room_info = await client.get_room_info()
        
        if room_info.get("status") == "LIVE":
            print(f"✅ {username} IST LIVE!")
            print(f"Stream ID: {room_info.get('room_id', 'unbekannt')}")
            print(f"Zuschauer: {room_info.get('viewer_count', 'unbekannt')}")
            print(f"Startzeit: {datetime.now().strftime('%d.%m.%Y, %H:%M:%S')}")
        else:
            print(f"❌ {username} ist NICHT live.")
            
        sys.exit(0)
        
    except Exception as error:
        print(f"Fehler beim Prüfen des Status: {str(error)}")
        sys.exit(1)

if __name__ == "__main__":
    asyncio.run(check_live_status())
