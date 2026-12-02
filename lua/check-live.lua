#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "01942a63b59901141503bd8376aae0a72e6aa319eea18ef151eaeec608587a85", "source_sha256": "c359490b2e3dc4b36d5ecbf94f7303d0eb3cb5cf5531b040dbb34c26499aa85d", "target_language": "lua"}
-- check-live.js — portiert nach lua
-- Quelle: javascript, OpenClaw@gateway1:tiktok-live-app/check-live.js
-- Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

-- @deprecated Legacy API probe. Not a canonical Live-status signal.
-- See /home/openclaw/.openclaw/workspace/TIKTOK-CURRENT.md.

local http = require("socket.http")
local ltn12 = require("ltn12")
local json = require("cjson")
local url = require("socket.url")

-- Hilfsfunktion für HTTP-Anfragen
local function http_request(method, url, headers, body)
    local response_body = {}
    local request = {
        method = method,
        url = url,
        headers = headers or {},
        source = body and ltn12.source.string(body),
        sink = ltn12.sink.table(response_body)
    }
    
    local ok, code, headers, status = http.request(request)
    local response = table.concat(response_body)
    
    return ok, code, headers, response
end

-- Kommandozeilenargumente verarbeiten
local args = {...}
local username = args[1] or "example_creator"
username = string.gsub(username, "^@+", "") -- Entferne führende @

-- TikTok Live-Status prüfen
local function checkLiveStatus()
    local api_url = "https://www.tiktok.com/api/live/detail/?aid=1988&roomID=" .. username
    
    local ok, code, headers, response = http_request("GET", api_url)
    
    if not ok or code ~= 200 then
        print("Fehler beim Prüfen des Status: HTTP Fehler " .. tostring(code))
        os.exit(1)
    end
    
    local success, data = pcall(function()
        return json.decode(response)
    end)
    
    if not success then
        print("Fehler beim Prüfen des Status: Ungültige Antwort")
        os.exit(1)
    end
    
    if data.liveRoomUserInfo and data.liveRoomUserInfo.room then
        local room = data.liveRoomUserInfo.room
        if room.status == 2 then -- 2 bedeutet live
            print("✅ @" .. username .. " IST LIVE!")
            print("Stream ID: " .. tostring(room.id))
            print("Zuschauer: " .. tostring(room.user_count or "unbekannt"))
            print("Startzeit: " .. os.date("%d.%m.%Y %H:%M:%S"))
            os.exit(0)
        end
    end
    
    print("❌ @" .. username .. " ist NICHT live.")
    os.exit(0)
end

checkLiveStatus()
