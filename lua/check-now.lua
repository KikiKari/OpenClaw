#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "3d05bde54aa4b5088794560e7106fd15ff3f430dd5b09d6873fe8c285c5277bc", "source_sha256": "aba9e4133d8c25ec468afdd7084ad0ebd41e058279a5f476f96412f6ab86f87f", "target_language": "lua"}
-- check-now.js — portiert nach lua
-- Quelle: javascript, OpenClaw@gateway1:tiktok-live-app/check-now.js
-- Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

-- @deprecated Legacy API probe. Not a canonical Live-status signal.
-- See /home/openclaw/.openclaw/workspace/TIKTOK-CURRENT.md.

local http = require("socket.http")
local ltn12 = require("ltn12")
local json = require("cjson")

-- Get username from command line arguments
local username = arg[1] and arg[1]:gsub("^@+", "") or "example_creator"

-- Function to make HTTP request
local function makeRequest(url)
    local response_body = {}
    local res, code, headers, status = http.request{
        url = url,
        sink = ltn12.sink.table(response_body)
    }
    
    if code == 200 then
        return table.concat(response_body)
    else
        return nil, "HTTP Error: " .. (status or code)
    end
end

-- Function to get room info
local function getRoomInfo()
    -- This is a simplified implementation since we don't have the exact tiktok-live-connector equivalent
    -- In a real implementation, you would need to reverse engineer TikTok's API or use a different library
    
    local api_url = "https://www.tiktok.com/node/share/live/" .. username
    local response, err = makeRequest(api_url)
    
    if not response then
        return nil, err
    end
    
    local success, data = pcall(json.decode, response)
    if not success then
        return nil, "JSON decode error"
    end
    
    return data
end

-- Main function
local function getStreamUrl()
    local state, err = getRoomInfo()
    
    if not state then
        print("ERROR:", err)
        os.exit(0)
    end
    
    -- Check if live stream data exists
    if state.LiveRoomInfo and state.LiveRoomInfo.status == 2 then
        local stream_url = state.LiveRoomInfo.streamData and state.LiveRoomInfo.streamData.pull_data and state.LiveRoomInfo.streamData.pull_data.stream_url
        if stream_url then
            print("FLV_URL:", stream_url.FLV or "NOT_FOUND")
            print("HLS_URL:", stream_url.HLS or "NOT_FOUND")
            print("RTMP_URL:", stream_url.RTMP or "NOT_FOUND")
        else
            print("OFFLINE")
        end
    else
        print("OFFLINE")
    end
    
    os.exit(0)
end

getStreamUrl()
