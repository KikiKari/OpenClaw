#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "4ec433e667bc1d6a8a663b6ec8c0fa3b8cb22be1337eee2d430e2ff9c05fea68", "source_sha256": "f834c7f0b77fc283e7f0d2ec1c386facc1ecd917d407a7c24c6700b9276355e3", "target_language": "powershell"}
# check-now.js — portiert nach powershell
# Quelle: javascript, OpenClaw@gateway2:tiktok-live-app/check-now.js
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

<#
.LEGACY PROTOTYPE: retained for history only.
.Use tiktok-monitor/tiktok_dispatch.py for operational checks.
#>

param(
    [string]$Username = "example_creator"
)

function Get-TikTokRoomInfo {
    param([string]$User)
    
    try {
        # Using Invoke-RestMethod to call TikTok's API directly
        $url = "https://www.tiktok.com/api/live/detail/?aid=1988&roomID=$User&screen_width=1920&screen_height=1080&browser_language=en&_signature="
        $response = Invoke-RestMethod -Uri $url -UserAgent "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36"
        
        # Check if live stream data exists
        if ($response.LiveRoomInfo.room)



 {
            $roomId = $response.LiveRoomInfo.room.id
            $flvUrl = "https://pull-flv-l11.tiktokcdn.com/stage/stream-$roomId.flv"
            $hlsUrl = "https://pull-hls-l11.tiktokcdn.com/stage/stream-$roomId.m3u8"
            
            Write-Output "FLV_URL: $flvUrl"
            Write-Output "HLS_URL: $hlsUrl"
            Write-Output "RTMP_URL: NOT_FOUND"
        } else {
            Write-Output "OFFLINE"
        }
    } catch {
        Write-Output "ERROR: $($_.Exception.Message)"
    }
}

Get-TikTokRoomInfo -User $Username
