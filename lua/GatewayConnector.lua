#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "ec2b6ffbbdf03b3fb28a09eba4fee81b27f61831e45b1b0bc8a00a61f32af89b", "source_sha256": "9dae1ae02d88adc12af0be33e04a09bc63a03cbd30c5de42bce72544cac8891d", "target_language": "lua"}
-- GatewayConnector.java — portiert nach lua
-- Quelle: java, OpenClaw@main:examples/GatewayConnector.java
-- Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

local http = require("socket.http")
local ltn12 = require("ltn12")
local socket = require("socket")

local GatewayConnector = {}
GatewayConnector.__index = GatewayConnector

function GatewayConnector:new(baseUrl)
    local connector = {
        baseUrl = baseUrl,
        timeout = 5
    }
    setmetatable(connector, GatewayConnector)
    return connector
end

function GatewayConnector:checkHealth()
    local url = self.baseUrl .. "/health"
    local response_body = {}
    
    local _, status_code, _, _ = http.request{
        url = url,
        method = "GET",
        sink = ltn12.sink.table(response_body),
        timeout = self.timeout
    }
    
    return status_code
end

local function main()
    local url = arg[1] or "http://localhost:8080"
    local connector = GatewayConnector:new(url)
    local status = connector:checkHealth()
    print("Gateway " .. url .. " -> HTTP " .. status)
end

main()
