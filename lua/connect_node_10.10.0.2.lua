#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "95de05231a949c95eb1da699f9f7244b4aa5519c8a17a27f1ddaf6c78d69fc7b", "source_sha256": "e589b5d8038f1915b0343d851d46c3e8dd8f5dfd5bb79278bb77856f990260ec", "target_language": "lua"}
-- connect_node_10.10.0.2.sh — portiert nach lua
-- Quelle: shell, OpenClaw@gateway1:network/connect_node_10.10.0.2.sh
-- auch in: OpenClaw@gateway2:vpn/connect_node_10.10.0.2.sh
-- Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

-- Connect Node 10.10.0.2 to Gateway as Node Mode

local NODE_IP = "10.10.0.2"
local GATEWAY_URL = "ws://10.10.0.1:18789"
local SETUP_CODE = "eyJ1cmwiOiJ3czovLzEwLjEwLjAuMToxODc4OSIsImJvb3RzdHJhcFRva2VuIjoidG1ia1IzVWtYd3ljeENWOC1raU11SzBFVkxTejRWRlFhb2VBOHhnR1VNTSJ9"

print("=== Connecting Node " .. NODE_IP .. " to Gateway ===")

-- Function to execute SSH command
local function ssh_exec(command)
    local full_command = "ssh root@" .. NODE_IP .. " '" .. command .. "'"
    local handle = io.popen(full_command)
    local result = handle:read("*a")
    local success, _, exit_code = handle:close()
    return result, success, exit_code
end

-- Check if openclaw is installed on node
local _, success = ssh_exec("which openclaw")
if not success then
    print("OpenClaw not installed on node " .. NODE_IP .. ", installing...")
    ssh_exec("npm install -g openclaw")
end

-- Install and start node service
ssh_exec("openclaw node install")

-- Configure node to connect to gateway
ssh_exec("openclaw config set gateway.remote.url '" .. GATEWAY_URL .. "'")
ssh_exec("openclaw config set gateway.mode remote")

-- Start node
ssh_exec("openclaw node start")

print("=== Node " .. NODE_IP .. " should now be connecting to Gateway ===")
print("Check pending approvals with: openclaw nodes pending")
