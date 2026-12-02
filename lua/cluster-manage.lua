#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "664aef3baa7257346622400a9e621a10ad65b0d38966c921baf2a98c35dc42c4", "source_sha256": "114fbf96a97520dcaaa500856f24e0a322ef5d74f968eb5c209a1df6a3b39a06", "target_language": "lua"}
-- cluster-manage.ps1 — portiert nach lua
-- Quelle: powershell, OpenClaw@main:examples/cluster-manage.ps1
-- Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

-- OpenClaw cluster management -- Lua

local http = require("socket.http")
local ltn12 = require("ltn12")
local json = require("cjson")

local args = {...}
local action = "Health"
local nodes = {"http://localhost:8080", "http://localhost:8081"}
local timeout_sec = 5

-- Parse command line arguments
for i, arg in ipairs(args) do
    if arg == "-Action" and args[i+1] then
        action = args[i+1]
    elseif arg == "-Nodes" and args[i+1] then
        nodes = {}
        for node in string.gmatch(args[i+1], "[^,]+") do
            table.insert(nodes, node)
        end
    elseif arg == "-TimeoutSec" and args[i+1] then
        timeout_sec = tonumber(args[i+1])
    end
end

-- Function to make HTTP requests
local function invoke_node_request(uri, method)
    method = method or "GET"
    local response_body = {}
    
    local res, code, headers, status = http.request{
        url = uri,
        method = method,
        sink = ltn12.sink.table(response_body),
        timeout = timeout_sec
    }
    
    if res then
        return {
            success = true,
            status_code = code,
            body = table.concat(response_body)
        }
    else
        return {
            success = false,
            status_code = 0,
            error = code or "Unknown error"
        }
    end
end

-- Format table for output
local function format_table(data)
    local widths = {}
    for _, row in ipairs(data) do
        for i, cell in ipairs(row) do
            widths[i] = math.max(widths[i] or 0, #tostring(cell))
        end
    end
    
    for _, row in ipairs(data) do
        local line = ""
        for i, cell in ipairs(row) do
            line = line .. tostring(cell) .. string.rep(" ", widths[i] - #tostring(cell) + 2)
        end
        print(line)
    end
end

if action == "Health" then
    local results = {}
    local failed_count = 0
    
    for _, node in ipairs(nodes) do
        local r = invoke_node_request(node .. "/health")
        local status = r.success and "OK" or "FAIL"
        table.insert(results, {Node = node, Status = status, Code = r.status_code})
        if not r.success then
            failed_count = failed_count + 1
        end
    end
    
    -- Print header
    format_table({{"Node", "Status", "Code"}})
    -- Print results
    for _, result in ipairs(results) do
        format_table({{result.Node, result.Status, result.Code}})
    end
    
    if failed_count > 0 then
        print("WARNING: " .. failed_count .. " node(s) unreachable")
        os.exit(1)
    end
    
elseif action == "Restart" then
    for _, node in ipairs(nodes) do
        print("Restarting " .. node .. "...")
        local r = invoke_node_request(node .. "/admin/restart", "POST")
        if r.success then
            print("  OK")
        else
            print("  WARN: " .. r.error)
        end
    end
    
elseif action == "Status" then
    for _, node in ipairs(nodes) do
        local r = invoke_node_request(node .. "/status")
        if r.success then
            print(node .. ": " .. r.body)
        else
            print(node .. ": " .. r.error)
        end
    end
end
