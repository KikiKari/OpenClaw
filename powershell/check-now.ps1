#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "d6c1810a1ebf1cd788bd5fb9a46b1e9fb2c972ea894c4faf0823436d22246763", "source_sha256": "aba9e4133d8c25ec468afdd7084ad0ebd41e058279a5f476f96412f6ab86f87f", "target_language": "powershell"}
# check-now.js — portiert nach powershell
# Quelle: javascript, OpenClaw@gateway1:tiktok-live-app/check-now.js
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# @deprecated Legacy API probe. Not a canonical Live-status signal.
# See /home/openclaw/.workspace/TIKTOK-CURRENT.md.

param(
    [string]$Username = 'example_creator'
)

# Remove leading @ symbols from username
if ($Username.StartsWith('@')) {
    $Username = $Username -replace '^@+', ''
}

try {
    # Since there's no direct equivalent to tiktok-live-connector in PowerShell,
    # we'll need to make HTTP requests manually using Invoke-RestMethod
    
    # TikTok web API endpoint for room info (this is a simplified approach)
    $url = "https://www.tiktok.com/api/live/detail/?aid=1988&roomID=$Username"
    
    # Add headers that TikTok expects
    $headers = @{
        'User-Agent' = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/91.0.4472.124 Safari/537.36'
        'Referer' = "https://www.tiktok.com/"
    }
    
    # Make the request
    $response = Invoke-RestMethod -Uri $url -Headers $headers -ErrorAction Stop
    
    # Check if live stream data exists and has stream URLs
    if ($response.LiveRoomInfo.room.status -eq 2 -and $response.LiveRoomInfo.room.stream_url) {
        $streamUrls = $response.LiveRoomInfo.room.stream_url
        
        Write-Output "FLV_URL: $(if ($streamUrls.flv_pull_url) { $streamUrls.flv_pull_url } else { 'NOT_FOUND' })"
        Write-Output "HLS_URL: $(if ($streamUrls.hls_pull_url) { $streamUrls.hls_pull_url } else { 'NOT_FOUND' })"
        Write-Output "RTMP_URL: $(if ($streamUrls.rtmp_pull_url) { $streamUrls.rtmp_pull_url } else { 'NOT_FOUND' })"
    } else {
        Write-Output "OFFLINE"
    }
} catch {
    Write-Output "ERROR: $($_.Exception.Message)"
} finally {
    exit 0
}
