#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "7d24da82ae901ee3c2a9a19b37fa459823ee7ea33d5adaaca6ad483755dea8c1", "source_sha256": "38476e9a299fa7e2f81820028a4b70ddb0e2fc16410a97cd30c4d688dca56843", "target_language": "lua"}
-- claude-cli.js — portiert nach lua
-- Quelle: javascript, OpenClaw@gateway2:tools/claude-cli.js
-- Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

-- claude-cli.lua - Command-line interface for Claude AI agent
--
-- Usage:
--   lua claude-cli.lua "Your question here"
--   echo "Your question" | lua claude-cli.lua
--   lua claude-cli.lua --file prompt.txt
--
-- Environment:
--   ANTHROPIC_API_KEY - Required API key
--   CLAUDE_MODEL      - Optional model (default: claude-haiku-4-5)

local http = require("socket.http")
local ltn12 = require("ltn12")
local json = require("cjson")
local io = io
local os = os
local string = string
local table = table

local MODEL = os.getenv("CLAUDE_MODEL") or "claude-haiku-4-5"

local function print_error(...)
  io.stderr:write(string.format(...))
  io.stderr:write("\n")
end

local function read_stdin()
  local chunks = {}
  local line
  repeat
    line = io.stdin:read("*l")
    if line then
      table.insert(chunks, line)
    end
  until not line
  return table.concat(chunks, "\n")
end

local function read_file(path)
  local file, err = io.open(path, "r")
  if not file then
    print_error("Error: Cannot open file '%s': %s", path, err)
    os.exit(1)
  end
  local content = file:read("*a")
  file:close()
  return content
end

-- Check API key
local api_key = os.getenv("ANTHROPIC_API_KEY")
if not api_key then
  print_error("Error: ANTHROPIC_API_KEY environment variable is required")
  os.exit(1)
end

-- Parse arguments
local args = {}
for i = 1, #arg do
  table.insert(args, arg[i])
end

local prompt = ""
local i = 1
while i <= #args do
  if args[i] == "--file" or args[i] == "-f" then
    i = i + 1
    if i > #args then
      print_error("Error: No file specified")
      os.exit(1)
    end
    prompt = read_file(args[i])
  else
    prompt = prompt .. (prompt == "" and "" or " ") .. args[i]
  end
  i = i + 1
end

-- Read from stdin if no prompt provided and stdin is not a TTY
if prompt == "" then
  local ok, isatty = pcall(function()
    return io.type(io.stdin) == "file" and io.stdin:seek("cur", 0) ~= nil
  end)
  if not ok or not isatty then
    prompt = read_stdin()
  end
end

if not prompt or prompt:match("^%s*$") then
  print_error("Error: No prompt provided")
  print_error("Usage: claude-cli \"your question\"")
  os.exit(1)
end

-- Prepare request
local url = "https://api.anthropic.com/v1/messages"
local headers = {
  ["Content-Type"] = "application/json",
  ["X-Api-Key"] = api_key,
  ["Anthropic-Version"] = "2023-06-01",
  ["Anthropic-Beta"] = "messages-2023-12-15"
}

local body = {
  model = MODEL,
  max_tokens = 4096,
  messages = {
    { role = "user", content = prompt }
  }
}

local body_str = json.encode(body)

-- Send request
local response_body = {}
local res, code, headers, status = http.request{
  url = url,
  method = "POST",
  headers = headers,
  source = ltn12.source.string(body_str),
  sink = ltn12.sink.table(response_body)
}

if not res then
  print_error("Error: HTTP request failed: %s", code or "unknown")
  os.exit(1)
end

if code ~= 200 and code ~= 201 then
  print_error("Error: API request failed with status %d: %s", code, status or "unknown")
  os.exit(1)
end

-- Parse response
local response_str = table.concat(response_body)
local response_data, err = json.decode(response_str)
if not response_data then
  print_error("Error: Failed to parse JSON response: %s", err or "unknown")
  os.exit(1)
end

-- Extract and print response text
local texts = {}
for _, content in ipairs(response_data.content or {}) do
  if content.type == "text" then
    table.insert(texts, content.text)
  end
end

if #texts == 0 then
  print_error("Error: No text content in response")
  os.exit(1)
end

print(table.concat(texts, "\n"))
