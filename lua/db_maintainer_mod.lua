#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "839d57cc63baeb60c23adb7981b940f9aa1251ef477d6f3cbe9d3831deec1a1e", "source_sha256": "a31945a81504b911c77559a9bed77b74bf3d3be4f62892c7c85a3398598ddd53", "target_language": "lua"}
-- db_maintainer_mod.py — portiert nach lua
-- Quelle: python, OpenClaw@gateway2:tmp/db_maintainer_mod.py
-- Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

-- Database Maintainer Sub-Agent
-- Automated database maintenance with 30min checks, hourly backups (3 days retention),
-- band tree command execution for important/openclaw-tree.txt

local WORKSPACE = "/workspace"
local DB_DIR = WORKSPACE .. "/db"
local BACKUP_DIR = DB_DIR .. "/backups"
local LOG_DIR = WORKSPACE .. "/logs/db-maintainer"
local IMPORTANT_DIR = WORKSPACE .. "/important"

-- Hilfsfunktionen
local function shell_quote(s)
  return "'" .. tostring(s):gsub("'", "'\\''") .. "'"
end

local function exec_ok(cmd)
  local r = os.execute(cmd)
  if r == true then
    return true
  elseif type(r) == "number" then
    return r == 0
  end
  return false
end

local function mkdir_p(path)
  return exec_ok("mkdir -p " .. shell_quote(path))
end

local function sha256_file(path)
  local p = io.popen("sha256sum " .. shell_quote(path) .. " 2>/dev/null")
  if not p then
    return nil
  end
  local line = p:read("*l")
  p:close()
  if line then
    return line:match("^(%x+)")
  end
  return nil
end

-- Verzeichnisse erstellen
mkdir_p(BACKUP_DIR)
mkdir_p(LOG_DIR)
mkdir_p(IMPORTANT_DIR)

local Logger = {}
Logger.__index = Logger

function Logger.new()
  local self = setmetatable({}, Logger)
  local today = os.date("%Y-%m-%d")
  self.log_file = LOG_DIR .. "/" .. today .. ".log"
  return self
end

function Logger:log(level, message)
  local timestamp = os.date("%Y-%m-%d %H:%M:%S")
  local line = string.format("[%s] [%s] %s", timestamp, level, message)
  print(line)
  local f = io.open(self.log_file, "a")
  if f then
    f:write(line, "\n")
    f:close()
  end
end

local DatabaseMaintainer = {}
DatabaseMaintainer.__index = DatabaseMaintainer

function DatabaseMaintainer.new()
  local self = setmetatable({}, DatabaseMaintainer)
  self.logger = Logger.new()
  return self
end

function DatabaseMaintainer:list_databases()
  local dbs = {}
  local cmd = string.format(
    "find %s -maxdepth 1 -type f \\( -name '*.db' -o -name '*.sqlite' -o -name '*.sqlite3' \\) 2>/dev/null",
    shell_quote(DB_DIR))
  local p = io.popen(cmd)
  if p then
    for line in p:lines() do
      dbs[#dbs + 1] = line
    end
    p:close()
  end
  return dbs
end

function DatabaseMaintainer:check_databases()
  local dbs = self:list_databases()
  if #dbs == 0 then
    self.logger:log("INFO", "Keine Datenbanken gefunden")
    return
  end
  for _, db in ipairs(dbs) do
    local cmd = string.format("sqlite3 %s 'PRAGMA integrity_check;' 2>&1", shell_quote(db))
    local p = io.popen(cmd)
    local result = ""
    if p then
      result = p:read("*a") or ""
      p:close()
    end
    result = result:gsub("%s+$", "")
    if result == "ok" then
      self.logger:log("INFO", "Integritaetspruefung OK: " .. db)
    else
      self.logger:log("ERROR", "Integritaetspruefung fehlgeschlagen: " .. db .. " -> " .. result)
    end
  end
end

function DatabaseMaintainer:backup_databases()
  local dbs = self:list_databases()
  if #dbs == 0 then
    self.logger:log("INFO", "Keine Datenbanken zum Sichern")
    return
  end
  local stamp = os.date("%Y%m%d_%H%M%S")
  for _, db in ipairs(dbs) do
    local name = db:match("([^/]+)$")
    local dst = BACKUP_DIR .. "/" .. name .. "." .. stamp .. ".bak"
    if exec_ok(string.format("cp -p %s %s", shell_quote(db), shell_quote(dst))) then
      local digest = sha256_file(dst)
      self.logger:log("INFO", string.format("Backup erstellt: %s (sha256=%s)", dst, digest or "n/a"))
    else
      self.logger:log("ERROR", "Backup fehlgeschlagen: " .. db)
    end
  end
end

function DatabaseMaintainer:cleanup_old_backups()
  local cmd = string.format(
    "find %s -maxdepth 1 -type f -mtime +3 -print -delete 2>/dev/null",
    shell_quote(BACKUP_DIR))
  local p = io.popen(cmd)
  if p then
    for line in p:lines() do
      self.logger:log("INFO", "Altes Backup entfernt: " .. line)
    end
    p:close()
  end
end

function DatabaseMaintainer:run_band_tree()
  local out_path = IMPORTANT_DIR .. "/openclaw-tree.txt"
  local p = io.popen("band tree 2>/dev/null")
  if not p then
    self.logger:log("WARN", "band tree konnte nicht gestartet werden")
    return
  end
  local output = p:read("*a") or ""
  p:close()
  local f = io.open(out_path, "w")
  if f then
    f:write(output)
    f:close()
    self.logger:log("INFO", "band tree ausgefuehrt -> " .. out_path)
  else
    self.logger:log("ERROR", "Konnte " .. out_path .. " nicht schreiben")
  end
end

function DatabaseMaintainer:run_once()
  self:check_databases()
  self:backup_databases()
  self:cleanup_old_backups()
  self:run_band_tree()
end

function DatabaseMaintainer:run()
  self.logger:log("INFO", "Database Maintainer gestartet")
  local last_backup = 0
  while true do
    self:check_databases()
    local now = os.time()
    if now - last_backup >= 3600 then
      self:backup_databases()
      self:cleanup_old_backups()
      last_backup = now
    end
    self:run_band_tree()
    os.execute("sleep 1800")
  end
end

local function main()
  local maintainer = DatabaseMaintainer.new()
  local mode = arg and arg[1] or nil
  if mode == "once" then
    maintainer:run_once()
  else
    maintainer:run()
  end
end

main()
