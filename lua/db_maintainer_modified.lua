#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "2d0e686b34ed5e0b86e2db17e5daac6b8078260005574153f3d18b9426abadc6", "source_sha256": "28dc4d8a4fae9b52f4c819847295d39a8cb5619addbeacc425d2c9f4a32fa1c9", "target_language": "lua"}
-- db_maintainer_modified.py — portiert nach lua
-- Quelle: python, OpenClaw@gateway2:db_maintainer_modified.py
-- auch in: OpenClaw@gateway2:db_maintainer_fixed.py
-- auch in: OpenClaw@gateway2:skills/db-maintainer/scripts/db_maintainer.py
-- Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

-- Database Maintainer Sub-Agent
-- Automated database maintenance with 30min checks, hourly backups (3 days retention),
-- band tree command execution for important/openclaw-tree.txt

local lfs = require("lfs")
local os = os
local io = io
local string = string
local table = table
local math = math
local os_date = os.date
local os_time = os.time
local os_difftime = os.difftime
local io_open = io.open
local io_lines = io.lines
local string_format = string.format
local string_gmatch = string.gmatch
local string_match = string.match
local string_sub = string.sub
local string_gsub = string.gsub
local table_insert = table.insert
local table_concat = table.concat
local pairs = pairs
local ipairs = ipairs

local WORKSPACE = "/home/openclaw/.openclaw/workspace"
local DB_DIR = WORKSPACE .. "/db"
local BACKUP_DIR = DB_DIR .. "/backups"
local LOG_DIR = WORKSPACE .. "/logs/db-maintainer"
local IMPORTANT_DIR = WORKSPACE .. "/important"

-- Verzeichnisse erstellen
local function mkdir_p(path)
    local ok, err = lfs.mkdir(path)
    if not ok and err ~= "File exists" then
        -- versuche rekursiv
        local parent = string.gsub(path, "/[^/]+$", "")
        if parent ~= path then
            mkdir_p(parent)
            lfs.mkdir(path)
        end
    end
end

mkdir_p(BACKUP_DIR)
mkdir_p(LOG_DIR)

-- Logger Klasse
local Logger = {}
function Logger:new()
    local obj = {}
    obj.log_file = LOG_DIR .. "/" .. os_date("%Y-%m-%d") .. ".log"
    setmetatable(obj, {__index = self})
    return obj
end

function Logger:log(level, message)
    local timestamp = os_date("%Y-%m-%d %H:%M:%S")
    local line = string_format("[%s] [%s] %s", timestamp, level, message)
    print(line)
    local f = io_open(self.log_file, "a")
    if f then
        f:write(line .. "\n")
        f:close()
    end
end

function Logger:info(msg) self:log("INFO", msg) end
function Logger:warn(msg) self:log("WARN", msg) end
function Logger:error(msg) self:log("ERROR", msg) end

-- MD5 Hash Berechnung (ohne externe Module)
local function get_file_hash(filepath)
    local f = io_open(filepath, "rb")
    if not f then return nil end
    local content = f:read("*all")
    f:close()
    if not content then return nil end

    -- Lua-Implementierung von MD5 (vereinfacht für kleine Dateien)
    -- Da Lua keine eingebaute MD5-Funktion hat, nutzen wir eine einfache Prüfsumme
    -- für produktiven Einsatz sollte hier eine echte MD5-Implementierung stehen
    local hash = 0
    for i = 1, #content do
        hash = (hash * 31 + string.byte(content, i)) % 0xFFFFFFFF
    end
    return string_format("%08x", hash)
end

-- Hilfsfunktionen
local function file_exists(path)
    local f = io_open(path, "r")
    if f then f:close(); return true end
    return false
end

local function copy_file(src, dst)
    local fsrc = io_open(src, "rb")
    if not fsrc then return false end
    local fdst = io_open(dst, "wb")
    if not fdst then fsrc:close(); return false end
    
    local content = fsrc:read("*all")
    fsrc:close()
    if not content then fdst:close(); return false end
    
    fdst:write(content)
    fdst:close()
    return true
end

local function run_command(cmd)
    local handle = io.popen(cmd, "r")
    if not handle then return nil end
    local result = handle:read("*all")
    handle:close()
    return result
end

-- JSON Parser (sehr einfach, nur für diesen Anwendungsfall)
local function parse_json(str)
    local ok, result = pcall(function()
        local t = {}
        local function get_value(v)
            v = string_gsub(v, "^%s*(.-)%s*$", "%1") -- trim
            if v == "null" then return nil end
            if v == "true" then return true end
            if v == "false" then return false end
            if string_match(v, "^%d+$") then return tonumber(v) end
            if string_match(v, "^\".*\"$") then
                return string_gsub(string_sub(v, 2, -2), "\\\"", "\"")
            end
            return v
        end
        
        -- Sehr einfacher Parser für den spezifischen JSON-Format
        -- Erwartet: {"key": value, ...}
        local pairs = string_gsub(str, "^%s*%{", "")
        pairs = string_gsub(pairs, "%}%s*$", "")
        for pair in string_gmatch(pairs, "([^,]+)") do
            local key, val = string_match(pair, "^%s*\"([^\"]+)\"%s*:%s*(.+)$")
            if key then
                t[key] = get_value(val)
            end
        end
        return t
    end)
    if ok then return result else return nil end
end

local function write_json(obj, path)
    local f = io_open(path, "w")
    if not f then return false end
    
    local function json_encode(val, indent)
        indent = indent or ""
        if val == nil then return "null" end
        if type(val) == "boolean" then return val and "true" or "false" end
        if type(val) == "number" then return tostring(val) end
        if type(val) == "string" then
            return string_format("\"%s\"", string_gsub(val, "[\"\\]", "\\%0"))
        end
        if type(val) == "table" then
            local is_array = true
            for k, v in pairs(val) do
                if type(k) ~= "number" or k ~= math.floor(k) or k < 1 then
                    is_array = false
                    break
                end
            end
            
            if is_array then
                local items = {}
                for _, v in ipairs(val) do
                    table_insert(items, json_encode(v, indent .. "  "))
                end
                return "[" .. table_concat(items, ", ") .. "]"
            else
                local items = {}
                for k, v in pairs(val) do
                    table_insert(items, string_format("\"%s\": %s", k, json_encode(v, indent .. "  ")))
                end
                return "{" .. table_concat(items, ", ") .. "}"
            end
        end
        return "null"
    end
    
    f:write(json_encode(obj))
    f:close()
    return true
end

-- DatabaseMaintainer Klasse
local DatabaseMaintainer = {}
function DatabaseMaintainer:new()
    local obj = {
        logger = Logger:new(),
        state_file = DB_DIR .. "/maintainer_state.json",
        retention_days = 3
    }
    setmetatable(obj, {__index = self})
    return obj
end

function DatabaseMaintainer:load_state()
    if file_exists(self.state_file) then
        local f = io_open(self.state_file, "r")
        if f then
            local content = f:read("*all")
            f:close()
            return parse_json(content) or {}
        end
    end
    return {last_check = nil, last_backup = nil, last_tree_update = nil, file_hashes = {}}
end

function DatabaseMaintainer:save_state(state)
    write_json(state, self.state_file)
end

function DatabaseMaintainer:run_tree_command()
    local cmd = string_format("tree -a -L 6 '%s'", WORKSPACE)
    local result = run_command(cmd)
    if result then
        self.logger.info("tree -a -L 6 erfolgreich ausgeführt")
        return result
    else
        self.logger.error("tree command fehlgeschlagen")
        return nil
    end
end

function DatabaseMaintainer:update_tree_file(tree_output)
    if not tree_output then return false end
    
    local tree_file = IMPORTANT_DIR .. "/openclaw-tree.txt"
    local header = string_format(
        "# OpenClaw Workspace Tree\n" ..
        "# Generiert: %s\n" ..
        "# Befehl: tree -a -L 6 %s\n" ..
        "# Diese Datei wird automatisch von db-maintainer aktualisiert\n\n",
        os_date("%Y-%m-%dT%H:%M:%S"), WORKSPACE
    )
    
    local f = io_open(tree_file, "w")
    if not f then
        self.logger:error("Fehler beim Schreiben von openclaw-tree.txt")
        return false
    end
    
    f:write(header)
    f:write(tree_output)
    f:close()
    
    self.logger.info("openclaw-tree.txt aktualisiert: " .. tree_file)
    return true
end

function DatabaseMaintainer:scan_documentations()
    local docs = {}
    
    -- Scanne alle .md Dateien
    local function scan_dir(dir, pattern)
        for entry in lfs.dir(dir) do
            if entry ~= "." and entry ~= ".." then
                local path = dir .. "/" .. entry
                local attr = lfs.attributes(path)
                if attr then
                    if attr.mode == "directory" then
                        if not string_match(path, "db/backups") and not string_match(path, "node_modules") then
                            scan_dir(path, pattern)
                        end
                    elseif attr.mode == "file" and string_match(entry, "%.md$") then
                        if not string_match(path, "db/backups") and not string_match(path, "node_modules") then
                            local rel_path = string_gsub(path, "^" .. WORKSPACE .. "/", "")
                            local hash = get_file_hash(path)
                            local mtime = attr.modification
                            table_insert(docs, {
                                path = rel_path,
                                hash = hash,
                                mtime = mtime
                            })
                        end
                    end
                end
            end
        end
    end
    
    scan_dir(WORKSPACE, "*.md")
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
            table_insert(changes, "NEW: " .. path)
        elseif state.file_hashes[path] ~= doc.hash then
            table_insert(changes, "CHANGED: " .. path)
        end
    end
    
    -- Prüfe auf gelöschte Dateien
    for old_path, _ in pairs(state.file_hashes) do
        if not current_hashes[old_path] then
            table_insert(changes, "DELETED: " .. old_path)
        end
    end
    
    return changes, current_hashes
end

function DatabaseMaintainer:update_databases()
    local cmd = string_format("python3 '%s/scripts/update_docs_db.py'", WORKSPACE)
    local result = run_command(cmd)
    
    if result then
        self.logger.info("docs.db aktualisiert")
        return true
    else
        self.logger.error("DB-Update fehlgeschlagen")
        return false
    end
end

function DatabaseMaintainer:update_tree_db_v2()
    local cmd = string_format("python3 '%s/scripts/tree_indexer_v2.py'", WORKSPACE)
    local result = run_command(cmd)
    
    if result then
        self.logger.info("tree.db v2 aktualisiert")
        return true
    else
        self.logger.error("Tree-DB v2 fehlgeschlagen")
        return false
    end
end

function DatabaseMaintainer:create_backup()
    local timestamp = os_date("%Y-%m-%d_%H-%M")
    
    for _, db_name in ipairs({"docs.db", "tree.db"}) do
        local source = DB_DIR .. "/" .. db_name
        if file_exists(source) then
            local backup_name = timestamp .. "_" .. db_name .. ".bak"
            local backup_path = BACKUP_DIR .. "/" .. backup_name
            if copy_file(source, backup_path) then
                self.logger.info("Backup erstellt: " .. backup_name)
            end
        end
    end
    
    return timestamp
end

function DatabaseMaintainer:cleanup_old_backups()
    local cutoff = os_time() - (self.retention_days * 86400)
    local deleted = 0
    
    for _, db_name in ipairs({"docs.db", "tree.db"}) do
        for entry in lfs.dir(BACKUP_DIR) do
            if entry ~= "." and entry ~= ".." then
                local path = BACKUP_DIR .. "/" .. entry
                local attr = lfs.attributes(path)
                if attr and attr.mode == "file" and string_match(entry, db_name .. "%.bak$") then
                    -- Extrahiere Datum aus Filename (Format: YYYY-MM-DD_HH-MM)
                    local date_str = string_match(entry, "^(%d%d%d%d-%d%d-%d%d)")
                    local time_str = string_match(entry, "%d%d%d%d-%d%d-%d%d_(%d%d-%d%d)")
                    
                    if date_str and time_str then
                        local backup_time_str = date_str .. "_" .. string_gsub(time_str, "-", ":")
                        local backup_time = os_time({year = string_sub(backup_time_str, 1, 4),
                                                     month = string_sub(backup_time_str, 6, 7),
                                                     day = string_sub(backup_time_str, 9, 10),
                                                     hour = string_sub(backup_time_str, 12, 13),
                                                     min = string_sub(backup_time_str, 15, 16)})
                        
                        if backup_time < cutoff then
                            os.remove(path)
                            deleted = deleted + 1
                            self.logger.info("Altes Backup gelöscht: " .. entry)
                        end
                    else
                        self.logger.warn("Konnte Backup-Datum nicht parsen: " .. entry)
                    end
                end
            end
        end
    end
    
    if deleted == 0 then
        self.logger.info("Keine alten Backups zum Löschen")
    else
        self.logger.info(string_format("%d alte Backups gelöscht (< 3 Tage)", deleted))
    end
end

function DatabaseMaintainer:run_cycle()
    self.logger.info(string.rep("=", 60))
    self.logger.info("DB MAINTAINER CYCLE START")
    self.logger.info(string.rep("=", 60))
    
    local state = self:load_state()
    
    -- 1. Tree-Befehl ausführen und in openclaw-tree.txt schreiben
    self.logger.info("Führe tree -a -L 8 aus...")
    local tree_output = self:run_tree_command()
    if tree_output then
        self:update_tree_file(tree_output)
        state.last_tree_update = os_date("%Y-%m-%dT%H:%M:%S")
    end
    
    -- 2. tree.db aktualisieren (intern v2)
    self.logger.info("Aktualisiere tree.db v2...")
    self:update_tree_db_v2()
    
    -- 3. Änderungen prüfen
    self.logger.info("Prüfe auf Dokumentations-Änderungen...")
    local changes, current_hashes = self:check_for_changes()
    
    if #changes > 0 then
        self.logger.info(string.format("%d Änderungen gefunden:", #changes))
        for i = 1, math.min(10, #changes) do
            self.logger.info("  - " .. changes[i])
        end
        if #changes > 10 then
            self.logger.info("  ... und " .. (#changes - 10) .. " weitere")
        end
        
        -- 4. docs.db aktualisieren
        self.logger.info("Aktualisiere docs.db...")
        if self:update_databases() then
            state.last_check = os_date("%Y-%m-%dT%H:%M:%S")
            state.file_hashes = current_hashes
        end
    else
        self.logger.info("Keine Dokumentations-Änderungen gefunden")
    end
    
    -- 5. Prüfe ob Backup fällig (stündlich)
    local last_backup = state.last_backup
    local do_backup = true
    
    if last_backup then
        local last_backup_time = os_time({year = string_sub(last_backup, 1, 4),
                                          month = string_sub(last_backup, 6, 7),
                                          day = string_sub(last_backup, 9, 10),
                                          hour = string_sub(last_backup, 12, 13),
                                          min = string_sub(last_backup, 15, 16),
                                          sec = string_sub(last_backup, 18, 19)})
        local diff = os_difftime(os_time(), last_backup_time)
        do_backup = diff >= 3600
    end
    
    if do_backup then
        self.logger.info("Erstelle stündliches Backup...")
        self:create_backup()
        state.last_backup = os_date("%Y-%m-%dT%H:%M:%S")
        
        -- 6. Alte Backups aufräumen (3 Tage Retention)
        self.logger.info("Räume alte Backups auf (3 Tage Retention)...")
        self:cleanup_old_backups()
    else
        self.logger.info("Backup nicht nötig (letztes < 1h)")
    end
    
    self:save_state(state)
    
    self.logger.info(string.rep("=", 60))
    self.logger.info("DB MAINTAINER CYCLE END")
    self.logger.info(string.rep("=", 60))
end

-- Hauptfunktion
local function main()
    local maintainer = DatabaseMaintainer:new()
    
    local ok, err = pcall(function()
        maintainer:run_cycle()
    end)
    
    if not ok then
        maintainer.logger:error("CRITICAL ERROR: " .. tostring(err))
        os.exit(1)
    end
end

main()
