#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "7450724b54d0f3fb617330bcd0cefaa0daf9e3393d28b592414a9cf55fb67f11", "source_sha256": "e843cb0fb721d8a2de8f646cc456a47b5220d369db6dfe06d65785cb0eb2f1a2", "target_language": "lua"}
-- actions_deadline_watchdog.py — portiert nach lua
-- Quelle: python, OpenClaw@gateway1:work/abstractions-observer/actions_deadline_watchdog.py
-- Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

--[[Cancel only over-age Projects abstraction runs, including queued runs.]]
local json = require("cjson")
local https = require("ssl.https")
local ltn12 = require("ltn12")
local socket = require("socket")

local BASE = 'https://api.github.com/repos/KikiKari/Projects/actions'
local WORKFLOW = 'abstraktionen.yml'
local MAX_AGE_SECONDS = 5 * 60 * 60
local ACTIVE = {'queued', 'in_progress', 'waiting', 'pending'}

local function request_json(url, token, method)
    method = method or 'GET'
    local headers = {
        ["Authorization"] = "Bearer " .. token,
        ["Accept"] = "application/vnd.github+json",
        ["User-Agent"] = "openclaw-actions-deadline-watchdog"
    }
    
    local body = ""
    if method == "POST" then
        body = "{}"
        headers["Content-Length"] = #body
    end
    
    local response_body = {}
    local res, code, response_headers, status = https.request{
        url = url,
        method = method,
        headers = headers,
        source = ltn12.source.string(body),
        sink = ltn12.sink.table(response_body),
        timeout = 20
    }
    
    if not res then
        error("HTTP request failed: " .. tostring(code))
    end
    
    local data_str = table.concat(response_body)
    if #data_str > 2000000 then
        error("response_too_large")
    end
    
    if data_str == "" then
        return {}
    end
    
    local success, data = pcall(json.decode, data_str)
    if not success then
        error("JSON decode failed")
    end
    
    return data
end

local function parse_datetime(date_str)
    -- Handle ISO format dates like "2023-01-01T12:00:00Z" or "2023-01-01T12:00:00+00:00"
    local pattern = "(%d+)-(%d+)-(%d+)T(%d+):(%d+):(%d+)([Z+-])(%d*):?(%d*)"
    local year, month, day, hour, min, sec, tz_sign, tz_hour, tz_min = date_str:match(pattern)
    
    if not year then return nil end
    
    local dt = {
        year = tonumber(year),
        month = tonumber(month),
        day = tonumber(day),
        hour = tonumber(hour),
        min = tonumber(min),
        sec = tonumber(sec)
    }
    
    -- Convert to UTC timestamp
    local timestamp = os.time(dt)
    
    -- Adjust for timezone
    if tz_sign == "+" then
        timestamp = timestamp - (tonumber(tz_hour) or 0) * 3600 - (tonumber(tz_min) or 0) * 60
    elseif tz_sign == "-" or tz_sign == "Z" then
        if tz_sign == "-" then
            timestamp = timestamp + (tonumber(tz_hour) or 0) * 3600 + (tonumber(tz_min) or 0) * 60
        end
    end
    
    return timestamp
end

local function poll(token, now_override, request_func)
    request_func = request_func or request_json
    
    if not token or token == "" then
        error("github_credential_missing")
    end
    
    local now = now_override or socket.gettime()
    local seen = {}
    local outcomes = {}
    
    for _, status in ipairs(ACTIVE) do
        for page = 1, 100 do
            local url = string.format("%s/workflows/%s/runs?status=%s&per_page=100&page=%d", BASE, WORKFLOW, status, page)
            local success, data = pcall(request_func, url, token)
            
            if not success then
                error("invalid_github_response")
            end
            
            local runs = data.workflow_runs
            if type(runs) ~= "table" then
                error("invalid_github_response")
            end
            
            for _, run in ipairs(runs) do
                local rid = run.id
                local created = run.created_at
                
                if type(rid) ~= "number" or type(created) ~= "string" or seen[rid] then
                    goto continue
                end
                
                seen[rid] = true
                
                local started = parse_datetime(created)
                if not started then
                    goto continue
                end
                
                local age = now - started
                if age < MAX_AGE_SECONDS then
                    if (status == "queued" or status == "waiting" or status == "pending") and age >= 3600 then
                        table.insert(outcomes, {rid, "workflow_queue_wait_long"})
                    end
                    
                    if status == "in_progress" then
                        local job_success, job_error = pcall(function()
                            for job_page = 1, 100 do
                                local job_url = string.format("%s/runs/%d/jobs?per_page=100&page=%d", BASE, rid, job_page)
                                local response = request_func(job_url, token)
                                local jobs = response.jobs
                                
                                if type(jobs) ~= "table" then
                                    error("invalid_github_response")
                                end
                                
                                for _, job in ipairs(jobs) do
                                    local steps = job.steps or {}
                                    for _, step in ipairs(steps) do
                                        if step.status == "in_progress" and step.started_at then
                                            local when = parse_datetime(step.started_at)
                                            if when and (now - when) >= 1800 then
                                                if step.name == "Gateway-Auftrag vorbereiten" then
                                                    table.insert(outcomes, {rid, "workflow_source_preparation_slow"})
                                                elseif step.name == "Ergebnis empfangen und pruefen" then
                                                    table.insert(outcomes, {rid, "workflow_gateway_result_wait_long"})
                                                end
                                            end
                                        end
                                    end
                                    
                                    if #jobs < 100 then
                                        break
                                    end
                                end
                            end
                        end)
                        
                        if not job_success then
                            table.insert(outcomes, {rid, "watchdog_job_inspection_unavailable"})
                        end
                    end
                    
                    goto continue
                end
                
                -- Cancel the run
                local cancel_success, cancel_error = pcall(function()
                    request_func(string.format("%s/runs/%d/cancel", BASE, rid), token, "POST")
                end)
                
                if cancel_success then
                    local outcome_status = "workflow_run_age_exceeded"
                    if status ~= "in_progress" then
                        outcome_status = "workflow_queue_delay_exceeded"
                    end
                    table.insert(outcomes, {rid, outcome_status})
                else
                    local error_msg = tostring(cancel_error)
                    if error_msg:find("HTTP 409") then
                        table.insert(outcomes, {rid, "already_terminal"})
                    else
                        table.insert(outcomes, {rid, "cancel_failed"})
                    end
                end
                
                ::continue::
            end
            
            if #runs < 100 then
                break
            end
        end
    end
    
    return outcomes
end

local function main()
    local token = os.getenv("GITHUB_TOKEN") or os.getenv("GH_TOKEN") or os.getenv("GH_ACCESS_TOKEN") or ""
    
    local success, result = pcall(function()
        local outcomes = poll(token)
        
        -- Print outcomes (simulating LOG.warning)
        for _, outcome in ipairs(outcomes) do
            print(string.format("run=%d status=%s", outcome[1], outcome[2]))
        end
        
        -- Try to wake up batch (simulating wake function call)
        print("batch_wakeup=not_implemented")
        
        return outcomes
    end)
    
    if not success then
        local error_msg = tostring(result)
        local state = "watchdog_unavailable"
        
        if error_msg:find("github_credential_missing") then
            state = "watchdog_github_auth_unavailable"
        elseif error_msg:find("invalid_github_response") then
            state = "watchdog_github_response_invalid"
        elseif error_msg:find("pagination_limit") then
            state = "watchdog_pagination_incomplete"
        end
        
        print(string.format("watchdog_failed state=%s type=%s", state, type(result).__name or "unknown"))
        return 1
    end
    
    return 0
end

-- Execute main function
os.exit(main())
