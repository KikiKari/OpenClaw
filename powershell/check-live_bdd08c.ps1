#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "b0fff37d9db9200628163f1f1e9eea7090e31c647b3925a05eb99c62d1587569", "source_sha256": "bdd08cb7cb317990edf3c4e23730ea74210ea701ec4672659edbcc854c321666", "target_language": "powershell"}
# check-live.js — portiert nach powershell
# Quelle: javascript, OpenClaw@gateway2:tiktok-live-app/check-live.js
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# LEGACY PROTOTYPE: retained for history only.
# Use tiktok-monitor/tiktok_dispatch.py for operational checks.

param(
    [string]$Username = "example_creator"
)

function Check-LiveStatus {
    try {
        # Since there's no direct equivalent to tiktok-live-connector in PowerShell,
        # we'll simulate the behavior using web requests to TikTok's API endpoints.
        # This is a simplified version and may need adjustments based on TikTok's current API.
        
        $headers = @{
            "User-Agent" = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/91.0.4472.124 Safari/537.36"
            "Referer" = "https://www.tiktok.com/"
        }
        
        # First, get user info to verify the user exists and get room ID if live
        $userInfoUrl = "https://www.tiktok.com/api/user/detail/?uniqueId=$Username&language=en"
        $userInfoResponse = Invoke-WebRequest -Uri $userInfoUrl -Headers $headers -UseBasicParsing
        $userInfo = $userInfoResponse.Content | ConvertFrom-Json
        
        if (-not $userInfo.userInfo) {
            Write-Error "Fehler beim Prüfen des Status: Benutzer nicht gefunden"
            exit 1
        }
        
        # Check if user is currently live by checking for roomId in liveRoom info
        $isLive = $false
        $roomId = $null
        $viewerCount = $null
        
        # Try to get live stream info
        if ($userInfo.userInfo.liveRoom) {
            $roomId = $userInfo.userInfo.liveRoom.roomId
            $viewerCount = $userInfo.userInfo.liveRoom.userCount
            if ($roomId -and $roomId -ne "0") {
                $isLive = $true
            }
        }
        
        # Alternative method: check livestream endpoint directly
        if (-not $isLive) {
            try {
                $liveUrl = "https://webcast.tiktok.com/webcast/room/info/?room_id=&unique_id=$Username"
                $liveResponse = Invoke-WebRequest -Uri $liveUrl -Headers $headers -UseBasicParsing -ErrorAction Stop
                $liveData = $liveResponse.Content | ConvertFrom-Json
                
                if ($liveData.data.room) {
                    $roomId = $liveData.data.room.id
                    $viewerCount = $liveData.data.room.viewer_count
                    $isLive = $true
                }
            } catch {
                # If this fails, we assume user is not live
            }
        }
        
        if ($isLive) {
            Write-Host "✅ @$Username IST LIVE!"
            Write-Host "Stream ID: $roomId"
            Write-Host "Zuschauer: $($viewerCount ?? 'unbekannt')"
            Write-Host "Startzeit: $((Get-Date).ToString('dd.MM.yyyy HH:mm:ss'))"
        } else {
            Write-Host "❌ @$Username ist NICHT live."
        }
        
        exit 0
    } catch {
        Write-Error "Fehler beim Prüfen des Status: $($_.Exception.Message)"
        exit 1
    }
}

Check-LiveStatus
