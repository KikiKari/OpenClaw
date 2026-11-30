#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "300194bdad58695a4d88d8543d7a91703491ab99fbf5be32289167008bd4a171", "source_sha256": "b32d66307e1a3da0f8c6d75edd5baa6dc5d44def64694504db90e3150bc4ac19", "target_language": "lua"}
-- sync_agent.py — portiert nach lua
-- Quelle: python, OpenClaw@gateway1:skills/clawhub-git-sync-agent/scripts/sync_agent.py
-- Erzeugt: 2026-11-30 durch ABSTRACTIONS_MANAGER.py

--[[
Permanenter ClawHub ↔ Git Sync Agent
Multi-Node fähig, stündliche Ausführung
]]

local json = require("dkjson") -- Annahme: dkjson ist installiert
local fs = require("lfs")

-- Import sync functions (Lua hat kein direktes Äquivalent zu sys.path.append)
-- Wir nehmen an, dass sync_clawhub_git.lua im Pfad ist
package.path = package.path .. ";/home/openclaw/.openclaw/workspace/scripts/?.lua"
local sync_clawhub_git = require("sync_clawhub_git")
local sync_to_git = sync_clawhub_git.sync_to_git
local sync_to_clawhub = sync_clawhub_git.sync_to_clawhub
local log = sync_clawhub_git.log
local validate_skill = sync_clawhub_git.validate_skill
local get_file_hash = sync_clawhub_git.get_file_hash

-- Pfade
local CLAWHUB_DIR = "/home/openclaw/.openclaw/workspace/skills"
local GIT_DIR = "/home/openclaw/.openclaw/workspace/git/skills"
local STATE_FILE = "/home/openclaw/.openclaw/workspace/db/sync_state.json"
local BACKUP_ROOT = "/home/openclaw/.openclaw/workspace/backups/sync_agent"

-- Hilfsfunktion: Lese Datei
local function read_file(path)
    local file = io.open(path, "r")
    if not file then return nil end
    local content = file:read("*a")
    file:close()
    return content
end

-- Hilfsfunktion: Schreibe Datei
local function write_file(path, content)
    local dir = path:match("(.+)/[^/]*$")
    if dir and not fs.attributes(dir) then
        os.execute("mkdir -p " .. dir)
    end
    local file = io.open(path, "w")
    if file then
        file:write(content)
        file:close()
    end
end

-- Hilfsfunktion: Pfad existiert und ist Verzeichnis
local function is_dir(path)
    local attr = fs.attributes(path)
    return attr and attr.mode == "directory"
end

-- Hilfsfunktion: Ist verstecktes Verzeichnis?
local function is_hidden(name)
    return name:sub(1,1) == "." or name:sub(1,1) == "_"
end

-- Hilfsfunktion: Datei existiert
local function file_exists(path)
    local f = io.open(path, "r")
    if f then
        f:close()
        return true
    end
    return false
end

-- Lädt den Sync-State
local function load_state()
    local content = read_file(STATE_FILE)
    if content then
        return json.decode(content)
    end
    return { sync_history = {}, pending = {} }
end

-- Speichert den Sync-State
local function save_state(state)
    local dir = STATE_FILE:match("(.+)/[^/]*$")
    if dir and not fs.attributes(dir) then
        os.execute("mkdir -p " .. dir)
    end
    local content = json.encode(state, { indent = true })
    write_file(STATE_FILE, content)
end

-- Findet nur valide Skill-Verzeichnisse in beiden Verzeichnissen
local function get_all_skills()
    local skills = {}

    local function scan_dir(dir_path)
        if not fs.attributes(dir_path) then return end
        for file in fs.dir(dir_path) do
            if file ~= "." and file ~= ".." then
                local full_path = dir_path .. "/" .. file
                if is_dir(full_path) and not is_hidden(file) then
                    local skill_md = full_path .. "/SKILL.md"
                    if file_exists(skill_md) then
                        skills[file] = true
                    end
                end
            end
        end
    end

    scan_dir(CLAWHUB_DIR)
    scan_dir(GIT_DIR)

    local skill_list = {}
    for skill in pairs(skills) do
        table.insert(skill_list, skill)
    end
    table.sort(skill_list)
    return skill_list
end

-- Initialisiert Git-Repo wenn nötig
local function init_git_repo(skill_path, skill_name)
    local git_dir = skill_path .. "/.git"
    if not fs.attributes(git_dir) then
        os.execute("cd " .. skill_path .. " && git init > /dev/null")
        os.execute("cd " .. skill_path .. " && git add . > /dev/null")
        os.execute("cd " .. skill_path .. " && git commit -m 'Initial commit: " .. skill_name .. " skill' > /dev/null")
        log("Git initialized for " .. skill_name)
    end
end

-- Erstellt ein timestamped tar.gz Backup eines Skill-Verzeichnisses
local function backup_skill_dir(skill_path, skill_name)
    if not fs.attributes(skill_path) then return end
    local timestamp = os.date("%Y%m%d%H%M%S")
    local backup_dir = BACKUP_ROOT .. "/" .. timestamp
    local attr = fs.attributes(backup_dir)
    if not attr then
        os.execute("mkdir -p " .. backup_dir)
    end
    local archive_name = skill_name .. "_" .. timestamp .. ".tar.gz"
    local archive_path = backup_dir .. "/" .. archive_name
    os.execute("tar -czf " .. archive_path .. " -C " .. skill_path .. " . > /dev/null")
    log("Backup created for " .. skill_name .. " at " .. archive_path)
end

-- Erzeugt ein Dictionary von Datei-Hashes für einen Skill-Ordner
local function get_hashes(skill_dir)
    local hashes = {}
    local function walk(dir)
        for file in fs.dir(dir) do
            if file ~= "." and file ~= ".." then
                local path = dir .. "/" .. file
                local attr = fs.attributes(path)
                if attr then
                    if attr.mode == "file" then
                        local rel_path = path:sub(#skill_dir + 2) -- relative to skill_dir
                        if not rel_path:find("%.git") then
                            hashes[rel_path] = get_file_hash(path)
                        end
                    elseif attr.mode == "directory" then
                        if not file:find("%.git") then
                            walk(path)
                        end
                    end
                end
            end
        end
    end
    walk(skill_dir)
    return hashes
end

-- Bidirektionale Synchronisation eines Skills
local function sync_skill_bidirectional(skill_name, dry_run)
    local clawhub_path = CLAWHUB_DIR .. "/" .. skill_name
    local git_path = GIT_DIR .. "/" .. skill_name

    -- Fall 1: Nur in ClawHub → zu Git
    if fs.attributes(clawhub_path) and not fs.attributes(git_path) then
        log("NEW in ClawHub: " .. skill_name .. " → syncing to Git")
        if not dry_run then
            backup_skill_dir(clawhub_path, skill_name .. "_clawhub")
        end
        if sync_to_git(skill_name, dry_run) then
            if not dry_run then
                init_git_repo(git_path, skill_name)
            end
            return "synced_to_git"
        end

    -- Fall 2: Nur in Git → zu ClawHub
    elseif fs.attributes(git_path) and not fs.attributes(clawhub_path) then
        log("NEW in Git: " .. skill_name .. " → syncing to ClawHub")
        if not dry_run then
            backup_skill_dir(git_path, skill_name .. "_git")
        end
        if sync_to_clawhub(skill_name, dry_run) then
            return "synced_to_clawhub"
        end

    -- Fall 3: In beiden vorhanden → Vergleiche Timestamps
    elseif fs.attributes(clawhub_path) and fs.attributes(git_path) then
        if not validate_skill(clawhub_path) then
            log("Validation failed for ClawHub skill: " .. skill_name, "ERROR")
            return "error"
        end
        if not validate_skill(git_path) then
            log("Validation failed for Git skill: " .. skill_name, "ERROR")
            return "error"
        end

        local clawhub_hashes = get_hashes(clawhub_path)
        local git_hashes = get_hashes(git_path)

        -- Vergleiche Hash-Tabellen
        local function tables_equal(t1, t2)
            for k, v in pairs(t1) do
                if t2[k] ~= v then return false end
            end
            for k, v in pairs(t2) do
                if t1[k] ~= v then return false end
            end
            return true
        end

        if not tables_equal(clawhub_hashes, git_hashes) then
            log("Content difference detected for: " .. skill_name)

            local clawhub_mtime = fs.attributes(clawhub_path, "modification")
            local git_mtime = fs.attributes(git_path, "modification")
            local direction = "to-git"
            if clawhub_mtime < git_mtime then
                direction = "to-clawhub"
            end

            log("UPDATE: " .. skill_name .. " → syncing " .. direction)
            if not dry_run then
                backup_skill_dir(clawhub_path, skill_name .. "_clawhub")
                backup_skill_dir(git_path, skill_name .. "_git")
            end

            local sync_func = sync_to_git
            if direction == "to-clawhub" then
                sync_func = sync_to_clawhub
            end

            if sync_func(skill_name, dry_run) then
                if not dry_run and direction == "to-git" then
                    os.execute("cd " .. git_path .. " && git add . > /dev/null")
                    local msg = "Sync from ClawHub content diff: " .. os.date("%Y-%m-%d %H:%M")
                    os.execute("cd " .. git_path .. " && git commit -m '" .. msg .. "' > /dev/null")
                end
                return direction == "to-git" and "updated_git" or "updated_clawhub"
            else
                log("Failed to sync " .. skill_name .. " to Git after content diff", "ERROR")
                return "error"
            end
        else
            log("Content is identical for: " .. skill_name)
            return "no_change"
        end
    end

    return "no_change"
end

-- Hauptfunktion des Sync-Agents
local function main()
    -- Argumente parsen (einfach: nur --dry-run)
    local dry_run = false
    for i, arg in ipairs(arg) do
        if arg == "--dry-run" then
            dry_run = true
        end
    end

    log("=== ClawHub ↔ Git Sync Agent gestartet ===")

    local state = load_state()
    local all_skills = get_all_skills()
    log("Gefundene Skills: " .. #all_skills)

    local results = {
        synced_to_git = {},
        synced_to_clawhub = {},
        updated_git = {},
        updated_clawhub = {},
        no_change = {},
        errors = {}
    }

    for _, skill in ipairs(all_skills) do
        local ok, result = pcall(sync_skill_bidirectional, skill, dry_run)
        if ok then
            table.insert(results[result], skill)
        else
            log("ERROR syncing " .. skill .. ": " .. result, "ERROR")
            table.insert(results.errors, skill)
        end
    end

    -- Zusammenfassung
    log("\n=== SYNC ZUSAMMENFASSUNG ===")
    log("Neu in Git: " .. #results.synced_to_git .. " - " .. json.encode(results.synced_to_git))
    log("Neu in ClawHub: " .. #results.synced_to_clawhub .. " - " .. json.encode(results.synced_to_clawhub))
    log("Git aktualisiert: " .. #results.updated_git .. " - " .. json.encode(results.updated_git))
    log("ClawHub aktualisiert: " .. #results.updated_clawhub .. " - " .. json.encode(results.updated_clawhub))
    log("Keine Änderung: " .. #results.no_change)
    log("Fehler: " .. #results.errors .. " - " .. json.encode(results.errors))

    -- Dry-Run bleibt nicht-mutierend
    if not dry_run then
        if not state.sync_history then
            state.sync_history = {}
        end
        local entry = {
            timestamp = os.date("!%Y-%m-%dT%H:%M:%S", os.time()),
            results = results
        }
        table.insert(state.sync_history, entry)
        -- Nur letzte 100 Einträge behalten
        while #state.sync_history > 100 do
            table.remove(state.sync_history, 1)
        end
        save_state(state)
    end

    log("=== Sync Agent beendet ===\n")
end

-- Start
main()
