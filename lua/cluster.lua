#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "1e1f7bd06637d374a3beb111bffe43db6a1b78e161a739c3b584b300a1b46d33", "source_sha256": "d273395243fc246e0a80abc9279dec1092f823c3ce3d8e63970024565a7391a2", "target_language": "lua"}
-- cluster.py — portiert nach lua
-- Quelle: python, OpenClaw@main:openclaw/cluster.py
-- Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

local copas = require("copas")

-- GatewayClient class (assuming it's available or needs to be implemented)
-- For this translation, we'll assume GatewayClient has the methods:
-- GatewayClient:new(url), client:health(), client:send(payload), client.url

local ClusterManager = {}
ClusterManager.__index = ClusterManager

function ClusterManager:new(nodes)
    local obj = {
        nodes = {}
    }
    setmetatable(obj, ClusterManager)
    
    for _, node_url in ipairs(nodes) do
        table.insert(obj.nodes, GatewayClient:new(node_url))
    end
    
    return obj
end

function ClusterManager:health_check()
    local results = {}
    
    -- Using copas for cooperative threading
    local threads = {}
    
    for _, client in ipairs(self.nodes) do
        local thread = copas.addthread(function()
            local success, err = pcall(function()
                client:health()
                return {url = client.url, status = "ok"}
            end)
            
            if not success then
                return {url = client.url, status = "error", error = tostring(err)}
            else
                return success
            end
        end)
        table.insert(threads, thread)
    end
    
    -- Collect results
    for _, thread in ipairs(threads) do
        table.insert(results, copas.waitfor(thread))
    end
    
    return results
end

function ClusterManager:broadcast(payload)
    local results = {}
    
    for _, node in ipairs(self.nodes) do
        table.insert(results, node:send(payload))
    end
    
    return results
end

return ClusterManager
