#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "d626777199ec5aa472bec7087148f0872d1beb38050092a01006307980b1bce8", "source_sha256": "f7457ec6452a4969ad6708091f75664b03dee50579a9e0760734e91cbf81285d", "target_language": "lua"}
-- client.py — portiert nach lua
-- Quelle: python, OpenClaw@main:openclaw/client.py
-- Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

local json = require("cjson")
local http = require("socket.http")
local ltn12 = require("ltn12")

local GatewayClient = {}
GatewayClient.__index = GatewayClient

--- HTTP client for a single OpenClaw gateway node.
-- @param url string
-- @param timeout number (optional, default: 5)
function GatewayClient:new(url, timeout)
    local instance = {
        url = url:gsub("/$", ""),  -- Entfernt abschließende Schrägstriche
        timeout = timeout or 5
    }
    setmetatable(instance, self)
    return instance
end

--- Prüft den Gesundheitszustand des Gateways
-- @return table
function GatewayClient:health()
    local response_body = {}
    local _, status_code, response_headers, status_line = http.request{
        url = self.url .. "/health",
        sink = ltn12.sink.table(response_body),
        timeout = self.timeout
    }

    if status_code ~= 200 then
        error("HTTP request failed with status: " .. tostring(status_line))
    end

    local response_str = table.concat(response_body)
    return json.decode(response_str)
end

--- Sendet eine Payload an das Gateway
-- @param payload table
-- @param endpoint string (optional, default: "/api/agent")
-- @return table
function GatewayClient:send(payload, endpoint)
    endpoint = endpoint or "/api/agent"
    local json_data = json.encode(payload)
    
    local response_body = {}
    local _, status_code, response_headers, status_line = http.request{
        url = self.url .. endpoint,
        method = "POST",
        headers = {
            ["Content-Type"] = "application/json",
            ["Content-Length"] = #json_data
        },
        source = ltn12.source.string(json_data),
        sink = ltn12.sink.table(response_body),
        timeout = self.timeout
    }

    if status_code ~= 200 then
        error("HTTP request failed with status: " .. tostring(status_line))
    end

    local response_str = table.concat(response_body)
    return json.decode(response_str)
end

return GatewayClient
