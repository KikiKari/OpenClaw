#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "b0c2d10f8ab51fa16fcad0108870a07d1b6f25750bed4ee2de6a7752944b6765", "source_sha256": "4014e0481a6bcdf0b187f24f14803d9cc8965cd80dd501cbf5b9be069c10712a", "target_language": "lua"}
-- cluster-status.rb — portiert nach lua
-- Quelle: ruby, OpenClaw@main:examples/cluster-status.rb
-- Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

local http = require("socket.http")
local ltn12 = require("ltn12")
local json = require("cjson")

local nodes_env = os.getenv('OPENCLAW_NODES') or 'localhost:8080,localhost:8081'
local NODES = {}
for node in string.gmatch(nodes_env, "[^,]+") do
    table.insert(NODES, node)
end

local function check_node(host, port)
    local url = "http://" .. host .. ":" .. port .. "/health"
    local response_body = {}
    
    local response, status_code, headers = http.request{
        url = url,
        method = "GET",
        sink = ltn12.sink.table(response_body),
        timeout = 3
    }
    
    if response then
        return {
            node = host .. ":" .. port,
            status = status_code,
            ok = (status_code == 200)
        }
    else
        return {
            node = host .. ":" .. port,
            status = 0,
            ok = false,
            error = status_code
        }
    end
end

local results = {}
for _, node in ipairs(NODES) do
    local host, port = node:match("([^:]+):?(.*)")
    if port == "" then port = "8080" end
    table.insert(results, check_node(host, port))
end

for _, r in ipairs(results) do
    local status_icon = r.ok and "✓" or "✗"
    print(status_icon .. " " .. r.node .. " — " .. tostring(r.status))
end
