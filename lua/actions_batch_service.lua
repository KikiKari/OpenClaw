#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "75d0b8da223b23e7f1e22d89746a19acc30d1c0173888ef2e0f52a0cb379a0a7", "source_sha256": "8f8a6b0dbd6de6cd3061742d10bee7ff634605d694ceb987db9352d7c390268f", "target_language": "lua"}
-- actions_batch_service.py — portiert nach lua
-- Quelle: python, OpenClaw@gateway1:work/abstractions-observer/actions_batch_service.py
-- Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

--[[Gateway-side handling of authenticated Projects Actions batches.]]
local json = require("cjson")
local openssl = require("openssl")

local batch_coordinator = require("batch_coordinator")
local batch_results = require("batch_results")
local github_result_outbox = require("github_result_outbox")
local secure_result_channel = require("secure_result_channel")

local SCRIPTS = "/home/openclaw/.openclaw/workspace/skills/script-abstractions-manager/scripts"
local SIGNING_KEY = "/home/openclaw/.ssh/id_ed25519_openclaw_admin"

local function request_identity(manifest)
    -- artifact_id is assigned by GitHub after the runner wrote request.json.
    local request = {}
    for key, value in pairs(manifest) do
        if key ~= "artifact_id" then
            request[key] = value
        end
    end
    
    local encoded = json.encode(request)
    local sorted_keys = {}
    for k in pairs(request) do
        table.insert(sorted_keys, k)
    end
    table.sort(sorted_keys)
    
    local sorted_request = {}
    for _, k in ipairs(sorted_keys) do
        sorted_request[k] = request[k]
    end
    
    local encoded = json.encode(sorted_request)
    local sha256 = openssl.digest.new("sha256")
    sha256:update(encoded)
    local hash = sha256:final()
    
    return {
        run_id = manifest.run_id,
        run_attempt = manifest.run_attempt,
        workflow_sha = manifest.workflow_sha,
        request_sha256 = hash
    }
end

local function gateway_transport()
    package.path = SCRIPTS .. "/?.lua;" .. package.path
    local gateway_transport_module = require("gateway_transport")
    local token = gateway_transport_module.gateway_token()
    local url = os.getenv("ABSTRACTIONS_GATEWAY_URL") or "http://127.0.0.1:18789/plugins/abstractions-transport"
    return gateway_transport_module.GatewayTransport({}, function() end, url, token)
end

local function tick(manifest, token, opts)
    opts = opts or {}
    local transport = opts.transport
    local signing_key = opts.signing_key or SIGNING_KEY
    local deliver = opts.deliver or github_result_outbox.deliver
    
    -- Advance a verified v2 batch; retry an already persisted result first.
    if not manifest.runner_public_key then
        error("request lacks authenticated-result public key")
    end
    
    local run_id, attempt = manifest.run_id, manifest.run_attempt
    if github_result_outbox.queued(run_id, attempt) then
        return deliver(run_id, attempt, token) and "delivered" or "delivery_pending"
    end
    
    local f = io.open(signing_key, "r")
    if not f then
        error("gateway signing key unavailable")
    end
    f:close()
    
    local records = batch_coordinator.process(manifest, token, transport or gateway_transport())
    
    for _, record in ipairs(records) do
        if record.status ~= "completed" and record.status ~= "failed" then
            return "running"
        end
    end
    
    for _, record in ipairs(records) do
        if not record.released then
            return "cleanup_pending"
        end
    end
    
    local payload = batch_results.build(manifest, records)
    local envelope = secure_result_channel.seal(
        payload,
        manifest.runner_public_key,
        request_identity(manifest),
        signing_key
    )
    
    github_result_outbox.put(run_id, attempt, manifest.workflow_sha, envelope)
    return deliver(run_id, attempt, token) and "delivered" or "delivery_pending"
end

return {
    request_identity = request_identity,
    gateway_transport = gateway_transport,
    tick = tick
}
