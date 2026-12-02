#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "0783ec9c0ea0e3649b8bb54c3555fc93d89888d6be6497d73047613afbfd10cb", "source_sha256": "bdd08cb7cb317990edf3c4e23730ea74210ea701ec4672659edbcc854c321666", "target_language": "lua"}
-- check-live.js — portiert nach lua
-- Quelle: javascript, OpenClaw@gateway2:tiktok-live-app/check-live.js
-- Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

-- LEGACY PROTOTYPE: retained for history only.
-- Use tiktok-monitor/tiktok_dispatch.py for operational checks.

local http = require("socket.http")
local ltn12 = require("ltn12")
local json = require("cjson")
local url = require("socket.url")

local username = arg[1] or 'example_creator'

-- Function to get room info from TikTok
local function getRoomInfo()
    local api_url = string.format("https://www.tiktok.com/api/live/detail/?aid=1988&roomID=%s", username)
    
    local response_body = {}
    local res, code, headers, status = http.request{
        url = api_url,
        sink = ltn12.sink.table(response_body)
    }
    
    if code == 200 then
        local body = table.concat(response_body)
        local data = json.decode(body)
        
        if data and data.data and data.data.liveRoomInfo then
            local room_info = data.data.liveRoomInfo
            return {
                isLive = room_info.status == 2 or room_info.status == "live",
                roomId = room_info.roomId or "",
                viewerCount = room_info.userCount or 0
            }
        end
    end
    
    return nil, "Failed to fetch room info"
end

-- Function to format current date/time in German format
local function getCurrentTime()
    local t = os.date("*t")
    return string.format("%02d.%02d.%04d %02d:%02d:%02d", 
                        t.day, t.month, t.year, t.hour, t.min, t.sec)
end

-- Main function to check live status
local function checkLiveStatus()
    local success, err = pcall(function()
        local state, error_msg = getRoomInfo()
        
        if state then
            if state.isLive then
                print(string.format("✅ @%s IST LIVE!", username))
                print(string.format("Stream ID: %s", state.roomId))
                print(string.format("Zuschauer: %s", state.viewerCount > 0 and state.viewerCount or 'unbekannt'))
                print(string.format("Startzeit: %s", getCurrentTime()))
            else
                print(string.format("❌ @%s ist NICHT live.", username))
            end
            os.exit(0)
        else
            print(string.format("Fehler beim Prüfen des Status: %s", error_msg))
            os.exit(1)
        end
    end)
    
    if not success then
        print(string.format("Fehler beim Prüfen des Status: %s", err))
        os.exit(1)
    end
end

checkLiveStatus()
