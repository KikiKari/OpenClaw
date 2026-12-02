#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "b0eb51cd75f721cb91d8133c79f19032d956926bb5e11e0519d9e957ad11f0f8", "source_sha256": "e586d4db5d99e8557c494f921bc7b731de30fced80a0edf945027fc98bc1cea0", "target_language": "lua"}
-- batch_executor.py — portiert nach lua
-- Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_executor.py
-- Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

local hashlib = require("openssl.digest")
local json = require("cjson")

local batch_state = require("batch_state")
local dependabot_monitor = require("dependabot_monitor")
local github_actions_inbox = require("github_actions_inbox")

-- Release only after saving the outcome; retry cleanup without resubmitting.
local function release_terminal(run_id, run_attempt, record, transport)
    if record.status ~= "completed" and record.status ~= "failed" or record.released then
        return record
    end
    local job = record.job
    local success, response = pcall(function()
        return transport:_request(job.selected_node, {
            operation = "release",
            job_id = job.job_id,
            attempt_id = job.attempt_id
        }, job.selected_device_id)
    end)
    if not success then
        return record
    end
    if type(response) == "table" and response.status == "released" and
       response.job_id == job.job_id and response.attempt_id == job.attempt_id and
       response.selected_node == job.selected_node and response.target_language == job.target_language then
        batch_state.record_release(run_id, run_attempt, job.job_id, job.attempt_id)
        return batch_state.get_job(run_id, run_attempt, job.job_id)
    end
    return record
end

-- Submit once; after an uncertain result query the same node and attempt.
local function execute_or_resume(run_id, run_attempt, job, transport)
    -- Validate job structure
    local required = {"job_id", "attempt_id", "selected_node", "selected_device_id",
                      "target_language", "source_text", "source_sha256"}
    if type(job) ~= "table" then
        error("incomplete translation job")
    end
    
    for _, k in ipairs(required) do
        if type(job[k]) ~= "string" or job[k] == "" then
            error("incomplete translation job")
        end
    end
    
    -- Check target language support
    local supported = false
    for _, lang in ipairs(github_actions_inbox.LANGUAGES) do
        if lang == job.target_language then
            supported = true
            break
        end
    end
    if not supported then
        error("unsupported target language")
    end
    
    -- Verify source contract or hash
    if job.source_contract_version == 2 then
        local source_contract = require("source_contract")
        source_contract.verify(job)
    else
        local sha256 = hashlib.new("sha256")
        sha256:update(job.source_text)
        if sha256:final() ~= job.source_sha256 then
            error("source hash mismatch")
        end
    end
    
    -- Register and claim job
    batch_state.register_job(run_id, run_attempt, job)
    local claimed = batch_state.claim_job(run_id, run_attempt, job.job_id)
    local current = batch_state.get_job(run_id, run_attempt, job.job_id)
    
    if current.status == "completed" or current.status == "failed" then
        return release_terminal(run_id, run_attempt, current, transport)
    end
    
    local original = current.job
    local operation
    if claimed ~= nil then
        operation = {operation = "execute", job = original}
    else
        operation = {
            operation = "status",
            job_id = original.job_id,
            attempt_id = original.attempt_id
        }
    end
    
    -- Make request to transport
    local success, response = pcall(function()
        return transport:_request(original.selected_node, operation, original.selected_device_id)
    end)
    
    if not success then
        -- The execute request may already have reached the node. Never resend.
        if current.status ~= "unknown" then
            batch_state.record_outcome(run_id, run_attempt, job.job_id, original.attempt_id, "unknown")
        end
        return batch_state.get_job(run_id, run_attempt, job.job_id)
    end
    
    if type(response) ~= "table" or 
       response.job_id ~= original.job_id or 
       response.attempt_id ~= original.attempt_id or 
       response.selected_node ~= original.selected_node or 
       response.target_language ~= original.target_language then
        if current.status ~= "unknown" then
            batch_state.record_outcome(run_id, run_attempt, job.job_id, original.attempt_id, "unknown")
        end
        return batch_state.get_job(run_id, run_attempt, job.job_id)
    end
    
    -- Handle diagnostics contract issues
    if (response.status == "completed" or response.status == "failed") and
       not (type(response.reason) == "string" and response.reason:sub(1, 18) == "source_correction_") then
        local contract = response.diagnostic_contract
        if contract ~= "provider-errors-v2" then
            local state = ""
            if type(contract) == "string" and contract ~= "" then
                state = "worker_installed_diagnostics_mismatch"
            else
                state = "worker_loaded_diagnostics_unverified"
            end
            local monitor_success, _ = pcall(function()
                dependabot_monitor.health("gateway_worker_diagnostics", 
                                        string.format("%s/%s/%s", run_id, run_attempt, job.job_id), 
                                        state)
            end)
        end
    end
    
    -- Record outcome based on response
    if response.status == "completed" then
        batch_state.record_outcome(run_id, run_attempt, job.job_id, original.attempt_id,
                                 "completed", response.response)
    elseif response.status == "failed" or response.status == "unknown" then
        local allowed = {
            provider_multiple_failures = true, provider_billing = true, provider_authentication = true, 
            provider_permission = true, provider_rate_limit = true, provider_invalid_request = true, 
            provider_model_unavailable = true, provider_server_error = true, provider_timeout = true, 
            provider_transport = true, provider_invalid_response = true, provider_http_error = true,
            provider_response_too_large = true, provider_invalid_json = true, 
            provider_missing_fields = true, provider_incomplete_finish = true, provider_empty_content = true,
            worker_failed = true, worker_input_or_system = true, worker_invalid_response = true, 
            worker_spawn_error = true, worker_response_too_large = true, worker_exit_nonzero = true, 
            worker_invalid_job = true, worker_node_mismatch = true, worker_credential_missing = true, 
            worker_invalid_settings = true, provider_usage_limit = true,
            worker_installed_diagnostics_mismatch = true, worker_loaded_diagnostics_unverified = true,
            source_correction_unsupported = true, source_correction_source_hash_mismatch = true,
            source_correction_corrected_hash_mismatch = true, source_correction_rejected = true
        }
        
        local reason = response.reason
        if not reason or not allowed[reason] then
            reason = "worker_unclassified"
        end
        
        local monitor_success, _ = pcall(function()
            dependabot_monitor.health("gateway_worker", 
                                    string.format("%s/%s/%s", run_id, run_attempt, job.job_id), 
                                    reason)
        end)
        
        batch_state.record_outcome(run_id, run_attempt, job.job_id, original.attempt_id, response.status)
    end
    
    current = batch_state.get_job(run_id, run_attempt, job.job_id)
    return release_terminal(run_id, run_attempt, current, transport)
end

return {
    execute_or_resume = execute_or_resume
}
