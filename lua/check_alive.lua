#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "a9068e9b137946e5689431c068216402820f2db090f732bed6e8af29b69c2673", "source_sha256": "b2b002bec47846f7cfa5b0d63d41193bca1173b893884b0339d8263cd9abbc6a", "target_language": "lua"}
-- check_alive.py — portiert nach lua
-- Quelle: python, OpenClaw@gateway1:tiktok-monitor/check_alive.py
-- Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

--[[
check_alive.lua — One-shot TikTok room liveness check.

Part of the separate browser-free tiktok-monitor component.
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
local ltn12 = require("ltn12")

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
  local t = os.date("!*t")
  return string.format("%04d-%02d-%02dT%02d:%02d:%02dZ",
    t.year, t.month, t.day, t.hour, t.min, t.sec)
end

local function http_get(url)
  -- GET a URL via LuaSocket. Returns status, body.
  -- Returns 0, '' on network/timeout errors.
  local headers = {
    ["User-Agent"] = USER_AGENT,
    ["Accept"] = "text/html,application/json,*/*",
    ["Accept-Language"] = "en-US,en;q=0.9",
    ["Referer"] = "https://www.tiktok.com/",
  }
  local body = {}
  local res, code, headers, status = https.request{
    url = url,
    method = "GET",
    headers = headers,
    sink = ltn12.sink.table(body),
    timeout = REQUEST_TIMEOUT_SEC,
  }
  if res then
    return code, table.concat(body)
  else
    return 0, ""
  end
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
  local url = (
    "https://webcast.tiktok.com/webcast/room/check_alive/" ..
    "?aid=" .. TT_AID .. "&room_ids=" .. room_id
  )
  local status, body = http_get(url)
  if status ~= 200 or not body or body == "" then
    return nil
  end
  local success, envelope = pcall(json.decode, body)
  if not success then
    return nil
  end
  local items = envelope.data or {}
  if #items == 0 then
    return nil
  end
  local first = items[1] or {}
  return not not first.alive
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
