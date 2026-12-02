#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "1a29c9e88edb8aa56611689931887439bcc77126061696274ff7c961b21ea4ad", "source_sha256": "2650544865ea01173e95c95ab46c2656bb0aba4302c38b2eee3c272f18ba937d", "target_language": "lua"}
-- backup_dbs.py — portiert nach lua
-- Quelle: python, OpenClaw@gateway2:tmp/backup_dbs.py
-- Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

--[[Backup docs.db and tree.db with timestamp into /workspace/db/backups]]
local os = require("os")
local io = require("io")
local lfs = require("lfs")

local function mkdir_p(path)
    local dirs = {}
    local current = ""
    for dir in string.gmatch(path, "[^/]+") do
        current = current .. "/" .. dir
        table.insert(dirs, current)
    end
    for _, dir in ipairs(dirs) do
        local mode = lfs.attributes(dir, "mode")
        if mode == nil then
            local success, err = lfs.mkdir(dir)
            if not success then
                error("Failed to create directory " .. dir .. ": " .. err)
            end
        elseif mode ~= "directory" then
            error("Path " .. dir .. " exists but is not a directory")
        end
    end
end

local workspace = os.getenv("OPENCLAW_WORKSPACE") or "/workspace"
local backup_dir = workspace .. "/db/backups"

-- Ensure backup_dir exists
mkdir_p(backup_dir)

local timestamp = os.date("%Y-%m-%d_%H-%M")

for _, db_name in ipairs({"docs.db", "tree.db"}) do
    local src = workspace .. "/" .. db_name
    local attr = lfs.attributes(src)
    if attr and attr.mode == "file" then
        local dest = backup_dir .. "/" .. timestamp .. "_" .. db_name .. ".bak"
        local src_file = io.open(src, "rb")
        local dest_file = io.open(dest, "wb")
        if src_file and dest_file then
            local content = src_file:read("*all")
            dest_file:write(content)
            src_file:close()
            dest_file:close()
            print("Backup created: " .. dest)
        else
            if src_file then src_file:close() end
            if dest_file then dest_file:close() end
            print("Failed to copy file: " .. src)
        end
    else
        print("Source db not found: " .. src)
    end
end
