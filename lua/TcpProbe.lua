#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "73b562cbc4f785faa3ed34dd3c7a0e64164dc1872487b2a755ec8bc61d1a9046", "source_sha256": "c2b5c6193e772e1d85d1d38851933adae8efc85d22a8077ad5708434a5d6ad51", "target_language": "lua"}
-- TcpProbe.fs — portiert nach lua
-- Quelle: fsharp, OpenClaw@main:examples/TcpProbe.fs
-- Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

-- OpenClaw TCP port probe (Lua) — checks gateway nodes
local function probe(host, port, timeoutMs)
    local socket = require("socket")
    local tcp = socket.tcp()
    if not tcp then return false end

    -- Set timeout for connection attempt
    tcp:settimeout(timeoutMs / 1000)  -- Convert milliseconds to seconds

    local result, error = tcp:connect(host, port)
    tcp:close()

    return result ~= nil
end

local function main()
    local nodes = {
        {"localhost", 8080},
        {"localhost", 8081}
    }

    for _, node in ipairs(nodes) do
        local host, port = node[1], node[2]
        local status = probe(host, port, 3000) and "OK  " or "FAIL"
        print(status .. " " .. host .. ":" .. port)
    end
end

main()
