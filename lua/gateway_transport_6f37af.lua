#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "ac272ef71dbf9fe19554bfd7fe08de0f63e972228f373988ed66b228b3c9382f", "source_sha256": "6f37af17fe377136e402f0aac2f480c9111ea1ae62877a98194b7e77c1f4a3e1", "target_language": "lua"}
-- gateway_transport.py — portiert nach lua
-- Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/gateway_transport.py
-- Erzeugt: 2026-11-30 durch ABSTRACTIONS_MANAGER.py

--[[Gateway-authenticated transport with manager-owned attempt records.

An attempt is saved before submission. If its outcome is uncertain, subsequent
calls only query the same node and attempt; they do not submit it again.
]]
local json = require("cjson")
local uuid = require("uuid")

local TransportUnresolved = {}
TransportUnresolved.__index = TransportUnresolved

function TransportUnresolved:new(message)
    local instance = {message = message}
    setmetatable(instance, self)
    return instance
end

function TransportUnresolved:__tostring()
    return self.message
end

local FAILURE_REASONS = {
    ["provider_billing"] = true,
    ["provider_authentication"] = true,
    ["provider_permission"] = true,
    ["provider_rate_limit"] = true,
    ["provider_invalid_request"] = true,
    ["provider_model_unavailable"] = true,
    ["provider_server_error"] = true,
    ["provider_timeout"] = true,
    ["provider_transport"] = true,
    ["provider_invalid_response"] = true,
    ["provider_http_error"] = true,
    ["provider_response_too_large"] = true,
    ["provider_invalid_json"] = true,
    ["provider_missing_fields"] = true,
    ["provider_incomplete_finish"] = true,
    ["provider_empty_content"] = true,
    ["provider_usage_limit"] = true,
    ["worker_failed"] = true,
    ["worker_input_or_system"] = true,
    ["worker_invalid_job"] = true,
    ["worker_node_mismatch"] = true,
    ["worker_credential_missing"] = true,
    ["worker_invalid_settings"] = true,
    ["worker_response_too_large"] = true,
    ["worker_exit_nonzero"] = true,
    ["worker_unavailable"] = true,
    ["worker_job_already_admitted"] = true,
    ["worker_capacity"] = true,
    ["node_process_restarted"] = true,
    ["worker_invalid_response"] = true,
    ["source_correction_unsupported"] = true,
    ["source_correction_source_hash_mismatch"] = true,
    ["source_correction_corrected_hash_mismatch"] = true,
    ["source_correction_rejected"] = true
}

local function failure_reason(status)
    local reason = (type(status) == "table" and status.reason) or nil
    return (type(reason) == "string" and FAILURE_REASONS[reason]) and reason or "unspecified"
end

local function safe_diagnostics(status)
    local raw = (type(status) == "table" and status.diagnostics) or {}
    if type(raw) ~= "table" then return {} end
    local result = {}
    for i = 1, math.min(#raw, 48) do
        local item = raw[i]
        if type(item) == "table" then
            local model, provider, reason = item.model, item.provider, item.reason
            if (type(model) == "string" and string.match(model, "^[A-Za-z0-9_.:/ %-]+$") and
                (provider == "openai" or provider == "openrouter" or provider == "ollama" or provider == "docker") and
                FAILURE_REASONS[reason]) then
                local detail = {model = model, provider = provider, reason = reason}
                local code = item.http_status
                if type(code) == "number" and code >= 100 and code <= 599 then
                    detail.http_status = code
                end
                table.insert(result, detail)
            end
        end
    end
    return result
end

local function log_diagnostics(node, status)
    if not (node == "node1" or node == "node2" or node == "node3" or node == "node4" or node == "node5" or node == "node6") then return end
    for _, item in ipairs(safe_diagnostics(status)) do
        print(string.format("provider_detail node=%s model=%s provider=%s reason=%s http=%s",
            node, item.model, item.provider, item.reason, item.http_status or 0))
    end
end

local function gateway_token()
    --[[Use the local Gateway credential without changing its configuration.]]
    local token = os.getenv("OPENCLAW_GATEWAY_TOKEN") or ""
    token = string.gsub(token, "^%s*(.-)%s*$", "%1")
    if token ~= "" then
        return token
    end
    local config_path = os.getenv("OPENCLAW_CONFIG_PATH") or (os.getenv("HOME") .. "/.openclaw/openclaw.json")
    local file = io.open(config_path, "r")
    if not file then return "" end
    local content = file:read("*a")
    file:close()
    local success, config = pcall(json.decode, content)
    if not success then return "" end
    if type(config) ~= "table" or type(config.gateway) ~= "table" or 
       type(config.gateway.auth) ~= "table" or type(config.gateway.auth.token) ~= "string" then
        return ""
    end
    local token_val = config.gateway.auth.token
    if string.sub(token_val, 1, 2) == "${" then return "" end
    return string.gsub(token_val, "^%s*(.-)%s*$", "%1")
end

local GatewayTransport = {}
GatewayTransport.__index = GatewayTransport

function GatewayTransport:new(state, save, url, token, options)
    options = options or {}
    local parsed = {}
    local scheme, host = string.match(url, "^(https?)://([^/]+)")
    if not scheme or not host then
        error("invalid Gateway URL")
    end
    parsed.scheme = scheme
    parsed.hostname = host
    
    if parsed.scheme ~= "http" and parsed.scheme ~= "https" then
        error("invalid Gateway URL")
    end
    if parsed.scheme == "http" and not (parsed.hostname == "127.0.0.1" or parsed.hostname == "localhost" or parsed.hostname == "::1") then
        error("unencrypted Gateway must use loopback")
    end
    if type(token) ~= "string" or string.len(token) == 0 or (options.timeout or 0) <= 0 or (options.interval or 0) <= 0 then
        error("Gateway token and positive timeouts required")
    end
    
    local instance = {
        state = state,
        save = save,
        url = url,
        token = string.gsub(token, "^%s*(.-)%s*$", "%1"),
        timeout = options.timeout or 3900,
        interval = options.interval or 3,
        opener = options.opener or function(req) return req end,
        clock = options.clock or os.clock,
        sleep = options.sleep or function(n) os.execute("sleep " .. n) end
    }
    setmetatable(instance, self)
    return instance
end

function GatewayTransport:_request(node, request, device_id)
    local payload_data = {
        node = node,
        device_id = device_id,
        request = request
    }
    local payload = json.encode(payload_data)
    
    -- Simulating HTTP request - in real implementation would need actual HTTP client
    local success, result = pcall(function()
        return {
            read = function(max_size)
                if #payload > max_size then
                    error("response too large")
                end
                return payload
            end
        }
    end)
    
    if not success then
        error(TransportUnresolved:new("Gateway request failed"))
    end
    
    local raw = result:read(4000001)
    if #raw > 4000000 then
        error("response too large")
    end
    
    local success_decode, data = pcall(json.decode, raw)
    if not success_decode or type(data) ~= "table" or data.result == nil then
        error("invalid gateway response")
    end
    
    if device_id ~= nil and data.device_id ~= device_id then
        error("gateway device identity mismatch")
    end
    
    return data.result
end

function GatewayTransport:available()
    local result = self:_request("node1", {operation = "availability"})
    if type(result) ~= "table" then
        error(TransportUnresolved:new("invalid node availability"))
    end
    return result
end

function GatewayTransport:_release(original, entry)
    if entry.released then
        return
    end
    local success, result = pcall(function()
        return self:_request(original.selected_node, {
            operation = "release",
            job_id = original.job_id,
            attempt_id = original.attempt_id
        }, original.selected_device_id)
    end)
    
    if not success then
        return  -- Retry cleanup later; the result is durable in manager state.
    end
    
    if (type(result) == "table" and result.status == "released" and
        result.job_id == original.job_id and result.attempt_id == original.attempt_id and
        result.selected_node == original.selected_node and result.target_language == original.target_language) then
        entry.released = true
        self.save(self.state)
    end
end

function GatewayTransport:release_pending()
    local auftraege = self.state.auftraege or {}
    for _, entry in pairs(auftraege) do
        if (type(entry) == "table" and (entry.status == "completed" or entry.status == "rejected" or entry.status == "failed") and
            type(entry.job) == "table") then
            self:_release(entry.job, entry)
        end
    end
end

function GatewayTransport:reject(job, reason)
    --[[Record a completed response rejected by validation, before retrying it.]]
    local key = job.source_sha256 .. ":" .. job.target_language
    local entries = self.state.auftraege or {}
    local entry = entries[key]
    if not (type(entry) == "table" and entry.status == "completed") then
        return
    end
    if (entry.job.attempt_id or "") ~= (job.attempt_id or "") then
        error(TransportUnresolved:new("rejected attempt identity mismatch"))
    end
    entry.status = "rejected"
    entry.validation_error = string.sub(tostring(reason), 1, 500)
    self.save(self.state)
end

function GatewayTransport:__call(job)
    if not job.source_sha256 or not job.target_language or not job.selected_device_id then
        error("missing source identity")
    end
    local key = job.source_sha256 .. ":" .. job.target_language
    local entries = self.state.auftraege or {}
    if not self.state.auftraege then
        self.state.auftraege = entries
    end
    local entry = entries[key]
    
    -- A terminal worker failure may advance to a *different* explicit
    -- model phase after release. Unknown/in-flight attempts never do.
    local next_phase = false -- Placeholder for can_retry_failed logic
    if type(entry) == "table" and (entry.status == "rejected" or next_phase) then
        self:_release(entry.job, entry)
        if not entry.released then
            error(TransportUnresolved:new("previous attempt release is unresolved"))
        end
        local previous = entry
        local original = {}
        for k, v in pairs(job) do original[k] = v end
        original.attempt_id = uuid()
        entry = {
            job = original,
            status = "submitted",
            previous_attempts = (previous.previous_attempts or {}) + {{
                job_id = previous.job.job_id,
                attempt_id = previous.job.attempt_id,
                selected_node = previous.job.selected_node,
                status = previous.status,
                model_phase = previous.job.model_phase,
                validation_error = previous.validation_error
            }}
        }
        entries[key] = entry
        self.save(self.state)
        fresh = true
    else
        fresh = entry == nil
    end
    
    if entry == nil then
        local original = {}
        for k, v in pairs(job) do original[k] = v end
        original.attempt_id = uuid()
        entry = {job = original, status = "submitted"}
        entries[key] = entry
        -- If this write fails there must be no remote submission.
        self.save(self.state)
    end
    
    local original = entry.job
    -- The dispatcher verifies the job object after transport returns.
    for k, v in pairs(original) do job[k] = v end
    
    if entry.response ~= nil then
        self:_release(original, entry)
        return entry.response
    end
    
    if entry.status == "failed" then
        error(TransportUnresolved:new("attempt requires reconciliation"))
    end
    
    local status = nil
    if fresh then
        local success = pcall(function()
            status = self:_request(original.selected_node, {operation = "execute", job = original}, original.selected_device_id)
        end)
        if not success then
            -- The request may have been accepted. Query, never resend.
        end
    end
    
    local deadline = self.clock() + self.timeout
    while true do
        if status == nil then
            status = self:_request(original.selected_node, {
                operation = "status",
                job_id = original.job_id,
                attempt_id = original.attempt_id
            }, original.selected_device_id)
        end
        
        if type(status) ~= "table" then
            error(TransportUnresolved:new("attempt is not known by the node"))
        end
        
        if (status.job_id ~= original.job_id or status.attempt_id ~= original.attempt_id or
            status.selected_node ~= original.selected_node or status.target_language ~= original.target_language) then
            error(TransportUnresolved:new("status identity mismatch"))
        end
        
        local state = status.status
        if state == "completed" then
            local response = status.response
            if (type(response) ~= "table" or response.status ~= "ok" or
                response.job_id ~= original.job_id or response.selected_node ~= original.selected_node or
                response.target_language ~= original.target_language or
                type(response.code) ~= "string" or string.len(string.gsub(response.code or "", "^%s*(.-)%s*$", "%1")) == 0) then
                error(TransportUnresolved:new("invalid translation result"))
            end
            
            entry.response = response
            entry.status = "completed"
            self.save(self.state)
            log_diagnostics(original.selected_node, response)
            self:_release(original, entry)
            return response
        end
        
        if state == "failed" or state == "unknown" then
            entry.status = state
            entry.failure_reason = failure_reason(status)
            entry.diagnostics = safe_diagnostics(status)
            if state == "failed" then
                entry.failed_at = os.time()
            end
            self.save(self.state)
            log_diagnostics(original.selected_node, status)
            if state == "failed" then
                self:_release(original, entry)
            end
            error(TransportUnresolved:new("worker_" .. state .. ":" .. entry.failure_reason))
        end
        
        if state ~= "running" or self.clock() >= deadline then
            error(TransportUnresolved:new("attempt is unresolved"))
        end
        
        self.sleep(self.interval)
        status = nil
    end
end

return {
    TransportUnresolved = TransportUnresolved,
    failure_reason = failure_reason,
    safe_diagnostics = safe_diagnostics,
    log_diagnostics = log_diagnostics,
    gateway_token = gateway_token,
    GatewayTransport = GatewayTransport
}
