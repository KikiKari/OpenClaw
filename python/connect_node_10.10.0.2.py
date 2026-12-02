#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "e005b4de35d40833b2e17ab43ad1a6a6767452483654d33b66f4d45f0c62e2b3", "source_sha256": "e589b5d8038f1915b0343d851d46c3e8dd8f5dfd5bb79278bb77856f990260ec", "target_language": "python"}
# connect_node_10.10.0.2.sh — portiert nach python
# Quelle: shell, OpenClaw@gateway1:network/connect_node_10.10.0.2.sh
# auch in: OpenClaw@gateway2:vpn/connect_node_10.10.0.2.sh
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

import subprocess
import sys

# Connect Node 10.10.0.2 to Gateway as Node Mode

NODE_IP = "10.10.0.2"
GATEWAY_URL = "ws://10.10.0.1:18789"
SETUP_CODE = "eyJ1cmwiOiJ3czovLzEwLjEwLjAuMToxODc4OSIsImJvb3RzdHJhcFRva2VuIjoidG1ia1IzVWtYd3ljeENWOC1raU11SzBFVkxTejRWRlFhb2VBOHhnR1VNTSJ9"

print("=== Connecting Node {} to Gateway ===".format(NODE_IP))

def run_ssh_command(command):
    """Execute a command via SSH on the node"""
    full_command = ["ssh", "root@{}".format(NODE_IP), command]
    result = subprocess.run(full_command, capture_output=True, text=True)
    return result.returncode, result.stdout, result.stderr

# Check if openclaw is installed on node
returncode, stdout, stderr = run_ssh_command("which openclaw")
if returncode != 0:
    print("OpenClaw not installed on node {}, installing...".format(NODE_IP))
    run_ssh_command("npm install -g openclaw")

# Install and start node service
run_ssh_command("openclaw node install")

# Configure node to connect to gateway
run_ssh_command("openclaw config set gateway.remote.url '{}'".format(GATEWAY_URL))
run_ssh_command("openclaw config set gateway.mode remote")

# Start node
run_ssh_command("openclaw node start")

print("=== Node {} should now be connecting to Gateway ===".format(NODE_IP))
print("Check pending approvals with: openclaw nodes pending")
