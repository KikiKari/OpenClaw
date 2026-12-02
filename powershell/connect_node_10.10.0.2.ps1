#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "354456bb0720649a9f8f5406be2237735d77fc70d80f8046c116687f197838f2", "source_sha256": "e589b5d8038f1915b0343d851d46c3e8dd8f5dfd5bb79278bb77856f990260ec", "target_language": "powershell"}
# connect_node_10.10.0.2.sh — portiert nach powershell
# Quelle: shell, OpenClaw@gateway1:network/connect_node_10.10.0.2.sh
# auch in: OpenClaw@gateway2:vpn/connect_node_10.10.0.2.sh
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# Connect Node 10.10.0.2 to Gateway as Node Mode

$NODE_IP = "10.10.0.2"
$GATEWAY_URL = "ws://10.10.0.1:18789"
$SETUP_CODE = "eyJ1cmwiOiJ3czovLzEwLjEwLjAuMToxODc4OSIsImJvb3RzdHJhcFRva2VuIjoidG1ia1IzVWtYd3ljeENWOC1raU11SzBFVkxTejRWRlFhb2VBOHhnR1VNTSJ9"

Write-Host "=== Connecting Node $NODE_IP to Gateway ==="

# Check if openclaw is installed on node
$checkResult = ssh "root@$NODE_IP" "which openclaw"
if ($LASTEXITCODE -ne 0) {
    Write-Host "OpenClaw not installed on node $NODE_IP, installing..."
    ssh "root@$NODE_IP" "npm install -g openclaw"
}

# Install and start node service
ssh "root@$NODE_IP" "openclaw node install"

# Configure node to connect to gateway
ssh "root@$NODE_IP" "openclaw config set gateway.remote.url '$GATEWAY_URL'"
ssh "root@$NODE_IP" "openclaw config set gateway.mode remote"

# Start node
ssh "root@$NODE_IP" "openclaw node start"

Write-Host "=== Node $NODE_IP should now be connecting to Gateway ==="
Write-Host "Check pending approvals with: openclaw nodes pending"
