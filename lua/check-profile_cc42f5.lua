#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "e6dc0146cc7df3f602f556a6ef9d814e942c01b4a588ff7de28edb82f5bc581c", "source_sha256": "cc42f5ac5bb81f85f36374ef4f2b53d7c2f9837b601cde5059849a307c543c5b", "target_language": "lua"}
-- check-profile.js — portiert nach lua
-- Quelle: javascript, OpenClaw@gateway2:tiktok-live-app/check-profile.js
-- Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

-- LEGACY PROTOTYPE: broad visual selectors may produce false positives.
-- Use tiktok-monitor/tiktok_dispatch.py for account-scoped classification.

local http = require("socket.http")
local https = require("ssl.https")
local ltn12 = require("ltn12")
local json = require("cjson")
local luasocket = require("socket")

local username = arg[1]
if not username then
    io.stderr:write("Usage: lua check-profile.lua <username>\n")
    os.exit(1)
end

-- Simple HTTP client implementation since Lua doesn't have Playwright equivalent
local function fetch_page(url)
    local response_body = {}
    local res, code, headers, status = https.request{
        url = url,
        sink = ltn12.sink.table(response_body),
        headers = {
            ["User-Agent"] = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"
        }
    }
    
    if code == 200 then
        return table.concat(response_body)
    else
        return nil, "HTTP Error: " .. tostring(code)
    end
end

-- Basic HTML parsing functions (very simplified compared to browser DOM)
local function find_element(html, pattern)
    return string.find(html, pattern) ~= nil
end

local function find_all_elements(html, pattern)
    local results = {}
    for match in string.gmatch(html, pattern) do
        table.insert(results, match)
    end
    return results
end

-- Main execution
local success, err = pcall(function()
    -- Fetch TikTok profile page
    local url = "https://www.tiktok.com/@" .. username
    local html, fetch_err = fetch_page(url)
    
    if not html then
        print(json.encode({error = true, message = fetch_err}))
        os.exit(1)
    end
    
    -- Wait a bit to simulate loading (not really applicable in this context)
    socket.sleep(2)
    
    -- Check 1: data-e2e="live-icon"
    local live_icon = find_element(html, 'data-e2e="live%-icon"')
    
    -- Check 2: LIVE Badge (basic text search)
    local live_badge_visible = find_element(html, 'LIVE') or find_element(html, 'LIVE</span>')
    
    -- Check 3: Simplified live border detection (just checking for presence of styling)
    local has_live_border = false
    local profile_patterns = {
        'img[^>]*data-e2e="avatar"[^>]*',
        'div[^>]*data-e2e="profile-avatar"[^>]*img',
        '[class*="avatar"][^>]*img'
    }
    
    for _, pattern in ipairs(profile_patterns) do
        local matches = find_all_elements(html, pattern)
        for _, match in ipairs(matches) do
            if string.find(match, "border%-color") or 
               string.find(match, "outline%-color") or 
               string.find(match, "box%-shadow") then
                has_live_border = true
                break
            end
        end
        if has_live_border then break end
    end
    
    -- Check 4: Live-Link
    local has_live_link = find_element(html, 'href="[^"]*/live[^"]*"')
    
    -- Check 5: Live-Indikator Klasse
    local live_indicator = find_element(html, '[class*="live%-indicator"]') or 
                           find_element(html, 'div[^>]*[class*="LiveBadge"][^>]*')
    
    local is_live = live_icon or live_badge_visible or has_live_border or has_live_link or live_indicator
    
    local result = {
        username = username,
        isLive = is_live,
        url = url,
        timestamp = os.date("!%Y-%m-%dT%H:%M:%SZ"),
        indicators = {
            liveIcon = live_icon,
            liveBadge = live_badge_visible,
            liveBorder = has_live_border,
            liveLink = has_live_link,
            liveIndicator = live_indicator
        }
    }
    
    print(json.encode(result))
    os.exit(is_live and 0 or 1)
end)

if not success then
    print(json.encode({error = true, message = tostring(err)}))
    os.exit(1)
end
