#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "080065c20500bf4a8fe4cedd35e6db6a9bab2d558a37ba8e9192ad184a6bcef7", "source_sha256": "601a359ab9844f73b89e1e955e7b86d167e2f656a69150775789ece8be93b965", "target_language": "lua"}
-- tiktok-get-stream.js — portiert nach lua
-- Quelle: javascript, workspace@local:skills/tiktok-live/scripts/tiktok-get-stream.js
-- Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

-- TikTok Stream URL Extractor
-- Führt zuerst den profilgebundenen Status-Checker aus.
-- Nur bei bestätigtem Live-Status werden FLV-Netzwerk-URLs erfasst.
-- Offline wird keine Stream-URL ausgegeben.

local lfs = require('lfs')
local json = require('dkjson')
local http = require('socket.http')
local ltn12 = require('ltn12')
local os = os
local io = io
local string = string
local math = math
local table = table
local debug = debug

local rawUsername = arg[1]
if not rawUsername then
    io.stderr:write('Usage: lua tiktok-get-stream.lua <username>\n')
    os.exit(1)
end
local username = string.gsub(rawUsername, '^@+', '')
if username == '' then
    io.stderr:write('Username must not be empty\n')
    os.exit(1)
end

function rejectBusyNode()
    local limit = tonumber(os.getenv('TIKTOK_MAX_LOAD_PER_CPU'))
    if not limit or limit <= 0 then return end

    local cpuCount = math.max(1, #lfs.dir('/proc/cpuinfo') or 1)
    local loadavg = io.open('/proc/loadavg', 'r'):read('*a'):match('^(%S+)')
    local normalizedLoad = tonumber(loadavg) / cpuCount
    if normalizedLoad and normalizedLoad > limit then
        io.stderr:write(string.format('NODE_BUSY normalizedLoad=%.2f limit=%d\n', normalizedLoad, limit))
        os.exit(75)
    end
end

rejectBusyNode()

function verifyLiveStatus(username)
    local checkerPath = arg[0]:gsub('[^/\\]+$', '') .. 'tiktok-check-profile.lua'
    if not lfs.attributes(checkerPath) then
        io.stderr:write('Checker script not found: ' .. checkerPath .. '\n')
        return false
    end

    local handle = io.popen('lua "' .. checkerPath .. '" "' .. username .. '" 2>&1')
    if not handle then
        return false
    end
    local output = handle:read('*a')
    handle:close()

    local ok, result = pcall(json.decode, output)
    if ok and result and result.isLive == true then
        return true
    end

    return false
end

function getStreamUrl(username)
    if not verifyLiveStatus(username) then
        local msg = json.encode({
            username = username,
            isLive = false,
            error = 'User is not currently live.',
            timestamp = os.date('%Y-%m-%dT%H:%M:%SZ')
        })
        io.stderr:write(msg .. '\n')
        return false
    end

    -- Simulate browser navigation and network capture
    -- Since Lua has no built-in browser automation, we simulate the behavior:
    -- 1. Fetch the live page HTML
    -- 2. Extract FLV URLs from HTML and embedded JSON

    local url = 'https://www.tiktok.com/@' .. username .. '/live'
    local body, code, headers = http.request(url)
    if code ~= 200 then
        local msg = json.encode({
            username = username,
            isLive = false,
            error = 'Failed to fetch page: HTTP ' .. (code or 'unknown'),
            timestamp = os.date('%Y-%m-%dT%H:%M:%SZ')
        })
        io.stderr:write(msg .. '\n')
        return false
    end

    local flvUrls = {}

    -- Extract FLV URLs from HTML
    for u in string.gmatch(body, 'https?://[^"\'<> ]+%.flv[^"\'<> ]*') do
        table.insert(flvUrls, {
            url = u,
            type = 'network',
            timestamp = os.date('%Y-%m-%dT%H:%M:%SZ')
        })
    end

    -- Try to extract from SIGI_STATE JSON
    local sigi_state = string.match(body, '<script id="SIGI_STATE"[^>]*>(%b{})</script>')
    if sigi_state then
        local ok, data = pcall(json.decode, sigi_state)
        if ok and data and data.LiveRoom and data.LiveRoom.liveRoomUserInfo then
            local info = data.LiveRoom.liveRoomUserInfo
            if info.user and info.user.uniqueId and
               string.lower(info.user.uniqueId) == string.lower(username) and
               info.liveRoom and info.liveRoom.status == 2 then

                local domains = {
                    'tiktokcdn.com', 'tiktokcdn-eu.com', 'tiktokcdn-us.com',
                    'tiktokcdn-in.com', 'ttlivecdn.com'
                }

                function visit(value, depth)
                    if depth > 20 or depth < 0 then return end
                    if type(value) == 'string' then
                        if string.len(value) < 524288 and string.sub(value, 1, 1) == '{' or string.sub(value, 1, 1) == '[' then
                            local ok, parsed = pcall(json.decode, value)
                            if ok then visit(parsed, depth + 1) end
                        end
                        local u = value:match('^https?://([^/]+)')
                        if u then
                            local host = string.lower(u)
                            for _, d in ipairs(domains) do
                                if host == d or string.sub(host, -#('.' .. d)) == '.' .. d then
                                    local exp = value:match('expire=(%d+)')
                                    if not exp or tonumber(exp) * 1000 > os.time() * 1000 then
                                        if string.match(value, '%.flv') or string.match(value, '%.m3u8') then
                                            table.insert(flvUrls, {
                                                url = value,
                                                type = 'metadata',
                                                timestamp = os.date('%Y-%m-%dT%H:%M:%SZ')
                                            })
                                        end
                                    end
                                    break
                                end
                            end
                        end
                    elseif type(value) == 'table' then
                        for _, v in ipairs(value) do
                            visit(v, depth + 1)
                        end
                    end
                end

                visit(info.liveRoom, 0)
            end
        end
    end

    if #flvUrls == 0 then
        local msg = json.encode({
            username = username,
            isLive = false,
            error = 'No stream URLs found - user may not be live',
            timestamp = os.date('%Y-%m-%dT%H:%M:%SZ')
        })
        io.stderr:write(msg .. '\n')
        return false
    end

    -- Deduplicate
    local seen = {}
    local uniqueUrls = {}
    for _, item in ipairs(flvUrls) do
        if not seen[item.url] then
            seen[item.url] = true
            table.insert(uniqueUrls, item)
        end
    end

    -- Sort by quality
    local suffixRanks = {
        {'_origin.', 600}, {'_uhd_60.', 550}, {'_uhd.', 540},
        {'_hd_60.', 500}, {'_hd.', 450}, {'_sd.', 350}, {'_ld.', 250}
    }

    local function getQuality(url)
        for _, pair in ipairs(suffixRanks) do
            if string.match(url, pair[1]) then
                return pair[2]
            end
        end
        local match = string.match(url, '(%d+)p')
        if match then return tonumber(match) end
        return 0
    end

    table.sort(uniqueUrls, function(a, b)
        return getQuality(b.url) < getQuality(a.url)
    end)

    local result = {
        username = username,
        isLive = true,
        streamCount = #uniqueUrls,
        streams = uniqueUrls,
        vlcCommand = 'vlc "' .. uniqueUrls[1].url .. '"',
        timestamp = os.date('%Y-%m-%dT%H:%M:%SZ')
    }

    print(json.encode(result, { indent = true }))
    return true
end

local success = pcall(getStreamUrl, username)
if not success then
    local msg = json.encode({
        error = true,
        message = debug.traceback(),
        timestamp = os.date('%Y-%m-%dT%H:%M:%SZ')
    })
    io.stderr:write(msg .. '\n')
    os.exit(1)
end

os.exit(success and 0 or 1)
