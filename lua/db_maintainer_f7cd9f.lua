#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "38dd3a302d632602c7ffced455afa4e3c79953a4f9ab6c669de851cd2a3275ee", "source_sha256": "f7cd9fc1fe6b9909bb0df672b2313709a085b2793c5d761844bc91cea2053c8c", "target_language": "lua"}
-- db_maintainer.py — portiert nach lua
-- Quelle: python, OpenClaw@gateway2:db_maintainer.py
-- auch in: OpenClaw@gateway2:db_maintainer_custom.py
-- auch in: OpenClaw@gateway2:db-maintainer.py
-- auch in: OpenClaw@gateway2:tmp/db_maintainer.py
-- auch in: 2 weiteren Fundstellen
-- Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

--[[
Database Maintainer Sub-Agent
Automated database maintenance with 30min checks, hourly backups (3 days retention),
band tree command execution for important/openclaw-tree.txt
]]

local sqlite3 = require("lsqlite3")
local posix = require("posix")

-- Hilfsfunktionen für Dateioperationen
local function mkdir_p(path)
    local cmd = string.format('mkdir -p "%s"', path)
    os.execute(cmd)
end

local function file_exists(path)
    local file = io.open(path, "r")
    if file then
        file:close()
        return true
    end
    return false
end

local function copy_file(src, dst)
    local src_file = io.open(src, "rb")
    local dst_file = io.open(dst, "wb")
    if not src_file or not dst_file then
        if src_file then src_file:close() end
        if dst_file then dst_file:close() end
        return false
    end
    local data = src_file:read("*all")
    dst_file:write(data)
    src_file:close()
    dst_file:close()
    return true
end

-- Globale Konfiguration
local WORKSPACE = "/workspace"
local DB_DIR = WORKSPACE .. "/db"
local BACKUP_DIR = DB_DIR .. "/backups"
local LOG_DIR = WORKSPACE .. "/logs/db-maintainer"
local IMPORTANT_DIR = WORKSPACE .. "/important"

-- Verzeichnisse erstellen
mkdir_p(BACKUP_DIR)
mkdir_p(LOG_DIR)

-- Logger Klasse
Logger = {}
Logger.__index = Logger

function Logger:new()
    local obj = {
        log_file = LOG_DIR .. "/" .. os.date("%Y-%m-%d") .. ".log"
    }
    setmetatable(obj, Logger)
    return obj
end

function Logger:log(level, message)
    local timestamp = os.date("%Y-%m-%d %H:%M:%S")
    local line = string.format("[%s] [%s] %s", timestamp, level, message)
    print(line)
    local file = io.open(self.log_file, "a")
    if file then
        file:write(line .. "\n")
        file:close()
    end
end

function Logger:info(msg) self:log("INFO", msg) end
function Logger:warn(msg) self:log("WARN", msg) end
function Logger:error(msg) self:log("ERROR", msg) end

-- DatabaseMaintainer Klasse
DatabaseMaintainer = {}
DatabaseMaintainer.__index = DatabaseMaintainer

function DatabaseMaintainer:new()
    local obj = {
        logger = Logger:new(),
        state_file = DB_DIR .. "/maintainer_state.json",
        retention_days = 3
    }
    setmetatable(obj, DatabaseMaintainer)
    return obj
end

function DatabaseMaintainer:load_state()
    if file_exists(self.state_file) then
        local file = io.open(self.state_file, "r")
        if file then
            local content = file:read("*all")
            file:close()
            local state = {}
            -- Einfacher JSON Parser für dieses spezielle Format
            local success, result = pcall(function()
                return loadstring("return " .. content)()
            end)
            if success then
                return result or {}
            end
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
    local file = io.open(self.state_file, "w")
    if file then
        -- Einfaches JSON serialisieren
        local function serialize_table(t, indent)
            indent = indent or ""
            local result = "{\n"
            for k, v in pairs(t) do
                local key = type(k) == "string" and '"' .. k .. '"' or tostring(k)
                if type(v) == "table" then
                    result = result .. indent .. "  " .. key .. " = " .. serialize_table(v, indent .. "  ") .. ",\n"
                elseif type(v) == "string" then
                    result = result .. indent .. "  " .. key .. ' = "' .. v .. '",\n'
                else
                    result = result .. indent .. "  " .. key .. " = " .. tostring(v) .. ",\n"
                end
            end
            return result .. indent .. "}"
        end
        file:write(serialize_table(state))
        file:close()
    end
end

function DatabaseMaintainer:get_file_hash(filepath)
    local handle = io.popen('md5sum "' .. filepath .. '" 2>/dev/null')
    if handle then
        local result = handle:read("*line")
        handle:close()
        if result then
            return string.match(result, "^([a-fA-F0-9]+)")
        end
    end
    return nil
end

function DatabaseMaintainer:run_tree_command()
    local handle = io.popen('timeout 60 tree -a -L 6 "' .. WORKSPACE .. '" 2>&1')
    if handle then
        local output = handle:read("*all")
        local success = handle:close()
        if success then
            self.logger:info("tree -a -L 6 erfolgreich ausgeführt")
            return output
        else
            self.logger:error("tree command fehlgeschlagen")
            return nil
        end
    end
    self.logger:error("tree command Exception")
    return nil
end

function DatabaseMaintainer:update_tree_file(tree_output)
    if not tree_output then
        return false
    end
    
    local tree_file = IMPORTANT_DIR .. "/openclaw-tree.txt"
    local header = "# OpenClaw Workspace Tree\n"
    header = header .. "# Generiert: " .. os.date("!%Y-%m-%dT%H:%M:%SZ") .. "\n"
    header = header .. "# Befehl: tree -a -L 6 " .. WORKSPACE .. "\n"
    header = header .. "# Diese Datei wird automatisch von db-maintainer aktualisiert\n\n"
    
    local file = io.open(tree_file, "w")
    if file then
        file:write(header)
        file:write(tree_output)
        file:close()
        self.logger:info("openclaw-tree.txt aktualisiert: " .. tree_file)
        return true
    else
        self.logger:error("Fehler beim Schreiben von openclaw-tree.txt")
        return false
    end
end

function DatabaseMaintainer:scan_documentations()
    local docs = {}
    local function scan_directory(dir)
        local handle = io.popen('find "' .. dir .. '" -type f -name "*.md" ! -path "*/db/backups/*" ! -path "*/node_modules/*"')
        if handle then
            for file in handle:lines() do
                local stat = posix.stat(file)
                if stat and stat.type == "regular" then
                    local rel_path = string.gsub(file, "^" .. WORKSPACE .. "/", "")
                    table.insert(docs, {
                        path = rel_path,
                        hash = self:get_file_hash(file),
                        mtime = stat.mtime
                    })
                end
            end
            handle:close()
        end
    end
    
    scan_directory(WORKSPACE)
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
    
    -- Prüfe auf gelöschte Dateien
    for old_path, _ in pairs(state.file_hashes) do
        if not current_hashes[old_path] then
            table.insert(changes, "DELETED: " .. old_path)
        end
    end
    
    return changes, current_hashes
end

function DatabaseMaintainer:update_databases()
    local handle = io.popen('timeout 60 python3 "' .. WORKSPACE .. '/scripts/update_docs_db.py" 2>&1')
    if handle then
        local output = handle:read("*all")
        local success = handle:close()
        if success then
            self.logger:info("docs.db aktualisiert")
            return true
        else
            self.logger:error("DB-Update fehlgeschlagen: " .. output)
            return false
        end
    end
    self.logger:error("DB-Update Exception")
    return false
end

function DatabaseMaintainer:update_tree_db_v2()
    local handle = io.popen('timeout 120 python3 "' .. WORKSPACE .. '/scripts/tree_indexer_v2.py" 2>&1')
    if handle then
        local output = handle:read("*all")
        local success = handle:close()
        if success then
            self.logger:info("tree.db v2 aktualisiert")
            return true
        else
            self.logger:error("Tree-DB v2 fehlgeschlagen: " .. output)
            return false
        end
    end
    self.logger:error("Tree-DB v2 Exception")
    return false
end

function DatabaseMaintainer:create_backup()
    local timestamp = os.date("%Y-%m-%d_%H-%M")
    
    for _, db_name in ipairs({"docs.db", "tree.db"}) do
        local source = DB_DIR .. "/" .. db_name
        if file_exists(source) then
            local backup_name = timestamp .. "_" .. db_name .. ".bak"
            local backup_path = BACKUP_DIR .. "/" .. backup_name
            if copy_file(source, backup_path) then
                self.logger:info("Backup erstellt: " .. backup_name)
            end
        end
    end
    
    return timestamp
end

function DatabaseMaintainer:cleanup_old_backups()
    local cutoff = os.time() - (self.retention_days * 24 * 60 * 60)
    local deleted = 0
    
    for _, db_name in ipairs({"docs.db", "tree.db"}) do
        local handle = io.popen('ls "' .. BACKUP_DIR .. '"/*_' .. db_name .. '.bak 2>/dev/null')
        if handle then
            for backup in handle:lines() do
                -- Extrahiere Datum aus Filename (Format: YYYY-MM-DD_HH-MM)
                local date_part, time_part = string.match(backup, "([^_]+)_([^_]+)_" .. db_name)
                if date_part and time_part then
                    local year, month, day = string.match(date_part, "(%d+)%-(%d+)%-(%d+)")
                    local hour, minute = string.match(time_part, "(%d+)%-(%d+)")
                    if year and month and day and hour and minute then
                        local backup_time = os.time({year=tonumber(year), month=tonumber(month), day=tonumber(day), 
                                                    hour=tonumber(hour), min=tonumber(minute), sec=0})
                        if backup_time < cutoff then
                            os.remove(backup)
                            deleted = deleted + 1
                            self.logger:info("Altes Backup gelöscht: " .. string.match(backup, "([^/]+)$"))
                        end
                    else
                        self.logger:warn("Konnte Backup-Datum nicht parsen: " .. backup)
                    end
                end
            end
            handle:close()
        end
    end
    
    if deleted == 0 then
        self.logger:info("Keine alten Backups zum Löschen")
    else
        self.logger:info(deleted .. " alte Backups gelöscht (< 3 Tage)")
    end
end

function DatabaseMaintainer:run_cycle()
    self.logger:info(string.rep("=", 60))
    self.logger:info("DB MAINTAINER CYCLE START")
    self.logger:info(string.rep("=", 60))
    
    local state = self:load_state()
    
    -- 1. Tree-Befehl ausführen und in openclaw-tree.txt schreiben
    self.logger:info("Führe tree -a -L 8 aus...")
    local tree_output = self:run_tree_command()
    if tree_output then
        self:update_tree_file(tree_output)
        state.last_tree_update = os.date("!%Y-%m-%dT%H:%M:%SZ")
    end
    
    -- 2. tree.db aktualisieren (intern v2)
    self.logger:info("Aktualisiere tree.db v2...")
    self:update_tree_db_v2()
    
    -- 3. Änderungen prüfen
    self.logger:info("Prüfe auf Dokumentations-Änderungen...")
    local changes, current_hashes = self:check_for_changes()
    
    if #changes > 0 then
        self.logger:info(#changes .. " Änderungen gefunden:")
        for i = 1, math.min(10, #changes) do
            self.logger:info("  - " .. changes[i])
        end
        if #changes > 10 then
            self.logger:info("  ... und " .. (#changes-10) .. " weitere")
        end
        
        -- 4. docs.db aktualisieren
        self.logger:info("Aktualisiere docs.db...")
        if self:update_databases() then
            state.last_check = os.date("!%Y-%m-%dT%H:%M:%SZ")
            state.file_hashes = current_hashes
        end
    else
        self.logger:info("Keine Dokumentations-Änderungen gefunden")
    end
    
    -- 5. Prüfe ob Backup fällig (stündlich)
    local last_backup = state.last_backup
    local do_backup = false
    
    if last_backup then
        local year, month, day, hour, min, sec = string.match(last_backup, "(%d+)%-(%d+)%-(%d+)T(%d+):(%d+):(%d+)Z")
        if year then
            local last_backup_time = os.time({year=tonumber(year), month=tonumber(month), day=tonumber(day), 
                                              hour=tonumber(hour), min=tonumber(min), sec=tonumber(sec)})
            do_backup = (os.time() - last_backup_time) >= (60 * 60)  -- 1 Stunde
        end
    else
        do_backup = true
    end
    
    if do_backup then
        self.logger:info("Erstelle stündliches Backup...")
        local timestamp = self:create_backup()
        state.last_backup = os.date("!%Y-%m-%dT%H:%M:%SZ")
        
        -- 6. Alte Backups aufräumen (3 Tage Retention)
        self.logger:info("Räume alte Backups auf (3 Tage Retention)...")
        self:cleanup_old_backups()
    else
        self.logger:info("Backup nicht nötig (letztes < 1h)")
    end
    
    self:save_state(state)
    
    self.logger:info(string.rep("=", 60))
    self.logger:info("DB MAINTAINER CYCLE END")
    self.logger:info(string.rep("=", 60))
end

function main()
    local maintainer = DatabaseMaintainer:new()
    
    local success, err = pcall(function()
        maintainer:run_cycle()
    end)
    
    if not success then
        maintainer.logger:error("CRITICAL ERROR: " .. tostring(err))
        os.exit(1)
    end
end

main()
