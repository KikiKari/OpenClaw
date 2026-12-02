#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "e41b2ac65700f734f12d55a7950e179b8ddb9c828c8ae9119517cbe4425702c7", "source_sha256": "cc0846b5b7cd039e07cf8556c16bf6203d0b3f74068f6f2da7f81cc273bbf377", "target_language": "lua"}
-- check_alive.py — portiert nach lua
-- Quelle: python, OpenClaw@gateway2:tiktok-monitor/check_alive.py
-- Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

--[[
check_alive.lua — One-shot TikTok room liveness check.

Standalone tool. Lua port of the browser-console check_alive snippet.
Takes a numeric room_id, calls webcast/room/check_alive, prints the
result as a flat JSON object to stdout.

Self-contained: no import of tt_live.lua, no shared helpers.

Usage:
  check_alive.lua <room_id>

Exit codes:
  0  room is alive
  1  room is NOT alive (offline / ended)
  2  error: usage, validation, HTTP fetch, or parse failure

stdout: one JSON object with these fields:
  room_id     (string, as passed in)
  alive       (bool)
  checked_at  (UTC ISO 8601, second precision)
]]

local json = require("cjson")
local https = require("ssl.https")

-- ---------------------------------------------------------------------------
-- Constants — match tt_live.lua's values, intentionally duplicated to keep
-- this tool standalone. If tt_live.lua's constants change, mirror them here.
-- ---------------------------------------------------------------------------

local REQUEST_TIMEOUT_SEC = 15
local TT_AID = "1988"  -- TikTok webcast app id

local USER_AGENT = (
  "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 " ..
  "(KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36"
)

-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------

local function now_iso()
  -- UTC ISO 8601 with trailing Z, second precision.
  local now = os.date("!%Y-%m-%dT%H:%M:%SZ")
  return now
end

local function http_get(url)
  -- GET a URL via LuaSocket. Returns status, body.
  -- Returns 0, "" on URL/network/timeout errors.
  local headers = {
    ["User-Agent"] = USER_AGENT,
    ["Accept"] = "text/html,application/json,*/*",
    ["Accept-Language"] = "en-US,en;q=0.9",
    ["Referer"] = "https://www.tiktok.com/",
  }

  local res, code, _, headers_resp = https.request{
    url = url,
    method = "GET",
    headers = headers,
    sink = require("ltn12").sink.table,
    timeout = REQUEST_TIMEOUT_SEC,
  }

  if not res then
    return 0, ""
  end

  local body = table.concat(res)
  return tonumber(code), body
end

local function check_alive(room_id)
  -- Call webcast/room/check_alive for a single room_id.
  --
  -- Endpoint:
  --   https://webcast.tiktok.com/webcast/room/check_alive/?aid=1988&room_ids=<id>
  --
  -- Response shape:
  --   { "data": [ { "alive": bool, "room_id": int } ], "status_code": 0, ... }
  --
  -- Returns:
  --   true   if data[0].alive is truthy
  --   false  if data[0] exists and alive is falsy
  --   nil    on any failure (non-200, JSON decode error, empty data array)
  local url = string.format(
    "https://webcast.tiktok.com/webcast/room/check_alive/?aid=%s&room_ids=%s",
    TT_AID, room_id
  )

  local status, body = http_get(url)
  if status ~= 200 or not body or body == "" then
    return nil
  end

  local success, envelope = pcall(json.decode, body)
  if not success then
    return nil
  end

  local items = envelope.data
  if not items or type(items) ~= "table" or #items == 0 then
    return nil
  end

  local first = items[1]
  if not first or type(first) ~= "table" then
    return nil
  end

  return first.alive and true or false
end

-- ---------------------------------------------------------------------------
-- main
-- ---------------------------------------------------------------------------

local function main(arg)
  if #arg ~= 1 then
    io.stderr:write("usage: check_alive.lua <room_id>\n")
    return 2
  end

  local room_id = arg[1]:match("^%s*(.-)%s*$")  -- strip whitespace
  if room_id == "" or not room_id:match("^%d+$") then
    io.stderr:write(string.format(
      "error: invalid room_id (must be numeric): %q\n", arg[1]
    ))
    return 2
  end

  local alive = check_alive(room_id)
  if alive == nil then
    io.stderr:write(string.format(
      "error: failed to check room_id %s (HTTP, parse, or empty response)\n",
      room_id
    ))
    return 2
  end

  local out = {
    room_id = room_id,
    alive = alive,
    checked_at = now_iso(),
  }

  print(json.encode(out))
  return alive and 0 or 1
end

os.exit(main(arg))
