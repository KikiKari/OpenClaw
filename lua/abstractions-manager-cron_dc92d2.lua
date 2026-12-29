#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "d6400991f49881eba924291eb3fd2763e96ede804629fd744d34e51be2fd02e5", "source_sha256": "dc92d263a4de2bfcfe000c77725080966bf593f19606aaea55eceb9a6e1286b5", "target_language": "lua"}
-- abstractions-manager-cron.sh — portiert nach lua
-- Quelle: shell, workspace@local:scripts/abstractions-manager-cron.sh
-- Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

-- Portierung von abstractions-manager-cron.sh nach Lua.

local env = {}

-- Nachschlagen in effektiver Umgebung: .env ueberschreibt geerbte Variablen
local function lookup(name)
  local v = env[name]
  if v ~= nil then
    return v
  end
  return os.getenv(name) or ""
end

-- Einfache Shell-Expansion fuer $NAME und ${NAME}
local function expand(s)
  local out = {}
  local i = 1
  local n = #s
  while i <= n do
    local c = s:sub(i, i)
    if c == "\\" and i < n then
      local nxt = s:sub(i + 1, i + 1)
      if nxt == "$" or nxt == "`" or nxt == '"' or nxt == "\\" then
        out[#out + 1] = nxt
        i = i + 2
      else
        out[#out + 1] = c
        i = i + 1
      end
    elseif c == "$" then
      local name = s:match("^%${([%a_][%w_]*)}", i)
      if name then
        out[#out + 1] = lookup(name)
        i = i + #name + 3
      else
        name = s:match("^%$([%a_][%w_]*)", i)
        if name then
          out[#out + 1] = lookup(name)
          i = i + #name + 1
        else
          out[#out + 1] = c
          i = i + 1
        end
      end
    else
      out[#out + 1] = c
      i = i + 1
    end
  end
  return table.concat(out)
end

-- Wert einer Zuweisung auswerten (Anfuehrungszeichen, Expansion)
local function parse_value(v)
  local q = v:sub(1, 1)
  if #v >= 2 and q == "'" and v:sub(-1) == "'" then
    -- Einfache Anfuehrungszeichen: keine Expansion
    return v:sub(2, -2)
  elseif #v >= 2 and q == '"' and v:sub(-1) == '"' then
    return expand(v:sub(2, -2))
  end
  return expand(v)
end

-- Kommentare ausserhalb von Anfuehrungszeichen entfernen
local function strip_comment(s)
  local in_single, in_double, escaped = false, false, false
  for i = 1, #s do
    local c = s:sub(i, i)
    if escaped then
      escaped = false
    elseif c == "\\" and in_double then
      escaped = true
    elseif c == "'" and not in_double then
      in_single = not in_single
    elseif c == '"' and not in_single then
      in_double = not in_double
    elseif c == "#" and not in_single and not in_double then
      if i == 1 or s:sub(i - 1, i - 1):match("%s") then
        return s:sub(1, i - 1)
      end
    end
  end
  return s
end

-- PATH fest setzen (wie im Original)
env["PATH"] = "/home/openclaw/.local/bin:/usr/local/bin:/usr/bin:/bin"

-- .env einlesen; set -a bedeutet: alle Zuweisungen werden exportiert
local env_path = "/home/openclaw/.openclaw/.env"
local fh, ferr = io.open(env_path, "r")
if not fh then
  io.stderr:write("abstractions-manager-cron: " .. env_path .. ": " .. tostring(ferr) .. "\n")
  os.exit(1)
end

for raw in fh:lines() do
  local line = raw:gsub("\r$", "")
  line = strip_comment(line)
  line = line:gsub("^%s+", ""):gsub("%s+$", "")
  if line ~= "" then
    line = line:gsub("^export%s+", "")
    local key, value = line:match("^([%a_][%w_]*)%s*=%s*(.*)$")
    if key then
      env[key] = parse_value(value)
    end
  end
end
fh:close()

-- : "${OPENROUTER_API_KEY:?OPENROUTER_API_KEY fehlt}"
local api_key = lookup("OPENROUTER_API_KEY")
if api_key == "" then
  io.stderr:write("OPENROUTER_API_KEY fehlt\n")
  os.exit(1)
end

-- export GITHUB_TOKEN="${GITHUB_TOKEN:-${GH_TOKEN:-${GH_ACCESS_TOKEN:-}}}"
local github_token = lookup("GITHUB_TOKEN")
if github_token == "" then
  github_token = lookup("GH_TOKEN")
end
if github_token == "" then
  github_token = lookup("GH_ACCESS_TOKEN")
end
env["GITHUB_TOKEN"] = github_token

-- Argumente sicher fuer die Shell quoten
local function shell_quote(s)
  return "'" .. tostring(s):gsub("'", "'\\''") .. "'"
end

local argv = arg or {}
local quoted_args = {}
for i = 1, #argv do
  quoted_args[#quoted_args + 1] = shell_quote(argv[i])
end

-- Export-Zeilen in stabiler Reihenfolge erzeugen
local names = {}
for k in pairs(env) do
  names[#names + 1] = k
end
table.sort(names)

local parts = {}
for _, k in ipairs(names) do
  parts[#parts + 1] = "export " .. k .. "=" .. shell_quote(env[k])
end

local command = "exec /usr/bin/flock --wait 900 "
  .. shell_quote("/home/openclaw/.openclaw/locks/abstractions-manager.lock")
  .. " /usr/bin/python3 "
  .. shell_quote("/home/openclaw/.openclaw/workspace/skills/script-abstractions-manager/scripts/ABSTRACTIONS_MANAGER.py")
if #quoted_args > 0 then
  command = command .. " " .. table.concat(quoted_args, " ")
end
parts[#parts + 1] = command

local script = table.concat(parts, "\n")

local ok, _, code = os.execute(script)
if type(ok) == "number" then
  -- Lua 5.1: Rueckgabe ist der kodierte Exit-Status
  if ok == 0 then
    os.exit(0)
  end
  os.exit(math.floor(ok / 256))
elseif ok then
  os.exit(0)
else
  os.exit(code or 1)
end
