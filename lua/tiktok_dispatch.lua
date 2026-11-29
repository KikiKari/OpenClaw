#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "17bc035cf4f7a05de6f3a5b970bdaeb30ff5082ca1a0234d77e39715ddf11103", "source_sha256": "45aea0585b505f4595b62dea70da07f9651b9a258792f87151bc4daad2591185", "target_language": "lua"}
-- tiktok_dispatch.py — portiert nach lua
-- Quelle: python, workspace@local:tiktok-monitor/tiktok_dispatch.py
-- Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

--[[ Single public entry point for one-shot TikTok LIVE requests.

The cheap stateful Python resolver runs first. Bounded Playwright processes are
internal fallbacks only; callers must never invoke the Node scripts directly.
]]

local argparse = require("argparse")
local json = require("cjson")
local http = require("socket.http")
local ltn12 = require("ltn12")
local url = require("socket.url")
local posix = require("posix")

-- Constants
local EXIT_OFFLINE = 1
local EXIT_TECHNICAL = 2
local EXIT_USAGE = 64
local EXIT_OVERLOADED = 75
local HANDLE_RE = "^[A-Za-z0-9._]+$"
local URL_RE = "^https?://[^%s\"'<>]+$"
local MAX_CAPTURE = 1024 * 1024
local DEFAULT_MAX_ACTIVE = 1
local OFFLINE_RECHECK_DELAY_SECONDS = 8
local STREAM_USER_AGENT = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Safari/537.36"

local ROOT = os.getenv("PWD") or "."
local MONITOR = ROOT .. "/tiktok-monitor/tt-live.sh"
local PW_ENHANCED = ROOT .. "/skills/tiktok-live-mon"
local PW_BASIC = ROOT .. "/skills/tiktok-live/scripts"

local QUALITY_LABELS = {
    origin = "Original", uhd_60 = "1080p60", hd_60 = "720p60",
    hd = "720p", sd = "540p", ld = "360p", ao = "Audio",
}
local QUALITY_ORDER = {"origin", "uhd_60", "hd_60", "hd", "sd", "ld"}

-- Result class equivalent
local function create_result(status, method, exit_code, opts)
    opts = opts or {}
    return {
        status = status,
        method = method,
        exit_code = exit_code,
        url = opts.url,
        info = opts.info,
        qualities = opts.qualities,
        room_id = opts.room_id,
        source_data = opts.source_data
    }
end

local function max_active_dispatchers()
    local raw = os.getenv("TIKTOK_DISPATCH_MAX_ACTIVE") or tostring(DEFAULT_MAX_ACTIVE)
    local num = tonumber(raw)
    if num then
        return math.max(1, math.min(num, 32))
    end
    return DEFAULT_MAX_ACTIVE
end

local function acquire_dispatch_slot()
    local lock_root = os.getenv("TIKTOK_DISPATCH_LOCK_DIR") or "/tmp"
    posix.mkdir(lock_root, 0755)
    
    for slot = 0, max_active_dispatchers() - 1 do
        local lock_path = string.format("%s/openclaw-tiktok-dispatch-%d-%d.lock", 
                                       lock_root, os.getuid() or 0, slot)
        local fd = posix.open(lock_path, posix.O_CREAT + posix.O_RDWR, 0644)
        if fd then
            local success = posix.flock(fd, posix.LOCK_EX + posix.LOCK_NB)
            if success then
                return fd
            else
                posix.close(fd)
            end
        end
    end
    return nil
end

local function payload_for(result)
    local payload = {
        status = result.status,
        query_session = os.getenv("TIKTOK_QUERY_SESSION_ID"),
        execution = os.getenv("TIKTOK_EXECUTION_CONTEXT") or "auto",
        node = os.getenv("TIKTOK_NODE_ID"),
        method = result.method,
        exit_code = result.exit_code,
    }
    
    if result.url then payload.url = result.url end
    if result.info then payload.info = result.info end
    if result.qualities then payload.qualities = result.qualities end
    if result.room_id then payload.room_id = result.room_id end
    
    return payload
end

local function normalize_handle(raw)
    local value = string.gsub(string.lower(string.match(raw, "^%s*(.-)%s*$")), "^@", "")
    if string.len(value) < 1 or string.len(value) > 24 or not string.match(value, HANDLE_RE) then
        error("invalid TikTok handle; expected 1-24 letters, digits, dots, or underscores")
    end
    return value
end

local function run_bounded(command, timeout)
    -- This is a simplified implementation since Lua lacks direct subprocess control
    local stdout_file = os.tmpname()
    local stderr_file = os.tmpname()
    
    local cmd_str = table.concat(command, " ")
    local full_cmd = string.format("%s > %s 2> %s", cmd_str, stdout_file, stderr_file)
    
    local success, _, exit_code = os.execute(full_cmd)
    
    local stdout = ""
    local stderr = ""
    
    local f = io.open(stdout_file, "r")
    if f then
        stdout = f:read("*a") or ""
        f:close()
    end
    
    f = io.open(stderr_file, "r")
    if f then
        stderr = f:read("*a") or ""
        f:close()
    end
    
    os.remove(stdout_file)
    os.remove(stderr_file)
    
    local truncated = false
    if #stdout > MAX_CAPTURE then
        stdout = string.sub(stdout, 1, MAX_CAPTURE)
        truncated = true
    end
    if #stderr > MAX_CAPTURE then
        stderr = string.sub(stderr, 1, MAX_CAPTURE)
        truncated = true
    end
    
    if truncated then
        stderr = string.gsub(stderr, "%s*$", "") .. "\noutput truncated"
    end
    
    if not success then
        return nil, stdout, stderr
    end
    
    return exit_code, stdout, stderr
end

local function json_object(...)
    local texts = {...}
    local candidates = {}
    
    for _, text in ipairs(texts) do
        table.insert(candidates, text)
        for line in string.gmatch(text, "[^\r\n]+") do
            table.insert(candidates, line)
        end
    end
    
    for i = #candidates, 1, -1 do
        local candidate = string.gsub(candidates[i], "^%s*(.-)%s*$", "%1")
        if string.sub(candidate, 1, 1) == "{" then
            local success, value = pcall(json.decode, candidate)
            if success and type(value) == "table" then
                return value
            end
        end
    end
    
    return nil
end

local function find_url(stdout, data)
    if data then
        for _, key in ipairs({"url", "streamUrl", "stream_url"}) do
            local value = data[key]
            if type(value) == "string" and string.match(value, URL_RE) then
                return value
            end
        end
        
        local streams = data.streams
        if type(streams) == "table" then
            for _, stream in ipairs(streams) do
                if type(stream) == "table" then
                    local value = stream.url
                    if type(value) == "string" and string.match(value, URL_RE) then
                        return value
                    end
                end
            end
        end
    end
    
    for line in string.gmatch(stdout, "[^\r\n]+") do
        local value = string.gsub(line, "^%s*(.-)%s*$", "%1")
        if string.match(value, URL_RE) then
            return value
        end
    end
    
    return nil
end

local function stream_url_is_playable(url_str, timeout)
    local request = {
        url = url_str,
        headers = {
            ["User-Agent"] = STREAM_USER_AGENT,
            ["Accept"] = "application/vnd.apple.mpegurl,application/x-mpegURL,*/*",
            ["Referer"] = "https://www.tiktok.com/",
            ["Range"] = "bytes=0-4095",
        },
        method = "GET"
    }
    
    local body = {}
    request.sink = ltn12.sink.table(body)
    
    local ok, code, headers, status = http.request(request)
    
    if not ok then
        return false
    end
    
    local sample = table.concat(body)
    if code ~= 200 and code ~= 206 or #sample == 0 then
        return false
    end
    
    if string.find(string.lower(url_str), "%.m3u8") then
        return string.find(sample, "#EXTM3U") ~= nil
    end
    
    return true
end

local function restriction_text(...)
    local combined = string.lower(table.concat({...}, " "))
    local markers = {
        "restricted", "age%-restricted", "altersbeschränkt", "mature content",
        "login erforderlich", "stream became restricted",
    }
    
    for _, marker in ipairs(markers) do
        if string.find(combined, marker) then
            return true
        end
    end
    return false
end

local function dependency_text(...)
    local combined = string.lower(table.concat({...}, " "))
    local markers = {
        "cannot find module", "not installed", "command not found",
        "no such file", "executable doesn't exist",
    }
    
    for _, marker in ipairs(markers) do
        if string.find(combined, marker) then
            return true
        end
    end
    return false
end

local function offline_text(...)
    local combined = string.lower(table.concat({...}, " "))
    local markers = {
        "not currently live", "is not live", "user is offline", '"islive":false',
    }
    
    for _, marker in ipairs(markers) do
        if string.find(combined, marker) then
            return true
        end
    end
    return false
end

local function resolved_quality_from_url(url_str)
    for _, key in ipairs(QUALITY_ORDER) do
        if string.find(url_str, "_" .. key .. "%.") then
            return key
        end
    end
    
    if string.find(url_str, "_uhd%.") or string.find(url_str, "_full_hd") then
        return "uhd_60"
    end
    
    return "unknown"
end

local function qualities_from_streams(streams)
    if type(streams) ~= "table" then
        return {}
    end
    
    local merged = {}
    local seen = {}
    local order_map = {}
    
    for i, key in ipairs(QUALITY_ORDER) do
        order_map[key] = i
    end
    
    for _, stream in ipairs(streams) do
        if type(stream) == "table" then
            local url_str = stream.url
            if type(url_str) == "string" and url_str ~= "" then
                local base = string.gsub(url_str, "%?.*", "")
                if not seen[base] then
                    seen[base] = true
                    local key = stream.resolvedQuality or resolved_quality_from_url(url_str)
                    local container = stream.container or (string.find(url_str, "%.m3u8") and "hls" or "flv")
                    
                    if not merged[key] then
                        merged[key] = {
                            key = key,
                            label = QUALITY_LABELS[key] or key,
                            height = 0,
                            hls = nil,
                            flv = nil,
                            source = "playwright",
                        }
                    end
                    
                    if (container == "hls" or container == "flv") and not merged[key][container] then
                        merged[key][container] = url_str
                    end
                end
            end
        end
    end
    
    local result = {}
    for key, entry in pairs(merged) do
        table.insert(result, entry)
    end
    
    table.sort(result, function(a, b)
        if a.key == "ao" then
            return false
        elseif b.key == "ao" then
            return true
        elseif order_map[a.key] and order_map[b.key] then
            return order_map[a.key] < order_map[b.key]
        elseif order_map[a.key] then
            return true
        elseif order_map[b.key] then
            return false
        else
            return a.key < b.key
        end
    end)
    
    return result
end

local function merge_qualities(primary, secondary)
    local by_key = {}
    local ordered_keys = {}
    
    local function process_list(list)
        if type(list) ~= "table" then return end
        for _, entry in ipairs(list) do
            if type(entry) == "table" and entry.key then
                local key = entry.key
                if not by_key[key] then
                    by_key[key] = {}
                    for k, v in pairs(entry) do
                        by_key[key][k] = v
                    end
                    table.insert(ordered_keys, key)
                else
                    for _, container in ipairs({"hls", "flv"}) do
                        if not by_key[key][container] and entry[container] then
                            by_key[key][container] = entry[container]
                        end
                    end
                end
            end
        end
    end
    
    process_list(primary)
    process_list(secondary)
    
    local result = {}
    for _, key in ipairs(ordered_keys) do
        table.insert(result, by_key[key])
    end
    
    return result
end

local function python_first(operation, handle, timeout)
    local command = {"bash", MONITOR, operation, handle}
    if operation == "url" then
        table.insert(command, "--verbose")
        table.insert(command, "--json")
    end
    
    local code, stdout, stderr = run_bounded(command, timeout)
    local data = json_object(stdout, stderr)
    local url_str = find_url(stdout, data)
    local source = "python_api"
    
    -- Match source from stderr
    local match_start, match_end, capture = string.find(stderr, "# source:%s*([A-Za-z0-9_-]+)")
    if match_start then
        source = "python_" .. string.gsub(capture, "%-", "_")
    elseif type(data) == "table" and type(data.source) == "string" then
        source = "python_" .. string.gsub(data.source, "%-", "_")
    end
    
    if operation == "url" and code == 0 and url_str then
        local info = (type(data) == "table" and data.info) and data.info or nil
        local qualities = (type(data) == "table" and data.qualities) and data.qualities or nil
        local room_id = (type(data) == "table" and data.room_id) and tostring(data.room_id) or nil
        
        return create_result("live", source, 0, {
            url = url_str,
            info = (type(info) == "table" and info) and info or nil,
            qualities = (type(qualities) == "table" and qualities) and qualities or nil,
            room_id = room_id,
        })
    end
    
    if operation == "check" and data then
        local live = data.live
        if live == true and code == 0 then
            return create_result("live", "python_webcast", 0)
        end
        if live == false and code == EXIT_OFFLINE then
            return create_result("offline", "python_webcast", EXIT_OFFLINE)
        end
    end
    
    if code == EXIT_OFFLINE then
        return create_result("offline", source, EXIT_OFFLINE)
    end
    
    local status = dependency_text(stdout, stderr) and "dependency_missing" or "technical_error"
    return create_result(status, source, EXIT_TECHNICAL)
end

local function direct_media_fallback(handle, timeout)
    local candidates = {
        {
            "direct_streamlink",
            {"streamlink", "--stream-url", "https://www.tiktok.com/@" .. handle .. "/live", "720p,best,480p,360p,worst"}
        },
        {
            "direct_yt_dlp",
            {"yt-dlp", "-g", "-f", "best[height<=720]/best", "https://www.tiktok.com/@" .. handle .. "/live"}
        }
    }
    
    local available = false
    for _, candidate in ipairs(candidates) do
        local method, command = candidate[1], candidate[2]
        local code, stdout, stderr = run_bounded(command, math.min(timeout, 45))
        
        if code == nil and dependency_text(stderr) then
            goto continue
        end
        
        available = true
        local url_str = find_url(stdout, json_object(stdout, stderr))
        if code == 0 and url_str and stream_url_is_playable(url_str, timeout) then
            return create_result("live", method, 0, {url = url_str})
        end
        
        ::continue::
    end
    
    return create_result(
        available and "technical_error" or "dependency_missing",
        "direct_media_fallbacks",
        EXIT_TECHNICAL
    )
end

local function node_fallback(operation, handle, quality, timeout)
    local candidates
    
    if operation == "check" then
        candidates = {
            {"playwright_enhanced", PW_ENHANCED .. "/tiktok-check-profile.js", {handle}},
            {"playwright_basic", PW_BASIC .. "/tiktok-check-profile.js", {handle}},
        }
    else
        candidates = {
            {"playwright_streamlink_ytdlp", PW_ENHANCED .. "/tiktok-get-stream.js", {handle, quality, "--json"}},
            {"playwright_network_basic", PW_BASIC .. "/tiktok-get-stream.js", {handle, "--json"}},
        }
    end
    
    local statuses = {}
    for _, candidate in ipairs(candidates) do
        local method, script, extra = candidate[1], candidate[2], candidate[3]
        local command = {"node", script}
        for _, arg in ipairs(extra) do
            table.insert(command, arg)
        end
        
        local code, stdout, stderr = run_bounded(command, timeout)
        local data = json_object(stdout, stderr)
        local url_str = find_url(stdout, data)
        
        if restriction_text(stdout, stderr, data and json.encode(data) or "") then
            return create_result("restricted", method, EXIT_OFFLINE, {source_data = data})
        end
        
        if code == 0 and operation == "url" and url_str then
            if stream_url_is_playable(url_str, timeout) then
                local qualities = (data and data.streams) and qualities_from_streams(data.streams) or {}
                return create_result("live", method, 0, {
                    url = url_str,
                    qualities = (#qualities > 0) and qualities or nil,
                    source_data = data,
                })
            end
            table.insert(statuses, "technical_error")
        elseif data and (data.live == false or data.isLive == false) then
            table.insert(statuses, "offline")
        elseif code == 0 and operation == "check" and data then
            local live = data.live or data.isLive
            if live == true then
                return create_result("live", method, 0, {source_data = data})
            end
        elseif offline_text(stdout, stderr, data and json.encode(data) or "") then
            table.insert(statuses, "offline")
        else
            table.insert(statuses, dependency_text(stdout, stderr) and "dependency_missing" or "technical_error")
        end
    end
    
    if #statuses > 0 and all_values(statuses, "offline") then
        return create_result("offline", "all_node_fallbacks", EXIT_OFFLINE)
    end
    
    if #statuses > 0 and all_values(statuses, "dependency_missing") then
        return create_result("dependency_missing", "all_node_fallbacks", EXIT_TECHNICAL)
    end
    
    return create_result("technical_error", "all_available_methods", EXIT_TECHNICAL)
end

local function all_values(tbl, value)
    for _, v in ipairs(tbl) do
        if v ~= value then
            return false
        end
    end
    return true
end

local function dispatch(args)
    local slot = acquire_dispatch_slot()
    local final
    
    if not slot then
        final = create_result("overloaded", "concurrency_preflight", EXIT_OVERLOADED)
    else
        local success, err = pcall(function()
            local first = python_first(args.operation, args.handle, args.timeout)
            
            if args.operation == "url" and first.status == "live" and first.url then
                final = first
            else
                local direct = nil
                if args.operation == "url" and first.status == "offline" then
                    direct = direct_media_fallback(args.handle, args.timeout)
                end
                
                local fallback = direct
                if not (direct and direct.status == "live") then
                    fallback = node_fallback(args.operation, args.handle, args.quality, args.timeout)
                end
                
                if first.status == "offline" and fallback.status == "offline" then
                    posix.sleep(OFFLINE_RECHECK_DELAY_SECONDS)
                    local recheck = python_first(args.operation, args.handle, args.timeout)
                    
                    if recheck.status == "live" then
                        fallback = recheck
                    elseif recheck.status ~= "offline" then
                        fallback = create_result("technical_error", "offline_recheck_inconclusive", EXIT_TECHNICAL)
                    elseif args.operation == "url" then
                        local direct_recheck = direct_media_fallback(args.handle, args.timeout)
                        if direct_recheck.status == "live" then
                            fallback = direct_recheck
                        end
                    end
                end
                
                if fallback.status == "offline" and first.status ~= "offline" then
                    final = create_result("technical_error", "source_disagreement", EXIT_TECHNICAL)
                elseif fallback.status == "live" or fallback.status == "offline" or fallback.status == "restricted" then
                    final = fallback
                    if not string.find(fallback.method, "^python_") then
                        -- Identity sync would go here
                    end
                    if fallback.status == "live" then
                        -- Enrich live result would go here
                    end
                elseif first.status == "live" then
                    final = first
                else
                    final = fallback
                end
            end
        end)
        
        if not success then
            print("Error during dispatch: " .. tostring(err))
            final = create_result("technical_error", "dispatch_exception", EXIT_TECHNICAL)
        end
        
        -- Release slot
        if slot then
            posix.close(slot)
        end
    end
    
    local payload = payload_for(final)
    if args.json or args.operation == "check" or final.status == "overloaded" then
        print(json.encode(payload))
    elseif final.url then
        print(final.url)
    end
    
    if args.json and (final.status == "offline" or final.status == "restricted") then
        return 0
    end
    
    return final.exit_code
end

local function main()
    local parser = argparse.ArgumentParser({description = "Single public entry point for one-shot TikTok LIVE requests."})
    parser:argument("operation", "Operation to perform"):choices({"check", "url"})
    parser:argument("handle", "TikTok handle"):convert(normalize_handle)
    parser:flag("--json", "Output JSON format")
    parser:option("--quality", "Stream quality"):choices({
        "ld", "sd", "hd", "hd_60", "uhd_60", "origin", "auto",
        "360p", "540p", "720p", "720p60", "1080p60", "original"
    }):default("hd")
    parser:option("--timeout", "Timeout in seconds"):convert(tonumber):default(45)
    
    local args = parser:parse()
    os.exit(dispatch(args))
end

main()
