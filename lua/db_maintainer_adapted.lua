#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "d64e85e4351aa4c1c4f0328b42eca616d7502ff4aaeefff11009af66114c56e8", "source_sha256": "5b380d1a67da5f2652bc4d722b5a632cc7d287de264a2e8af36a525e00d5a9ec", "target_language": "lua"}
-- db_maintainer_adapted.py — portiert nach lua
-- Quelle: python, OpenClaw@gateway2:db_maintainer_adapted.py
-- Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

--[[
Database Maintainer Sub-Agent - Adapted for container
Automated database maintenance with 30min checks, hourly backups (3 days retention),
band tree command execution for important/openclaw-tree.txt
]]

local sqlite3 = require("lsqlite3")
local json = require("cjson")
local posix = require("posix")

-- Use the actual workspace path inside container
local WORKSPACE = "/workspace/.openclaw/workspace"
local DB_DIR = WORKSPACE .. "/db"
local BACKUP_DIR = DB_DIR .. "/backups"
local LOG_DIR = WORKSPACE .. "/logs/db-maintainer"
local IMPORTANT_DIR = WORKSPACE .. "/important"

-- Verzeichnisse erstellen
os.execute(string.format("mkdir -p %s", BACKUP_DIR))
os.execute(string.format("mkdir -p %s", LOG_DIR))

local Logger = {}
Logger.__index = Logger

function Logger:new()
    local obj = {
        log_file = string.format("%s/%s.log", LOG_DIR, os.date("%Y-%m-%d"))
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

local DatabaseMaintainer = {}
DatabaseMaintainer.__index = DatabaseMaintainer

function DatabaseMaintainer:new()
    local obj = {
        logger = Logger:new(),
        state_file = DB_DIR .. "/maintainer_state.json",
        retention_days = 3  -- 3 Tage Backup-Aufbewahrung
    }
    setmetatable(obj, DatabaseMaintainer)
    return obj
end

function DatabaseMaintainer:load_state()
    -- Lädt letzten Check-Zustand
    local file = io.open(self.state_file, "r")
    if file then
        local content = file:read("*all")
        file:close()
        local success, state = pcall(json.decode, content)
        if success then
            return state
        end
    end
    return {last_check = nil, last_backup = nil, last_tree_update = nil, file_hashes = {}}
end

function DatabaseMaintainer:save_state(state)
    -- Speichert aktuellen Zustand
    local file = io.open(self.state_file, "w")
    if file then
        file:write(json.encode(state))
        file:close()
    end
end

function DatabaseMaintainer:get_file_hash(filepath)
    -- Berechnet MD5-Hash einer Datei
    local handle = io.popen(string.format("md5sum %s 2>/dev/null | cut -d' ' -f1", filepath))
    if handle then
        local result = handle:read("*a"):gsub("%s+", "")
        handle:close()
        if result ~= "" then
            return result
        end
    end
    return nil
end

function DatabaseMaintainer:run_tree_command()
    -- Führt tree -a -L 6 auf workspace aus und gibt Ergebnis zurück
    local handle = io.popen(string.format("timeout 60 tree -a -L 6 %s 2>&1", WORKSPACE))
    if handle then
        local result = handle:read("*a")
        local success, _, _, rc = handle:close()
        if success and rc == 0 then
            self.logger:info("tree -a -L 6 erfolgreich ausgeführt")
            return result
        else
            self.logger:warn(string.format("tree command fehlgeschlagen: %s, fallback to Python implementation", result))
            return self:_python_tree()
        end
    else
        self.logger:warn("tree command nicht gefunden, verwende Python Implementation")
        return self:_python_tree()
    end
end

function DatabaseMaintainer:_python_tree()
    -- Python implementation of tree -a -L 6
    local function scandir(path)
        local files = {}
        local handle = io.popen(string.format("ls -1A %s 2>/dev/null", path))
        if handle then
            for filename in handle:lines() do
                table.insert(files, filename)
            end
            handle:close()
        end
        return files
    end

    local lines = {}
    local max_depth = 6

    local function walk(dir_path, prefix, depth)
        if depth > max_depth then
            return
        end
        local entries = scandir(dir_path)
        table.sort(entries)

        for i, entry in ipairs(entries) do
            local is_last = (i == #entries)
            local connector = is_last and "└── " or "├── "
            table.insert(lines, prefix .. connector .. entry)
            local full_path = dir_path .. "/" .. entry
            local attr = posix.stat(full_path, "type")
            if attr == "directory" and depth < max_depth then
                local extension = is_last and "    " or "│   "
                walk(full_path, prefix .. extension, depth + 1)
            end
        end
    end

    table.insert(lines, WORKSPACE:match("[^/]+$"))
    walk(WORKSPACE, "", 0)
    return table.concat(lines, "\n")
end

function DatabaseMaintainer:update_tree_file(tree_output)
    -- Schreibt tree-output in important/openclaw-tree.txt
    if not tree_output then
        return false
    end

    local tree_file = IMPORTANT_DIR .. "/openclaw-tree.txt"

    -- Header mit Timestamp
    local header = string.format([[
# OpenClaw Workspace Tree
# Generiert: %s
# Befehl: tree -a -L 6 %s
# Diese Datei wird automatisch von db-maintainer aktualisiert

]], os.date("!%Y-%m-%dT%H:%M:%SZ"), WORKSPACE)

    local file = io.open(tree_file, "w")
    if file then
        file:write(header)
        file:write(tree_output)
        file:close()
        self.logger:info(string.format("openclaw-tree.txt aktualisiert: %s", tree_file))
        return true
    else
        self.logger:error(string.format("Fehler beim Schreiben von openclaw-tree.txt: %s", tree_file))
        return false
    end
end

function DatabaseMaintainer:scan_documentations()
    -- Scannt alle .md Dateien auf Änderungen
    local docs = {}
    local handle = io.popen(string.format("find %s -name '*.md' -not -path '%s/db/backups/*' -not -path '*/node_modules/*' -type f 2>/dev/null", WORKSPACE, WORKSPACE))
    
    if handle then
        for filepath in handle:lines() do
            local rel_path = filepath:sub(#WORKSPACE+2)
            local stat = posix.stat(filepath)
            if stat then
                table.insert(docs, {
                    path = rel_path,
                    hash = self:get_file_hash(filepath),
                    mtime = stat.mtime
                })
            end
        end
        handle:close()
    end
    
    return docs
end

function DatabaseMaintainer:check_for_changes()
    -- Prüft auf Änderungen seit letztem Lauf
    local state = self:load_state()
    local current_docs = self:scan_documentations()

    local changes = {}
    local current_hashes = {}

    for _, doc in ipairs(current_docs) do
        local path = doc.path
        current_hashes[path] = doc.hash

        if not state.file_hashes[path] then
            table.insert(changes, string.format("NEW: %s", path))
        elseif state.file_hashes[path] ~= doc.hash then
            table.insert(changes, string.format("CHANGED: %s", path))
        end
    end

    -- Prüfe auf gelöschte Dateien
    for old_path, _ in pairs(state.file_hashes) do
        if not current_hashes[old_path] then
            table.insert(changes, string.format("DELETED: %s", old_path))
        end
    end

    return changes, current_hashes
end

function DatabaseMaintainer:update_databases()
    -- Führt DB-Update-Scripts aus
    local handle = io.popen(string.format("timeout 60 python3 %s/scripts/update_docs_db.py 2>&1", WORKSPACE))
    if handle then
        local result = handle:read("*a")
        local success, _, _, rc = handle:close()
        if success and rc == 0 then
            self.logger:info("docs.db aktualisiert")
            return true
        else
            self.logger:error(string.format("DB-Update fehlgeschlagen: %s", result))
            return false
        end
    else
        self.logger:error("DB-Update Exception: Failed to execute command")
        return false
    end
end

function DatabaseMaintainer:update_tree_db_v2()
    -- Führt tree_indexer_v2.py aus
    local handle = io.popen(string.format("timeout 120 python3 %s/scripts/tree_indexer_v2.py 2>&1", WORKSPACE))
    if handle then
        local result = handle:read("*a")
        local success, _, _, rc = handle:close()
        if success and rc == 0 then
            self.logger:info("tree.db v2 aktualisiert")
            return true
        else
            self.logger:error(string.format("Tree-DB v2 fehlgeschlagen: %s", result))
            return false
        end
    else
        self.logger:error("Tree-DB v2 Exception: Failed to execute command")
        return false
    end
end

function DatabaseMaintainer:create_backup()
    -- Erstellt Backup beider Datenbanken
    local timestamp = os.date("%Y-%m-%d_%H-%M")

    for _, db_name in ipairs({"docs.db", "tree.db"}) do
        local source = DB_DIR .. "/" .. db_name
        if posix.stat(source) then
            local backup_name = string.format("%s_%s.bak", timestamp, db_name)
            local backup_path = BACKUP_DIR .. "/" .. backup_name
            os.execute(string.format("cp %s %s", source, backup_path))
            self.logger:info(string.format("Backup erstellt: %s", backup_name))
        end
    end

    return timestamp
end

function DatabaseMaintainer:cleanup_old_backups()
    -- Löscht Backups älter als 3 Tage
    local cutoff = os.time() - (self.retention_days * 24 * 60 * 60)
    local deleted = 0

    for _, db_name in ipairs({"docs.db", "tree.db"}) do
        local handle = io.popen(string.format("ls %s/*_%s.bak 2>/dev/null", BACKUP_DIR, db_name))
        if handle then
            for backup in handle:lines() do
                -- Extrahiere Datum aus filename (Format: YYYY-MM-DD_HH-MM)
                local basename = backup:match("([^/]+)$")
                local date_part, time_part = basename:match("([^_]+)_([^_]+)")
                if date_part and time_part then
                    local year, month, day = date_part:match("(%d+)%-(%d+)%-(%d+)")
                    local hour, minute = time_part:match("(%d+)%-(%d+)")
                    if year and month and day and hour and minute then
                        local backup_time = os.time({year=tonumber(year), month=tonumber(month), day=tonumber(day), 
                                                    hour=tonumber(hour), min=tonumber(minute), sec=0})
                        if backup_time < cutoff then
                            os.remove(backup)
                            deleted = deleted + 1
                            self.logger:info(string.format("Altes Backup gelöscht: %s", basename))
                        end
                    end
                else
                    self.logger:warn(string.format("Konnte Backup-Datum nicht parsen: %s", basename))
                end
            end
            handle:close()
        end
    end

    if deleted == 0 then
        self.logger:info("Keine alten Backups zum Löschen")
    else
        self.logger:info(string.format("%d alte Backups gelöscht (< 3 Tage)", deleted))
    end
end

function DatabaseMaintainer:run_cycle()
    -- Ein kompletter Wartungszyklus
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
        self.logger:info(string.format("%d Änderungen gefunden:", #changes))
        for i, change in ipairs(changes) do
            if i <= 10 then
                self.logger:info(string.format("  - %s", change))
            end
        end
        if #changes > 10 then
            self.logger:info(string.format("  ... und %d weitere", #changes-10))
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

    local do_backup
    if last_backup then
        local year, month, day, hour, minute, second = last_backup:match("(%d+)%-(%d+)%-(%d+)T(%d+):(%d+):(%d+)Z")
        if year then
            local last_backup_time = os.time({year=tonumber(year), month=tonumber(month), day=tonumber(day), 
                                              hour=tonumber(hour), min=tonumber(minute), sec=tonumber(second)})
            do_backup = (os.time() - last_backup_time) >= (60 * 60)  -- 1 Stunde
        else
            do_backup = true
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
    -- Hauptfunktion
    local maintainer = DatabaseMaintainer:new()

    local success, err = pcall(function()
        maintainer:run_cycle()
    end)

    if not success then
        maintainer.logger:error(string.format("CRITICAL ERROR: %s", err))
        os.exit(1)
    end
end

main()
