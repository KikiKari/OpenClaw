#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "b8d91cbb4ccd458b26412e0a1a0caaf5bbfe1a75b70d9b6407cbbd16d5f652a6", "source_sha256": "a14498ce13cd2173723c59f53c62b8fee2daa9a666a53d60c43897e117dd9cf8", "target_language": "lua"}
-- claude-cli.js — portiert nach lua
-- Quelle: javascript, OpenClaw@gateway1:network/claude-cli.js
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
--   CLAUDE_MODEL      - Optional model (default: claude-fable-5)

local http = require("socket.http")
local ltn12 = require("ltn12")
local json = require("cjson")
local io = io
local os = os
local string = string
local table = table

local MODEL = os.getenv("CLAUDE_MODEL") or "claude-fable-5"

local function print_error(...)
  io.stderr:write(string.format(...))
  io.stderr:write("\n")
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

local function send_request(api_key, model, prompt)
  local url = "https://api.anthropic.com/v1/messages"
  local headers = {
    ["Content-Type"] = "application/json",
    ["X-Api-Key"] = api_key,
    ["Anthropic-Version"] = "2023-06-01",
    ["Anthropic-Beta"] = "messages-2023-12-15"
  }
  local body = json.encode({
    model = model,
    max_tokens = 4096,
    messages = {
      { role = "user", content = prompt }
    }
  })

  local response_body = {}
  local res, code, headers, status = http.request{
    url = url,
    method = "POST",
    headers = headers,
    source = ltn12.source.string(body),
    sink = ltn12.sink.table(response_body)
  }

  if not res then
    print_error("Error: HTTP request failed: %s", code)
    os.exit(1)
  end

  if code ~= 200 then
    local err_msg = "HTTP " .. code
    if response_body[1] then
      local parsed = json.decode(response_body[1])
      if parsed and parsed.error and parsed.error.message then
        err_msg = parsed.error.message
      end
    end
    print_error("Error: API request failed: %s", err_msg)
    os.exit(1)
  end

  local response = json.decode(table.concat(response_body))
  local texts = {}
  for _, content in ipairs(response.content or {}) do
    if content.type == "text" then
      table.insert(texts, content.text)
    end
  end
  return table.concat(texts, "\n")
end

-- Main function
local args = {...}

-- Check API key
local api_key = os.getenv("ANTHROPIC_API_KEY")
if not api_key then
  print_error("Error: ANTHROPIC_API_KEY environment variable is required")
  os.exit(1)
end

-- Parse arguments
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
    prompt = table.concat(args, " ")
    break
  end
  i = i + 1
end

-- Read from stdin if no prompt provided and stdin is not a TTY
if prompt == "" then
  local is_tty = io.stdin:isatty()
  if not is_tty then
    prompt = read_stdin()
  end
end

-- Validate prompt
if not prompt or prompt:match("^%s*$") then
  print_error("Error: No prompt provided")
  print_error('Usage: claude-cli "your question"')
  os.exit(1)
end

-- Send request and print response
local response_text = send_request(api_key, MODEL, prompt)
print(response_text)
