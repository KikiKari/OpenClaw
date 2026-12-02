#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "8319954af4a6a6ad0fb7ffdb4f0baff2f517b19c4a9ec6d2237bb2917ddc6198", "source_sha256": "51f5b34ff6f398ed9eaabc321590a420a098ce02aa3fd8372b46d7bad8523c19", "target_language": "lua"}
-- check-nodes.ps1 — portiert nach lua
-- Quelle: powershell, OpenClaw@main:examples/check-nodes.ps1
-- Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

local http = require("socket.http")
local url = require("socket.url")
local ltn12 = require("ltn12")

-- Standardparameter
local Nodes = {"http://localhost:8080", "http://localhost:8081"}
local TimeoutSeconds = 5

-- Farben für die Ausgabe (ANSI Escape Codes)
local colors = {
    red = "\27[31m",
    green = "\27[32m",
    reset = "\27[0m"
}

-- Funktion zum Überprüfen der Knoten
local function check_nodes(nodes, timeout)
    for _, node in ipairs(nodes) do
        local health_url = node .. "/health"
        local response_body = {}
        
        -- Setze Timeout für HTTP-Anfragen
        http.TIMEOUT = timeout
        
        -- Versuche, die Health-URL abzurufen
        local success, code, headers, status = http.request{
            url = health_url,
            method = "GET",
            sink = ltn12.sink.table(response_body)
        }
        
        if success and code == 200 then
            print(colors.green .. "OK   " .. node .. " -> " .. code .. colors.reset)
        else
            local error_msg = "HTTP Error"
            if not success then
                error_msg = "Connection failed"
            elseif code then
                error_msg = "Status " .. tostring(code)
            end
            print(colors.red .. "FAIL " .. node .. " -> " .. error_msg .. colors.reset)
        end
    end
end

-- Hauptprogramm
check_nodes(Nodes, TimeoutSeconds)
