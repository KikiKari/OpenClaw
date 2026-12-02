#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "f86c32d9536b38d4454d0ca9cf11a9780f2f180fdfb7e8d0d90d08e540ae9fcb", "source_sha256": "ec25e54f5742292c5e08814a4c0a4fcad165fd0f2eee4607e9d5fe063f54f92f", "target_language": "lua"}
-- LogAnalyzer.fs — portiert nach lua
-- Quelle: fsharp, OpenClaw@main:examples/LogAnalyzer.fs
-- Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

-- OpenClaw log analyzer (Lua) — parses gateway access logs from stdin
local pattern = "^(%S+)%s+(INFO|WARN|ERROR)%s+(%S+)%s+(.+)$"

local counts = {
    INFO = 0,
    WARN = 0,
    ERROR = 0
}

for line in io.lines() do
    local timestamp, level, component, message = line:match(pattern)
    if level then
        counts[level] = counts[level] + 1
        if level == "ERROR" then
            print("⚠ " .. timestamp .. " [" .. component .. "] " .. message)
        end
    end
end

print("\n--- Summary ---")
print("ERROR: " .. counts.ERROR)
print("INFO: " .. counts.INFO)
print("WARN: " .. counts.WARN)
