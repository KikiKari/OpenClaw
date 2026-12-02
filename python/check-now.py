#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "9d285e302694573fb13bec3b9503d5505a34392b20c0fd7861e943a762d2de65", "source_sha256": "aba9e4133d8c25ec468afdd7084ad0ebd41e058279a5f476f96412f6ab86f87f", "target_language": "python"}
# check-now.js — portiert nach python
# Quelle: javascript, OpenClaw@gateway1:tiktok-live-app/check-now.js
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

import sys
import asyncio
import aiohttp
import json

# @deprecated Legacy API probe. Not a canonical Live-status signal.
# See /home/openclaw/.openclaw/workspace/TIKTOK-CURRENT.md.

class TikTokLiveConnector:
    def __init__(self, username):
        self.username = username
        self.base_url = "https://www.tiktok.com/api/live/detail/"
    
    async def get_room_info(self):
        params = {
            'aid': '1988',
            'room_id': '',
            'uniqueId': self.username,
            'sourceType': '54'
        }
        
        headers = {
            'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36'
        }
        
        async with aiohttp.ClientSession() as session:
            try:
                async with session.get(self.base_url, params=params, headers=headers) as response:
                    if response.status == 200:
                        data = await response.json()
                        live_info = data.get('LiveRoomInfo', {})
                        
                        return {
                            'isLive': live_info.get('status') == 2,
                            'streamUrl': {
                                'flv_url': live_info.get('stream_url', {}).get('rtmp_pull_url'),
                                'hls_url': live_info.get('stream_url', {}).get('hls_pull_url'),
                                'rtmp_url': live_info.get('stream_url', {}).get('rtmp_pull_url')
                            } if live_info.get('stream_url') else None
                        }
                    else:
                        raise Exception(f"HTTP {response.status}")
            except Exception as e:
                raise Exception(f"Failed to fetch room info: {str(e)}")

async def get_stream_url():
    username = sys.argv[1].lstrip('@') if len(sys.argv) > 1 else 'example_creator'
    connection = TikTokLiveConnector(username)
    
    try:
        state = await connection.get_room_info()
        
        if state['isLive'] and state['streamUrl']:
            print('FLV_URL:', state['streamUrl']['flv_url'] or 'NOT_FOUND')
            print('HLS_URL:', state['streamUrl']['hls_url'] or 'NOT_FOUND')
            print('RTMP_URL:', state['streamUrl']['rtmp_url'] or 'NOT_FOUND')
        else:
            print('OFFLINE')
    except Exception as e:
        print('ERROR:', str(e))
    
    sys.exit(0)

if __name__ == "__main__":
    asyncio.run(get_stream_url())
