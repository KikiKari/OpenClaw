#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "86d340b1e0ac2be39d672d95c6a1b083c7d462e5ab10b2ede48a5a6a2578f2dd", "source_sha256": "f33feebe4dabe04351b324235b781146d07d5be8d440981249c7bee83dc6d768", "target_language": "lua"}
-- batch_results.py — portiert nach lua
-- Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_results.py
-- Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

--- Versioned, run-bound result envelopes for the Projects runner.

local json = require("cjson")
local openssl = require("openssl")

local M = {}

-- Helper function to canonicalize data
local function canonical(value)
    local encoded = json.encode(value)
    -- Sort keys manually since Lua doesn't have built-in sorting for tables
    local t = {}
    for k, v in pairs(json.decode(encoded)) do
        table.insert(t, {key = k, value = v})
    end
    table.sort(t, function(a, b) return a.key < b.key end)
    
    local sorted_json = {}
    for _, pair in ipairs(t) do
        table.insert(sorted_json, string.format('"%s":%s', pair.key, json.encode(pair.value)))
    end
    
    return "{" .. table.concat(sorted_json, ",") .. "}"
end

-- Simulate validate_jobs from github_actions_inbox
local function validate_jobs(jobs, count)
    if #jobs ~= count then
        error("Job count mismatch")
    end
end

function M.build(manifest, records)
    --- Serialize terminal results; incomplete batches must stay pending.
    validate_jobs(manifest.jobs, manifest.count)
    if #records ~= #manifest.jobs then
        error("batch result count mismatch")
    end
    local outputs = {}
    for i, request in ipairs(manifest.jobs) do
        local record = records[i]
        if type(record) ~= "table" or (record.status ~= "completed" and record.status ~= "failed") then
            error("batch has unresolved jobs")
        end
        if record.released ~= true then
            error("batch has unconfirmed releases")
        end
        local job = record.job or {}
        if job.job_id ~= request.job_id or 
           job.source_sha256 ~= request.source_sha256 or 
           job.source_language ~= request.source_language or 
           job.target_language ~= request.target_language then
            error("result does not match request")
        end
        local entry = {
            job_id = request.job_id,
            source_sha256 = request.source_sha256,
            target_language = request.target_language,
            status = record.status
        }
        if record.status == "completed" then
            local result = record.result or {}
            local code = result.code
            if result.status ~= "ok" or type(code) ~= "string" or #code:match("^%s*$") or
               result.job_id ~= job.job_id or 
               result.target_language ~= job.target_language or 
               result.selected_node ~= job.selected_node then
                error("invalid node result")
            end
            entry.code = code
            entry.code_sha256 = openssl.digest.new("sha256"):final(code):hex()
            entry.selected_node = job.selected_node
            entry.attempt_id = job.attempt_id
        end
        table.insert(outputs, entry)
    end
    local value = {
        version = 1,
        run_id = manifest.run_id,
        run_attempt = manifest.run_attempt,
        workflow_sha = manifest.workflow_sha,
        results = outputs
    }
    return canonical(value)
end

function M.verify(data, manifest)
    --- Check run, job identity and content hashes before runner validation.
    if type(data) ~= "string" or #data > 100 * 1024 * 1024 then
        error("invalid result envelope size")
    end
    validate_jobs(manifest.jobs, manifest.count)
    local value = json.decode(data)
    if type(value) ~= "table" or 
       (value.version == nil or value.run_id == nil or value.run_attempt == nil or 
        value.workflow_sha == nil or value.results == nil) then
        error("invalid result envelope")
    end
    if value.version ~= 1 or 
       value.run_id ~= manifest.run_id or 
       value.run_attempt ~= manifest.run_attempt or 
       value.workflow_sha ~= manifest.workflow_sha then
        error("result run mismatch")
    end
    local results = value.results
    if type(results) ~= "table" or #results ~= #manifest.jobs then
        error("result count mismatch")
    end
    for i, expected in ipairs(manifest.jobs) do
        local actual = results[i]
        if type(actual) ~= "table" or 
           actual.job_id ~= expected.job_id or 
           actual.source_sha256 ~= expected.source_sha256 or 
           actual.target_language ~= expected.target_language then
            error("result identity mismatch")
        end
        if actual.status == "failed" then
            if not (actual.job_id and actual.source_sha256 and actual.target_language and actual.status and
                    actual.job_id ~= nil and actual.source_sha256 ~= nil and actual.target_language ~= nil and
                    #actual == 4) then
                error("invalid failed result")
            end
        elseif actual.status == "completed" then
            if not (actual.job_id and actual.source_sha256 and actual.target_language and actual.status and
                    actual.code and actual.code_sha256 and actual.selected_node and actual.attempt_id) then
                error("invalid completed result")
            end
            local code = actual.code
            if type(code) ~= "string" or #code:match("^%s*$") or
               openssl.digest.new("sha256"):final(code):hex() ~= actual.code_sha256 or
               type(actual.selected_node) ~= "string" or #actual.selected_node == 0 or
               type(actual.attempt_id) ~= "string" or #actual.attempt_id == 0 then
                error("invalid result content")
            end
        else
            error("nonterminal result")
        end
    end
    return value
end

return M
