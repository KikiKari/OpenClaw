#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "37720d3fb262464412ad2720d4e79b022d051ff5198ea3c5075ab5de84d0311c", "source_sha256": "e45ad3f76644881e552858a435e133f2d7b303ae118b2ff872c4de7845436b6c", "target_language": "lua"}
-- ABSTRACTIONS_MANAGER.py — portiert nach lua
-- Quelle: python, OpenClaw@gateway2:ABSTRACTIONS_MANAGER.py
-- Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

--[[Kompatibilitaetseinstieg fuer den kanonischen Abstractions Manager.]]

local KANONISCHER_MANAGER = "/home/openclaw/.openclaw/workspace/abstractions/ABSTRACTIONS_MANAGER.py"

local function file_exists(path)
    local file = io.open(path, "r")
    if file then
        file:close()
        return true
    else
        return false
    end
end

if not file_exists(KANONISCHER_MANAGER) then
    error("Kanonischer Abstractions Manager fehlt: " .. KANONISCHER_MANAGER)
end

-- Fuehre das Python-Skript mit dem Lua-Python-Bridge aus (z.B. mit subprocess)
local command = "python3 " .. KANONISCHER_MANAGER
local success, _, exit_code = os.execute(command)

if not success then
    os.exit(exit_code or 1)
end
