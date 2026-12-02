#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "45c50ba06fc040a5f10592fa8ccb0ad9fe226c9ea3a2c2b1133a2e0a9c5a1204", "source_sha256": "0e331fcce8e53114bd811a13976aac289aa7bb7dfc0cd5e0656ade58fb6555c7", "target_language": "lua"}
-- db_maintainer_copy.py — portiert nach lua
-- Quelle: python, OpenClaw@gateway2:db_maintainer_copy.py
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
local assert = assert

-- Hilfsfunktionen
local function mkdir_p(path)
    local ok, err = lfs.mkdir(path)
    if not ok and string_match(err, "File exists") then
        return true
    end
    return ok, err
end

local function file_exists(path)
    local f = io_open(path, "r")
    if f then
        f:close()
        return true
    end
    return false
end

local function get_file_hash(filepath)
    local f = io_open(filepath, "rb")
    if not f then return nil end
    local content = f:read("*a")
    f:close()
    -- MD5-Hash berechnen (ohne externe Bibliothek: Lua 5.2+ hat keine eingebaute MD5)
    -- Wir simulieren hier eine einfache Hash-Funktion für Kompatibilität.
    -- In echten Umgebungen sollte man eine externe MD5-Bibliothek wie luajit-md5 nutzen.
    local hash = 0
    for i = 1, #content do
        hash = (hash * 31 + string.byte(content, i)) % 0xFFFFFFFF
    end
    return string_format("%08x", hash)
end

local function copy_file(src, dst)
    local fsrc = io_open(src, "rb")
    if not fsrc then return false end
    local fdst = io_open(dst, "wb")
    if not fdst then
        fsrc:close()
        return false
    end
    local content = fsrc:read("*a")
    fsrc:close()
    fdst:write(content)
    fdst:close()
    return true
end

local function run_command(cmd)
    local handle = io.popen(cmd, "r")
    if not handle then return nil end
    local result = handle:read("*a")
    handle:close()
    return result
end

local function run_subprocess(cmd)
    -- Lua hat keine direkte subprocess-Unterstützung wie Python.
    -- Wir nutzen io.popen für stdout/stderr, aber keine Trennung.
    -- Für echte Trennung bräuchte man C-Code oder LuaJIT FFI.
    -- Hier simulieren wir es mit io.popen und Ausgabe-Redirektion.
    local full_cmd = string_format("%s 2>&1", cmd)
    local handle = io.popen(full_cmd, "r")
    if not handle then return { returncode = -1, stdout = "", stderr = "" } end
    local output = handle:read("*a")
    local returncode = handle:close()
    -- returncode ist nil bei Erfolg, sonst exit code
    return {
        returncode = returncode == nil and 0 or returncode,
        stdout = output,
        stderr = ""
    }
end

-- Pfade
local WORKSPACE = "."
local DB_DIR = WORKSPACE .. "/db"
local BACKUP_DIR = DB_DIR .. "/backups"
local LOG_DIR = WORKSPACE .. "/logs/db-maintainer"
local IMPORTANT_DIR = WORKSPACE .. "/important"

-- Verzeichnisse erstellen
mkdir_p(BACKUP_DIR)
mkdir_p(LOG_DIR)

-- Logger-Klasse
local Logger = {}
function Logger:new()
    local obj = {}
    local today = os_date("%Y-%m-%d")
    obj.log_file = LOG_DIR .. "/" .. today .. ".log"
    setmetatable(obj, self)
    self.__index = self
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

-- DatabaseMaintainer-Klasse
local DatabaseMaintainer = {}
function DatabaseMaintainer:new()
    local obj = {}
    obj.logger = Logger:new()
    obj.state_file = DB_DIR .. "/maintainer_state.json"
    obj.retention_days = 3
    setmetatable(obj, self)
    self.__index = self
    return obj
end

function DatabaseMaintainer:load_state()
    if file_exists(self.state_file) then
        local f = io_open(self.state_file, "r")
        if f then
            local content = f:read("*a")
            f:close()
            -- Einfache JSON-Parsing (nur für diesen Fall)
            local state = {}
            for key, value in string_gmatch(content, '"(%w+)":%s*([^,}]+)') do
                if value == "null" then
                    state[key] = nil
                elseif string_match(value, "^%d+$") then
                    state[key] = tonumber(value)
                else
                    state[key] = string_gsub(value, "^%s*\"(.*)\"%s*$", "%1")
                end
            end
            -- file_hashes als Tabelle extrahieren (sehr einfach)
            local hashes = {}
            for path, hash in string_gmatch(content, '"([^"]+)":%s*"([^"]+)"') do
                if path ~= "last_check" and path ~= "last_backup" and path ~= "last_tree_update" then
                    hashes[path] = hash
                end
            end
            state.file_hashes = hashes
            return state
        end
    end
    return { last_check = nil, last_backup = nil, last_tree_update = nil, file_hashes = {} }
end

function DatabaseMaintainer:save_state(state)
    local f = io_open(self.state_file, "w")
    if not f then return end
    f:write("{\n")
    f:write(string_format('  "last_check": %s,\n', state.last_check and string_format('"%s"', state.last_check) or "null"))
    f:write(string_format('  "last_backup": %s,\n', state.last_backup and string_format('"%s"', state.last_backup) or "null"))
    f:write(string_format('  "last_tree_update": %s,\n', state.last_tree_update and string_format('"%s"', state.last_tree_update) or "null"))
    f:write('  "file_hashes": {\n')
    local first = true
    for path, hash in pairs(state.file_hashes) do
        if not first then f:write(",\n") end
        f:write(string_format('    "%s": "%s"', path, hash))
        first = false
    end
    f:write("\n  }\n")
    f:write("}\n")
    f:close()
end

function DatabaseMaintainer:run_tree_command()
    local cmd = string_format("tree -a -L 6 %s", WORKSPACE)
    local result = run_subprocess(cmd)
    if result.returncode == 0 then
        self.logger:info("tree -a -L 6 erfolgreich ausgeführt")
        return result.stdout
    else
        self.logger:error(string_format("tree command fehlgeschlagen: %s", result.stdout))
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
    local f = io_open(tree_file, "w")
    if not f then
        self.logger:error("Fehler beim Schreiben von openclaw-tree.txt: Datei nicht schreibbar")
        return false
    end
    f:write(header)
    f:write(tree_output)
    f:close()
    self.logger:info(string_format("openclaw-tree.txt aktualisiert: %s", tree_file))
    return true
end

function DatabaseMaintainer:scan_documentations()
    local docs = {}
    -- Einfacher Scan: alle .md Dateien im Workspace (ohne Rekursionstiefe)
    -- Lua's lfs.dir ist nicht rekursiv, daher nur root + ein Level
    local function scan_dir(dir)
        for entry in lfs.dir(dir) do
            if entry ~= "." and entry ~= ".." then
                local path = dir .. "/" .. entry
                local attr = lfs.attributes(path)
                if attr.mode == "file" and string_match(entry, "%.md$") then
                    local rel_path = string_gsub(path, "^%./", "")
                    if not string_match(rel_path, "db/backups") and not string_match(rel_path, "node_modules") then
                        table_insert(docs, {
                            path = rel_path,
                            hash = get_file_hash(path),
                            mtime = attr.modification
                        })
                    end
                elseif attr.mode == "directory" then
                    scan_dir(path)
                end
            end
        end
    end
    scan_dir(WORKSPACE)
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
    local cmd = string_format("python3 %s/scripts/update_docs_db.py", WORKSPACE)
    local result = run_subprocess(cmd)
    if result.returncode == 0 then
        self.logger:info("docs.db aktualisiert")
        return true
    else
        self.logger:error(string_format("DB-Update fehlgeschlagen: %s", result.stdout))
        return false
    end
end

function DatabaseMaintainer:update_tree_db_v2()
    local cmd = string_format("python3 %s/scripts/tree_indexer_v2.py", WORKSPACE)
    local result = run_subprocess(cmd)
    if result.returncode == 0 then
        self.logger:info("tree.db v2 aktualisiert")
        return true
    else
        self.logger:error(string_format("Tree-DB v2 fehlgeschlagen: %s", result.stdout))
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
                self.logger:info(string_format("Backup erstellt: %s", backup_name))
            end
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
                if attr.mode == "file" and string_match(entry, db_name .. "%.bak$") then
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
                            os.remove(full_path)
                            deleted = deleted + 1
                            self.logger:info(string_format("Altes Backup gelöscht: %s", entry))
                        end
                    else
                        self.logger:warn(string_format("Konnte Backup-Datum nicht parsen: %s", entry))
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
        self.logger:info(string_format("%d Änderungen gefunden:", #changes))
        for i = 1, math.min(10, #changes) do
            self.logger:info("  - " .. changes[i])
        end
        if #changes > 10 then
            self.logger:info(string_format("  ... und %d weitere", #changes - 10))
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
        local last_backup_time = os_date("!%Y-%m-%dT%H:%M:%S", os_time(os_date("*t", os_date(last_backup))))
        local diff = os_difftime(os_time(), last_backup_time)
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
local function main()
    local maintainer = DatabaseMaintainer:new()
    local ok, err = pcall(function()
        maintainer:run_cycle()
    end)
    if not ok then
        maintainer.logger:error(string_format("CRITICAL ERROR: %s", err))
        os.exit(1)
    end
end

main()
