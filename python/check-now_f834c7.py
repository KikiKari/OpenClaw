#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "e4a403931829ffd10c49e35a128108d1726cae89786d03f5e26e83fb7348fde6", "source_sha256": "f834c7f0b77fc283e7f0d2ec1c386facc1ecd917d407a7c24c6700b9276355e3", "target_language": "python"}
# check-now.js — portiert nach python
# Quelle: javascript, OpenClaw@gateway2:tiktok-live-app/check-now.js
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# LEGACY PROTOTYPE: retained for history only.
# Use tiktok-monitor/tiktok_dispatch.py for operational checks.

import sys
import asyncio
from TikTokLive import TikTokLiveClient
from TikTokLive.types import FailedConnectionResponse, AlreadyConnectingResponse

username = sys.argv[1] if len(sys.argv) > 1 else 'example_creator'

async def get_stream_url():
    client = TikTokLiveClient(unique_id=username)
    
    try:
        await client.connect()
        
        if client.room_info and client.room_info.live_room:
            stream_url = client.room_info.live_room.stream_url
            
            if stream_url:
                print('FLV_URL:', stream_url.flv_pull_url or 'NOT_FOUND')
                print('HLS_URL:', stream_url.hls_pull_url or 'NOT_FOUND')
                
                # RTMP URL is not directly available in the same way as JS version
                # but we can try to construct it or look for it in available data
                rtmp_url = getattr(stream_url, 'rtmp_push_url', None)
                print('RTMP_URL:', rtmp_url or 'NOT_FOUND')
            else:
                print('OFFLINE')
        else:
            print('OFFLINE')
            
    except Exception as e:
        print('ERROR:', str(e))
    finally:
        # Disconnect the client
        if client.connected:
            await client.disconnect()
        sys.exit(0)

# Run the async function
asyncio.run(get_stream_url())
