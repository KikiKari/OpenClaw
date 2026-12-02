#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "f6c6887ecf3c950fea9ca0e48edaaee04776234f5c589e7440db5f88316dc8fa", "source_sha256": "85df6bc74a52c2dd1977cbff1fc1709e56dd7f91c0d7a8ca8ab566fe4e2759ca", "target_language": "lua"}
-- db_maintainer_fixed.py — portiert nach lua
-- Quelle: python, OpenClaw@gateway2: .openclaw/tmp/db_maintainer_fixed.py
-- Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

-- Database Maintainer Sub-Agent (Fixed)
-- Automated database maintenance with hourly checks, backups (3 days retention),
-- and tree command execution for important/openclaw-tree.txt.

local os = os
local io = io
local math = math
local string = string
local table = table
local pairs = pairs
local ipairs = ipairs
local type = type
local tonumber = tonumber
local tostring = tostring
local setmetatable = setmetatable
local os_time = os.time
local os_date = os.date
local os_difftime = os.difftime

local function mkdir_p(path)
    local ok, err = os.execute("mkdir -p '" .. path .. "'")
    return ok == 0
end

local function file_exists(path)
    local f = io.open(path, "r")
    if f then
        f:close()
        return true
    end
    return false
end

local function read_file(path)
    local f = io.open(path, "r")
    if not f then return nil end
    local content = f:read("*all")
    f:close()
    return content
end

local function write_file(path, content)
    local f = io.open(path, "w")
    if not f then return false end
    f:write(content)
    f:close()
    return true
end

local function copy_file(src, dst)
    local content = read_file(src)
    if not content then return false end
    return write_file(dst, content)
end

local function glob(workspace, pattern)
    local result = {}
    local cmd = "find '" .. workspace .. "' -name '" .. pattern .. "' -type f 2>/dev/null"
    local f = io.popen(cmd)
    if f then
        for line in f:lines() do
            table.insert(result, line)
        end
        f:close()
    end
    return result
end

local function get_file_hash(filepath)
    local content = read_file(filepath)
    if not content then return nil end
    local md5 = require("crypto").md5(content)
    if not md5 then return nil end
    return md5
end

local function run_command(cmd)
    local f = io.popen(cmd .. " 2>&1", "r")
    if not f then return nil, "failed to open pipe" end
    local output = f:read("*all")
    local status = f:close()
    if status == true then status = 0 end
    return output, status
end

local WORKSPACE = os.getenv("OPENCLAW_WORKSPACE") or "/workspace"
local DB_DIR = WORKSPACE .. "/db"
local BACKUP_DIR = DB_DIR .. "/backups"
local LOG_DIR = WORKSPACE .. "/logs/db-maintainer"
local IMPORTANT_DIR = WORKSPACE .. "/important"

mkdir_p(BACKUP_DIR)
mkdir_p(LOG_DIR)

local Logger = {}
Logger.__index = Logger

function Logger:new()
    local today = os_date("%Y-%m-%d")
    local instance = {
        log_file = LOG_DIR .. "/" .. today .. ".log"
    }
    setmetatable(instance, self)
    return instance
end

function Logger:log(level, message)
    local timestamp = os_date("%Y-%m-%d %H:%M:%S")
    local line = "[" .. timestamp .. "] [" .. level .. "] " .. message
    print(line)
    write_file(self.log_file, line .. "\n", "a")
end

function Logger:info(msg) self:log("INFO", msg) end
function Logger:warn(msg) self:log("WARN", msg) end
function Logger:error(msg) self:log("ERROR", msg) end

local DatabaseMaintainer = {}
DatabaseMaintainer.__index = DatabaseMaintainer

function DatabaseMaintainer:new()
    local instance = {
        logger = Logger:new(),
        state_file = DB_DIR .. "/maintainer_state.json",
        retention_days = 3
    }
    setmetatable(instance, self)
    return instance
end

function DatabaseMaintainer:load_state()
    if file_exists(self.state_file) then
        local content = read_file(self.state_file)
        if content then
            local ok, state = pcall(function()
                local json = require("cjson")
                return json.decode(content)
            end)
            if ok then return state end
        end
    end
    return {
        last_check = nil,
        last_backup = nil,
        last_tree_update = nil,
        file_hashes = {}
    }
end

function DatabaseMaintainer:save_state(state)
    local ok, json = pcall(function()
        return require("cjson").encode(state)
    end)
    if ok then
        write_file(self.state_file, json)
    else
        self.logger:error("Failed to encode state: " .. tostring(json))
    end
end

function DatabaseMaintainer:get_file_hash(filepath)
    return get_file_hash(filepath)
end

function DatabaseMaintainer:run_tree_command()
    local output, status = run_command("tree -a -L 6 '" .. WORKSPACE .. "'")
    if status == 0 then
        self.logger:info("tree command succeeded")
        return output
    else
        self.logger:warn("tree command failed (code " .. tostring(status) .. "): " .. (output or ""))
    end

    -- Fallback using find
    output, status = run_command("find '" .. WORKSPACE .. "' -maxdepth 6 -print")
    if status == 0 then
        self.logger:info("fallback find command succeeded")
        return output
    else
        self.logger:error("fallback find failed: " .. (output or ""))
    end
    return nil
end

function DatabaseMaintainer:update_tree_file(tree_output)
    if not tree_output then return false end
    local tree_file = IMPORTANT_DIR .. "/openclaw-tree.txt"
    local header = "# OpenClaw Workspace Tree\n# Generated: " .. os_date("%Y-%m-%dT%H:%M:%S") .. "\n# Command: tree -a -L 6 " .. WORKSPACE .. "\n# This file is auto‑generated by db‑maintainer\n\n"
    return write_file(tree_file, header .. tree_output)
end

function DatabaseMaintainer:scan_documentations()
    local docs = {}
    local patterns = {"*.md", "**/*.md"}
    for _, pattern in ipairs(patterns) do
        local files = glob(WORKSPACE, pattern)
        for _, filepath in ipairs(files) do
            if file_exists(filepath) and not io.open(filepath, "r"):read(1) == nil then
                local rel_path = filepath:gsub("^" .. WORKSPACE .. "/", "")
                if rel_path:match("db/backups") or rel_path:match("node_modules") then
                    goto continue
                end
                local hash = self:get_file_hash(filepath)
                local stat = io.open(filepath, "r")
                if stat then
                    local mtime = stat:seek("end")
                    stat:close()
                    table.insert(docs, {
                        path = rel_path,
                        hash = hash,
                        mtime = mtime
                    })
                end
                ::continue::
            end
        end
    end
    return docs
end

function DatabaseMaintainer:check_for_changes()
    local state = self:load_state()
    local current_docs = self:scan_documentations()
    local changes = {}
    local current_hashes = {}
    for _, doc in ipairs(current_docs) do
        local path = doc.path
        current_hashes[path] = doc.hash
        if not state.file_hashes[path] then
            table.insert(changes, "NEW: " .. path)
        elseif state.file_hashes[path] ~= doc.hash then
            table.insert(changes, "CHANGED: " .. path)
        end
    end
    for old_path, _ in pairs(state.file_hashes) do
        if not current_hashes[old_path] then
            table.insert(changes, "DELETED: " .. old_path)
        end
    end
    return changes, current_hashes
end

function DatabaseMaintainer:update_databases()
    local scripts = {
        WORKSPACE .. "/scripts/update_docs_db.py",
        WORKSPACE .. "/scripts/tree_indexer_v2.py"
    }
    for _, script in ipairs(scripts) do
        local output, status = run_command("python3 '" .. script .. "'")
        if status == 0 then
            self.logger:info(script .. " succeeded")
        else
            self.logger:error(script .. " failed: " .. (output or ""))
            return false
        end
    end
    return true
end

function DatabaseMaintainer:create_backup()
    local timestamp = os_date("%Y-%m-%d_%H-%M")
    for _, db_name in ipairs({"docs.db", "tree.db"}) do
        local source = DB_DIR .. "/" .. db_name
        if file_exists(source) then
            local backup_name = timestamp .. "_" .. db_name .. ".bak"
            local backup_path = BACKUP_DIR .. "/" .. backup_name
            if copy_file(source, backup_path) then
                self.logger:info("Backup created: " .. backup_name)
            end
        end
    end
    return timestamp
end

function DatabaseMaintainer:cleanup_old_backups()
    local cutoff = os_time() - (self.retention_days * 86400)
    local deleted = 0
    for _, db_name in ipairs({"docs.db", "tree.db"}) do
        local pattern = BACKUP_DIR .. "/*_" .. db_name .. ".bak"
        local cmd = "find '" .. BACKUP_DIR .. "' -name '*_" .. db_name .. ".bak' -type f 2>/dev/null"
        local f = io.popen(cmd)
        if f then
            for line in f:lines() do
                local name = line:match("[^/]+$")
                if name then
                    local date_part, time_part = name:match("^(%d+_%d+)_")
                    if date_part and time_part then
                        local backup_time_str = date_part .. "_" .. time_part
                        local backup_time = os_date("%Y-%m-%d %H:%M", os_time({
                            year = tonumber(backup_time_str:sub(1,4)),
                            month = tonumber(backup_time_str:sub(6,7)),
                            day = tonumber(backup_time_str:sub(9,10)),
                            hour = tonumber(backup_time_str:sub(12,13)),
                            min = tonumber(backup_time_str:sub(15,16)),
                            sec = 0
                        }))
                        if backup_time < cutoff then
                            os.remove(line)
                            deleted = deleted + 1
                            self.logger:info("Deleted old backup: " .. name)
                        end
                    else
                        self.logger:warn("Could not parse backup date: " .. name)
                    end
                end
            end
            f:close()
        end
    end
    if deleted == 0 then
        self.logger:info("No old backups to delete")
    else
        self.logger:info("Deleted " .. deleted .. " old backups (> " .. self.retention_days .. " days)")
    end
end

function DatabaseMaintainer:run_cycle()
    self.logger:info(string.rep("=", 60))
    self.logger:info("DB Maintenance cycle start")
    self.logger:info(string.rep("=", 60))
    local state = self:load_state()

    self.logger:info("Running tree command (depth 6)...")
    local tree_output = self:run_tree_command()
    if tree_output then
        if self:update_tree_file(tree_output) then
            state.last_tree_update = os_date("%Y-%m-%dT%H:%M:%S")
        end
    end

    self.logger:info("Updating docs.db and tree.db...")
    if self:update_databases() then
        self.logger:info("Databases updated")
    end

    local changes, current_hashes = self:check_for_changes()
    if #changes > 0 then
        self.logger:info("Found " .. #changes .. " docs changes")
        for i = 1, math.min(10, #changes) do
            self.logger:info(changes[i])
        end
    end

    state.last_check = os_date("%Y-%m-%dT%H:%M:%S")
    state.file_hashes = current_hashes
    self:save_state(state)
end

-- Main execution
local maintainer = DatabaseMaintainer:new()
maintainer:run_cycle()
