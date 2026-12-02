#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "0ac4bc1b34117d3c13f22bb94016f3c0781caf42fa3b5343221de733372418b3", "source_sha256": "0ddf6eb5c981851b5be274e42b67906239d67dd8aa2d938e70eea7372f07c614", "target_language": "lua"}
-- cluster-ops.sh — portiert nach lua
-- Quelle: shell, OpenClaw@main:examples/cluster-ops.sh
-- Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

-- OpenClaw cluster operations — health check, restart, log tail

local socket = require("socket")
local http = require("socket.http")
local url = require("socket.url")

local NODES = os.getenv("OPENCLAW_NODES") or "localhost:8080 localhost:8081"
local TIMEOUT = 5

-- Split string into table
local function split(str, sep)
  local result = {}
  for part in string.gmatch(str, "([^"..sep.."]+)") do
    table.insert(result, part)
  end
  return result
end

-- Parse nodes from environment variable or default
local function parse_nodes(nodes_str)
  local nodes = {}
  for node in string.gmatch(nodes_str, "%S+") do
    table.insert(nodes, node)
  end
  return nodes
end

local NODE_LIST = parse_nodes(NODES)

local function usage()
  io.stderr:write("Usage: "..arg[0].." [health|restart|logs]\n")
  os.exit(1)
end

local function health()
  local ok = 0
  local fail = 0
  
  for _, node in ipairs(NODE_LIST) do
    local full_url = "http://"..node.."/health"
    local response = http.request{
      url = full_url,
      method = "GET",
      sink = function() return true end,  -- Discard response body
      timeout = TIMEOUT
    }
    
    if response then
      print("  OK    "..node)
      ok = ok + 1
    else
      print("  FAIL  "..node)
      fail = fail + 1
    end
  end
  
  print("--- "..ok.." OK / "..fail.." FAIL")
  return fail == 0
end

local function restart()
  for _, node in ipairs(NODE_LIST) do
    print("Restarting "..node.."...")
    local full_url = "http://"..node.."/admin/restart"
    local response = http.request{
      url = full_url,
      method = "POST",
      sink = function() return true end,  -- Discard response body
      timeout = TIMEOUT
    }
    
    if not response then
      print("  WARNING: "..node.." did not respond")
    end
  end
end

local function logs(node_arg)
  local node = node_arg or NODE_LIST[1]
  print("Streaming logs from "..node.." (Ctrl+C to stop)...")
  
  local full_url = "http://"..node.."/logs/stream"
  local response = http.request(full_url)
  
  if response then
    print(response)
  else
    print("Failed to stream logs from "..node)
  end
end

-- Main execution
local command = arg[1] or "health"

if command == "health" then
  local success = health()
  if not success then
    os.exit(1)
  end
elseif command == "restart" then
  restart()
elseif command == "logs" then
  logs(arg[2])
else
  usage()
end
