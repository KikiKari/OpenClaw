#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "f71ace242530e7b46e2d465d066e5f47fad86de7e2c64f1e6f461d4116f5a3f4", "source_sha256": "099880ca3659e8eed309414d8fe92794760659c816c830a403caac4d126b7766", "target_language": "lua"}
-- db_maintainer_fixed.py — portiert nach lua
-- Quelle: python, OpenClaw@gateway2:tmp/db_maintainer_fixed.py
-- Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

--[[
Database Maintainer Sub-Agent
Automated database maintenance with 30min checks, hourly backups (3 days retention),
band tree command execution for important/openclaw-tree.txt
]]

local lfs = require("lfs")
local os = os
local io = io
local string = string
local table = table
local math = math
local os_time = os.time
local os_date = os.date
local os_difftime = os.difftime
local io_open = io.open
local io_lines = io.lines
local string_format = string.format
local string_gsub = string.gsub
local string_match = string.match
local string_sub = string.sub
local table_insert = table.insert
local table_concat = table.concat
local pcall = pcall
local tonumber = tonumber
local tostring = tostring

-- Konstanten
local WORKSPACE = "/workspace"
local DB_DIR = WORKSPACE .. "/db"
local BACKUP_DIR = DB_DIR .. "/backups"
local LOG_DIR = WORKSPACE .. "/logs/db-maintainer"
local IMPORTANT_DIR = WORKSPACE .. "/important"

-- Verzeichnisse erstellen
local function mkdir_p(path)
    local ok, err = lfs.mkdir(path)
    if not ok and err ~= "File exists" then
        -- Versuche übergeordnete Verzeichnisse zu erstellen
        local parent = string_gsub(path, "/[^/]+$", "")
        if parent ~= path then
            mkdir_p(parent)
            lfs.mkdir(path)
        end
    end
end

mkdir_p(BACKUP_DIR)
mkdir_p(LOG_DIR)

-- Logger-Klasse
local Logger = {}
function Logger:new()
    local obj = {}
    setmetatable(obj, self)
    self.__index = self
    local today = os_date("%Y-%m-%d")
    obj.log_file = LOG_DIR .. "/" .. today .. ".log"
    return obj
end

function Logger:log(level, message)
    local timestamp = os_date("%Y-%m-%d %H:%M:%S")
    local line = string_format("[%s] [%s] %s", timestamp, level, message)
    print(line)
    local f, err = io_open(self.log_file, "a")
    if f then
        f:write(line .. "\n")
        f:close()
    end
end

function Logger:info(msg) self:log("INFO", msg) end
function Logger:warn(msg) self:log("WARN", msg) end
function Logger:error(msg) self:log("ERROR", msg) end

-- MD5-Hash-Funktion (ohne externe Bibliothek)
local function md5(s)
    -- Lua 5.2+ hat string.dump, aber kein MD5. Wir simulieren es mit einer einfachen Hash-Funktion.
    -- Für echte MD5-Hashes bräuchte man eine externe Bibliothek wie luasocket oder openssl.
    -- Hier verwenden wir eine einfache, aber nicht kryptographisch sichere Hash-Funktion.
    local hash = 0
    for i = 1, #s do
        hash = (hash * 31 + string.byte(s, i)) % 2^32
    end
    return string_format("%08x", hash)
end

local function get_file_hash(filepath)
    local f, err = io_open(filepath, "rb")
    if not f then return nil end
    local content = f:read("*a")
    f:close()
    if not content then return nil end
    return md5(content)
end

-- DatabaseMaintainer-Klasse
local DatabaseMaintainer = {}
function DatabaseMaintainer:new()
    local obj = {}
    setmetatable(obj, self)
    self.__index = self
    obj.logger = Logger:new()
    obj.state_file = DB_DIR .. "/maintainer_state.json"
    obj.retention_days = 3
    return obj
end

function DatabaseMaintainer:load_state()
    local f, err = io_open(self.state_file, "r")
    if f then
        local content = f:read("*a")
        f:close()
        -- Einfache JSON-Parsing-Funktion
        local state = {}
        local ok, parsed = pcall(function()
            -- Sehr einfacher JSON-Parser für unsere spezifischen Daten
            local json_str = string_gsub(content, "\n", "")
            -- Ersetze einfache Anführungszeichen durch doppelte
            json_str = string_gsub(json_str, "'", '"')
            -- Entferne Kommentare
            json_str = string_gsub(json_str, "#.-\n", "")
            -- Parse einfache Struktur
            local file_hashes = {}
            local last_check, last_backup, last_tree_update
            for k, v in string_gsub(json_str, '"(%w+)":%s*"([^"]+)"', function(key, val)
                if key == "last_check" then last_check = val
                elseif key == "last_backup" then last_backup = val
                elseif key == "last_tree_update" then last_tree_update = val
                end
            end) do
                -- Keine Aktion nötig, nur zum Parsen
            end
            -- file_hashes parsen (sehr einfach)
            local file_hashes_str = string_match(json_str, '"file_hashes"%s*:%s*{([^}]+)}')
            if file_hashes_str then
                for k, v in string_gsub(file_hashes_str, '"([^"]+)"%s*:%s*"([^"]+)"', function(key, val)
                    file_hashes[key] = val
                end) do
                    -- Keine Aktion nötig
                end
            end
            state = {
                last_check = last_check,
                last_backup = last_backup,
                last_tree_update = last_tree_update,
                file_hashes = file_hashes
            }
        end)
        if ok then return state end
    end
    return { last_check = nil, last_backup = nil, last_tree_update = nil, file_hashes = {} }
end

function DatabaseMaintainer:save_state(state)
    local f, err = io_open(self.state_file, "w")
    if not f then
        self.logger:error("Konnte State-Datei nicht schreiben: " .. (err or "unbekannter Fehler"))
        return
    end
    -- Einfaches JSON-Format erzeugen
    local lines = {}
    lines[#lines+1] = "{"
    if state.last_check then
        lines[#lines+1] = string_format('  "last_check": "%s",', state.last_check)
    end
    if state.last_backup then
        lines[#lines+1] = string_format('  "last_backup": "%s",', state.last_backup)
    end
    if state.last_tree_update then
        lines[#lines+1] = string_format('  "last_tree_update": "%s",', state.last_tree_update)
    end
    lines[#lines+1] = '  "file_hashes": {'
    local first = true
    for k, v in pairs(state.file_hashes) do
        if not first then lines[#lines+1] = "," end
        lines[#lines+1] = string_format('    "%s": "%s"', k, v)
        first = false
    end
    lines[#lines+1] = "  }"
    lines[#lines+1] = "}"
    f:write(table_concat(lines, "\n"))
    f:close()
end

function DatabaseMaintainer:run_tree_command()
    -- Führt tree -a -L 6 auf workspace aus
    -- Da Lua keine subprocess-Funktion hat, nutzen wir io.popen
    local cmd = string_format("tree -a -L 6 %s", WORKSPACE)
    local f, err = io.popen(cmd)
    if not f then
        self.logger:error("Konnte tree-Befehl nicht ausführen: " .. (err or "unbekannter Fehler"))
        return nil
    end
    local output = f:read("*a")
    local status = f:close()
    if status == 0 then
        self.logger:info("tree -a -L 6 erfolgreich ausgeführt")
        return output
    else
        self.logger:error("tree command fehlgeschlagen")
        return nil
    end
end

function DatabaseMaintainer:update_tree_file(tree_output)
    if not tree_output then return false end
    local tree_file = IMPORTANT_DIR .. "/openclaw-tree.txt"
    local header = string_format([[
# OpenClaw Workspace Tree
# Generiert: %s
# Befehl: tree -a -L 6 %s
# Diese Datei wird automatisch von db-maintainer aktualisiert

]], os_date("%Y-%m-%dT%H:%M:%S"), WORKSPACE)
    local f, err = io_open(tree_file, "w")
    if not f then
        self.logger:error("Fehler beim Schreiben von openclaw-tree.txt: " .. (err or "unbekannter Fehler"))
        return false
    end
    f:write(header)
    f:write(tree_output)
    f:close()
    self.logger:info("openclaw-tree.txt aktualisiert: " .. tree_file)
    return true
end

function DatabaseMaintainer:scan_documentations()
    local docs = {}
    local function scan_dir(dir, pattern)
        for entry in lfs.dir(dir) do
            if entry ~= "." and entry ~= ".." then
                local path = dir .. "/" .. entry
                local attr = lfs.attributes(path)
                if attr.mode == "file" then
                    if string_match(path, "%.md$") and
                       not string_match(path, "db/backups") and
                       not string_match(path, "node_modules") then
                        local relative_path = string_gsub(path, "^" .. WORKSPACE .. "/", "")
                        local hash = get_file_hash(path)
                        local mtime = attr.modification or attr.change
                        table_insert(docs, {
                            path = relative_path,
                            hash = hash,
                            mtime = mtime
                        })
                    end
                elseif attr.mode == "directory" then
                    scan_dir(path, pattern)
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
        
        if state.file_hashes[path] == nil then
            table_insert(changes, "NEW: " .. path)
        elseif state.file_hashes[path] ~= doc.hash then
            table_insert(changes, "CHANGED: " .. path)
        end
    end
    
    -- Prüfe auf gelöschte Dateien
    for old_path, _ in pairs(state.file_hashes) do
        if current_hashes[old_path] == nil then
            table_insert(changes, "DELETED: " .. old_path)
        end
    end
    
    return changes, current_hashes
end

function DatabaseMaintainer:update_databases()
    -- Führt update_docs_db.py aus
    local cmd = "python3 " .. WORKSPACE .. "/scripts/update_docs_db.py"
    local f, err = io.popen(cmd)
    if not f then
        self.logger:error("Konnte update_docs_db.py nicht ausführen: " .. (err or "unbekannter Fehler"))
        return false
    end
    local output = f:read("*a")
    local status = f:close()
    if status == 0 then
        self.logger:info("docs.db aktualisiert")
        return true
    else
        self.logger:error("DB-Update fehlgeschlagen")
        return false
    end
end

function DatabaseMaintainer:update_tree_db_v2()
    -- Führt tree_indexer_v2.py aus
    local cmd = "python3 " .. WORKSPACE .. "/scripts/tree_indexer_v2.py"
    local f, err = io.popen(cmd)
    if not f then
        self.logger:error("Konnte tree_indexer_v2.py nicht ausführen: " .. (err or "unbekannter Fehler"))
        return false
    end
    local output = f:read("*a")
    local status = f:close()
    if status == 0 then
        self.logger:info("tree.db v2 aktualisiert")
        return true
    else
        self.logger:error("Tree-DB v2 fehlgeschlagen")
        return false
    end
end

function DatabaseMaintainer:create_backup()
    local timestamp = os_date("%Y-%m-%d_%H-%M")
    for _, db_name in ipairs({"docs.db", "tree.db"}) do
        local source = DB_DIR .. "/" .. db_name
        local attr = lfs.attributes(source)
        if attr and attr.mode == "file" then
            local backup_name = timestamp .. "_" .. db_name .. ".bak"
            local backup_path = BACKUP_DIR .. "/" .. backup_name
            -- Kopieren mit io.popen und cp
            local cmd = string_format("cp %s %s", source, backup_path)
            local f, err = io.popen(cmd)
            if f then f:close() end
            self.logger:info("Backup erstellt: " .. backup_name)
        end
    end
    return timestamp
end

function DatabaseMaintainer:cleanup_old_backups()
    local cutoff = os_time() - (self.retention_days * 24 * 60 * 60)
    local deleted = 0
    
    for _, db_name in ipairs({"docs.db", "tree.db"}) do
        for entry in lfs.dir(BACKUP_DIR) do
            if entry ~= "." and entry ~= ".." then
                local full_path = BACKUP_DIR .. "/" .. entry
                local attr = lfs.attributes(full_path)
                if attr and attr.mode == "file" and string_match(entry, db_name .. "%.bak$") then
                    -- Extrahiere Datum aus Filename (Format: YYYY-MM-DD_HH-MM)
                    local date_str = string_match(entry, "^(%d%d%d%d-%d%d-%d%d)")
                    local time_str = string_match(entry, "%d%d%d%d-%d%d-%d%d_(%d%d-%d%d)")
                    if date_str and time_str then
                        local backup_time_str = date_str .. "_" .. string_gsub(time_str, "-", ":")
                        local backup_time = os_time({year=string_sub(backup_time_str, 1, 4),
                                                     month=string_sub(backup_time_str, 6, 7),
                                                     day=string_sub(backup_time_str, 9, 10),
                                                     hour=string_sub(backup_time_str, 12, 13),
                                                     min=string_sub(backup_time_str, 15, 16)})
                        if backup_time < cutoff then
                            os.remove(full_path)
                            deleted = deleted + 1
                            self.logger:info("Altes Backup gelöscht: " .. entry)
                        end
                    else
                        self.logger:warn("Konnte Backup-Datum nicht parsen: " .. entry)
                    end
                end
            end
        end
    end
    
    if deleted == 0 then
        self.logger:info("Keine alten Backups zum Löschen")
    else
        self.logger:info(string_format("%d alte Backups gelöscht (< 3 Tage)", deleted))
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
        state.last_tree_update = os_date("%Y-%m-%dT%H:%M:%S")
    end
    
    -- 2. tree.db aktualisieren (intern v2)
    self.logger:info("Aktualisiere tree.db v2...")
    self:update_tree_db_v2()
    
    -- 3. Änderungen prüfen
    self.logger:info("Prüfe auf Dokumentations-Änderungen...")
    local changes, current_hashes = self:check_for_changes()
    
    if #changes > 0 then
        self.logger:info(string.format("%d Änderungen gefunden:", #changes))
        local limit = math.min(10, #changes)
        for i = 1, limit do
            self.logger:info("  - " .. changes[i])
        end
        if #changes > 10 then
            self.logger:info("  ... und " .. (#changes - 10) .. " weitere")
        end
        
        -- 4. docs.db aktualisieren
        self.logger:info("Aktualisiere docs.db...")
        if self:update_databases() then
            state.last_check = os_date("%Y-%m-%dT%H:%M:%S")
            state.file_hashes = current_hashes
        end
    else
        self.logger:info("Keine Dokumentations-Änderungen gefunden")
    end
    
    -- 5. Prüfe ob Backup fällig (stündlich)
    local last_backup = state.last_backup
    local do_backup = true
    if last_backup then
        local last_backup_time = os_date("%Y-%m-%dT%H:%M:%S", os_time({year=string_sub(last_backup, 1, 4),
                                                                       month=string_sub(last_backup, 6, 7),
                                                                       day=string_sub(last_backup, 9, 10),
                                                                       hour=string_sub(last_backup, 12, 13),
                                                                       min=string_sub(last_backup, 15, 16),
                                                                       sec=string_sub(last_backup, 18, 19)}))
        local now = os_time()
        local diff = os_difftime(now, last_backup_time)
        do_backup = diff >= 3600
    end
    
    if do_backup then
        self.logger:info("Erstelle stündliches Backup...")
        self:create_backup()
        state.last_backup = os_date("%Y-%m-%dT%H:%M:%S")
        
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

-- Hauptfunktion
local maintainer = DatabaseMaintainer:new()
maintainer:run_cycle()
