#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "f46409d94ff57fd3fdb2afc1219080d266f5443a0c7254c5a3037ab431a8dac0", "source_sha256": "8f3bcfeb907857210afe8682d8b39371aa2b135cef0d4ae2ff8cc04bbf3eef79", "target_language": "lua"}
-- translation_worker.py — portiert nach lua
-- Quelle: python, workspace@local:abstraction-manager/development/translation_worker.py
-- Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

--[[Experimental JSON/stdin translation worker; not the historical runner.

The launcher must execute this process on the authorized node. --node is an
operator configuration check, not cryptographic proof of execution location.
]]
local json = require("cjson")
local http = require("socket.http")
local ltn12 = require("ltn12")
local url = require("socket.url")

local API_URL = "https://openrouter.ai/api/v1/chat/completions"
local MODELS = {
    "qwen/qwen3-coder", "deepseek/deepseek-chat-v3.1", "z-ai/glm-4.6",
    "mistralai/codestral-2508", "qwen/qwen-2.5-coder-32b-instruct",
}
local ATTEMPTS = 3
local MODEL_TIMEOUT = 240
local MAX_REQUEST_BYTES = 1024 * 1024
local MAX_RESPONSE_BYTES = 1024 * 1024

local IDENTITY = {"id", "source_name", "source_language", "target_description"}
local INPUTS = {"system_prompt", "source_text"}

local function validate_job(job)
    if type(job) ~= "table" then return false end
    for _, k in ipairs(IDENTITY) do
        if type(job[k]) ~= "string" or job[k]:match("^%s*$") then return false end
    end
    for _, k in ipairs(INPUTS) do
        if type(job[k]) ~= "string" or job[k]:match("^%s*$") then return false end
    end
    return true
end

local function translate(job, node, api_key)
    if not validate_job(job) then
        error("invalid job")
    end
    if job.selected_node ~= node then
        error("job does not match configured node")
    end
    if not api_key or api_key:match("^%s*$") then
        error("OPENROUTER_API_KEY is missing")
    end
    local hint = job.markup_hint or ""
    if type(hint) ~= "string" then
        error("invalid markup hint")
    end
    local prompt = string.format("Portiere die folgende Datei %s von %s nach %s.\n", 
                                job.source_name, job.source_language, job.target_description)
    if hint ~= "" then
        prompt = prompt .. hint .. "\n"
    end
    prompt = prompt .. string.format("\n----- Beginn %s -----\n%s\n----- Ende %s -----", 
                                     job.source_name, job.source_text, job.source_name)
    
    local settings = job.model_settings
    local models, attempts, model_timeout
    if settings == nil then
        local override = os.getenv("ABSTRACTIONS_MODELL")
        models = override and {override} or MODELS
        attempts = ATTEMPTS
        model_timeout = MODEL_TIMEOUT
    else
        if type(settings) ~= "table" then
            error("invalid model settings")
        end
        models = settings.models
        attempts = settings.attempts
        model_timeout = settings.timeout_seconds
        
        if type(models) ~= "table" or #models == 0 or #models > 10 then
            error("invalid model settings")
        end
        for _, model in ipairs(models) do
            if type(model) ~= "string" or model:match("^%s*$") then
                error("invalid model settings")
            end
        end
        if type(attempts) ~= "number" or attempts < 1 or attempts > 3 then
            error("invalid model settings")
        end
        if type(model_timeout) ~= "number" or model_timeout < 1 or model_timeout > MODEL_TIMEOUT then
            error("invalid model settings")
        end
    end
    
    for _, model in ipairs(models) do
        for attempt = 1, attempts do
            local payload = {
                model = model,
                messages = {
                    {role = "system", content = job.system_prompt},
                    {role = "user", content = prompt}
                },
                temperature = 0.1,
                max_tokens = 8000
            }
            
            local post_data = json.encode(payload)
            local response_body = {}
            
            local _, status, headers, status_line = http.request{
                url = API_URL,
                method = "POST",
                headers = {
                    ["Authorization"] = "Bearer " .. api_key:gsub("^%s+", ""):gsub("%s+$", ""),
                    ["Content-Type"] = "application/json",
                    ["Content-Length"] = #post_data,
                    ["HTTP-Referer"] = "https://github.com/KikiKari/Projects",
                    ["X-Title"] = "Abstractions Manager"
                },
                source = ltn12.source.string(post_data),
                sink = ltn12.sink.table(response_body),
                timeout = model_timeout
            }
            
            if status == 200 then
                local raw = table.concat(response_body)
                if #raw > MAX_RESPONSE_BYTES then
                    error("model response exceeds limit")
                end
                
                local success, result = pcall(json.decode, raw)
                if not success then
                    error("invalid JSON response")
                end
                
                local choice = result.choices[1]
                if not choice then
                    error("no choices in response")
                end
                
                local code = choice.message.content
                if choice.finish_reason ~= "stop" or type(code) ~= "string" or not code:match("%S") then
                    error("model response incomplete")
                end
                
                local response = {status = "ok", code = code}
                for _, key in ipairs(IDENTITY) do
                    response[key] = job[key]
                end
                return response
            elseif status == 400 or status == 401 or status == 402 or status == 404 then
                break
            end
            
            if attempt < attempts then
                local sleep_time = math.min(2^attempt, 20)
                os.execute("sleep " .. sleep_time)
            end
        end
    end
    
    error("no model returned a complete response")
end

local function main()
    local node = nil
    for i = 1, #arg do
        if arg[i] == "--node" and arg[i+1] then
            node = arg[i+1]
            break
        end
    end
    
    if not node then
        io.stderr:write("missing --node argument\n")
        return 1
    end
    
    local success, err = pcall(function()
        local input_data = {}
        local input_chunk = io.stdin:read(MAX_REQUEST_BYTES + 1)
        while input_chunk do
            table.insert(input_data, input_chunk)
            input_chunk = io.stdin:read(MAX_REQUEST_BYTES + 1)
        end
        local raw = table.concat(input_data)
        
        if #raw > MAX_REQUEST_BYTES then
            error("request exceeds limit")
        end
        
        local job = json.decode(raw)
        local api_key = os.getenv("OPENROUTER_API_KEY") or ""
        local response = translate(job, node, api_key)
        local encoded = json.encode(response)
        
        if #encoded > MAX_RESPONSE_BYTES then
            error("response exceeds limit")
        end
        
        io.stdout:write(encoded .. "\n")
    end)
    
    if not success then
        io.stderr:write("translation worker failed\n")
        return 1
    end
    
    return 0
end

os.exit(main())
