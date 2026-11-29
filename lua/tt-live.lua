#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "77c6d1135a07cc055f0b565a5b4c0a479bc4117b8bb608959faa48c707881a1c", "source_sha256": "e7e13a539e59c7952bacfa7da43ad153e7fbded31854b768a7094755c29ef158", "target_language": "lua"}
-- tt-live.sh — portiert nach lua
-- Quelle: shell, workspace@local:tiktok-monitor/tt-live.sh
-- Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

-- tt-live.lua — TikTok LIVE monitor wrapper
-- Separate browser-free SIGI/Webcast component; see workspace/TIKTOK-CURRENT.md.
--
-- Dispatches subcommands to tt_live.py. The daemon subcommand is spawned in
-- the background with nohup so it survives shell exit; check and url run in
-- the foreground and pass through their exit codes.
--
-- This wrapper is intentionally minimal. It does not parse subcommand flags;
-- everything after the subcommand name is forwarded to tt_live.py untouched.

local function basename(str)
  local name = string.match(str, "([^/]-)$")
  return name or str
end

local function dirname(str)
  local dir = string.match(str, "(.+)/")
  return dir or "."
end

local function abspath(path)
  if string.sub(path, 1, 1) == "/" then
    return path
  else
    local current = io.popen("pwd"):read("*l")
    return current .. "/" .. path
  end
end

local function which(name)
  local f = io.popen("which " .. name .. " 2>/dev/null")
  local path = f:read("*l")
  f:close()
  return path ~= nil and path or nil
end

local function file_exists(name)
  local f=io.open(name,"r")
  if f~=nil then io.close(f) return true else return false end
end

local SCRIPT_NAME = arg[0] or "tt-live.lua"
local SCRIPT_DIR = dirname(abspath(SCRIPT_NAME))
local PY_CORE = SCRIPT_DIR .. "/tt_live.py"

-- Workspace root: env override or default. Mirrors tt_live.py's logic so the
-- wrapper-managed log directory ends up under the same workspace.
local WORKSPACE = os.getenv("TT_LIVE_WORKSPACE") or (os.getenv("HOME") .. "/.openclaw/workspace/tiktok-monitor")
local LOG_DIR = WORKSPACE .. "/logs"
local EVENTS_DIR = WORKSPACE .. "/state/tt-live"

-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------

local function err(...)
  io.stderr:write(table.concat({...}, " ") .. "\n")
end

local function usage()
  print([[
Usage:
  tt-live.sh check  <username> [--room-info]
  tt-live.sh url    <username> [--verbose|-v] [--json]
  tt-live.sh daemon <username> [--hours N] [--poll-min M]
  tt-live.sh help | --help | -h

Subcommands:
  check    One-shot live status check; JSON to stdout.
           --room-info: when live, add an 'info' object (title, viewers, …).
           Exit 0 = live, 1 = offline, 2 = error.

  url      Resolve current m3u8 stream URL.
           Default: bare URL to stdout. --json: one JSON object
           {url, source, room_id, unique_id, nickname, info, qualities}.
           Exit 0 = ok, 1 = offline, 2 = error.

  daemon   Spawn a background daemon that polls the user for --hours hours
           (default 24) at --poll-min minute intervals (minimum 10).
           Prints pid, log path, workspace, and events dir to stdout.
           Exit 0 = spawned, 2 = spawn failed.

Environment:
  TT_LIVE_WORKSPACE   Workspace root.
                      Default: ~/.openclaw/workspace/tiktok-monitor]])
end

local function require_python()
  if not which("python3") then
    err("error: python3 not found on PATH")
    os.exit(2)
  end
end

local function require_core()
  if not file_exists(PY_CORE) then
    err("error: tt_live.py not found at: " .. PY_CORE)
    os.exit(2)
  end
end

-- ---------------------------------------------------------------------------
-- Dispatch
-- ---------------------------------------------------------------------------

local cmd = arg[1]

if cmd == "check" then
  require_python()
  require_core()
  table.remove(arg, 1)
  local args = {"python3", PY_CORE, "check"}
  for i, v in ipairs(arg) do
    table.insert(args, v)
  end
  os.execute(table.concat(args, " "))
  os.exit(0)

elseif cmd == "url" then
  require_python()
  require_core()
  table.remove(arg, 1)
  local args = {"python3", PY_CORE, "url"}
  for i, v in ipairs(arg) do
    table.insert(args, v)
  end
  os.execute(table.concat(args, " "))
  os.exit(0)

elseif cmd == "daemon" then
  require_python()
  require_core()
  table.remove(arg, 1)

  if #arg < 1 then
    err("error: daemon requires a username argument")
    err("")
    usage()
    os.exit(2)
  end

  local USERNAME = arg[1]

  -- Reject obviously malformed usernames so the log filename stays sane.
  -- tt_live.py applies its own validation through TikTok's response.
  if string.match(USERNAME, "^%-") or string.find(USERNAME, "/") or string.find(USERNAME, "\\") or USERNAME == "" then
    err("error: invalid username argument: " .. USERNAME)
    os.exit(2)
  end

  os.execute("mkdir -p " .. LOG_DIR)

  local handle = io.popen("date -u +'%Y%m%dT%H%M%SZ'")
  local TS = handle:read("*l")
  handle:close()

  local LOG_FILE = LOG_DIR .. "/daemon-" .. USERNAME .. "-" .. TS .. ".log"

  -- Build command line arguments for python
  local pyargs = {"python3", PY_CORE, "daemon"}
  for i = 1, #arg do
    table.insert(pyargs, arg[i])
  end

  -- Start process in background using nohup
  local cmdstr = "nohup " .. table.concat(pyargs, " ") .. " >>\"" .. LOG_FILE .. "\" 2>&1 &"
  local success = os.execute(cmdstr)
  if not success then
    err("Failed to execute: ", cmdstr)
    os.exit(2)
  end

  -- Get PID of last background job
  local f = io.popen("echo $!")
  local DAEMON_PID = f:read("*l")
  f:close()

  -- Brief liveness probe: wait 1 second and check if process exists
  os.execute("sleep 1")
  local alive_check = io.popen("kill -0 " .. DAEMON_PID .. " 2>/dev/null && echo alive")
  local result = alive_check:read("*l")
  alive_check:close()

  if result ~= "alive" then
    err("error: daemon exited immediately. Check log:")
    err("  " .. LOG_FILE)
    os.exit(2)
  end

  -- Report what the sub-agent / caller needs to find the daemon and its outputs
  print("pid=" .. DAEMON_PID)
  print("username=" .. USERNAME)
  print("workspace=" .. WORKSPACE)
  print("log=" .. LOG_FILE)
  print("events_dir=" .. EVENTS_DIR)
  os.exit(0)

elseif cmd == "help" or cmd == "-h" or cmd == "--help" or cmd == nil then
  usage()
  os.exit(0)

else
  err("error: unknown subcommand: " .. tostring(cmd))
  err("")
  usage()
  os.exit(2)
end
