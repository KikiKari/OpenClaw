#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "b237f3493ace34f40caf9a3717bc39ff46b0e3d76438f0798caee287caf90c7f", "source_sha256": "e589b5d8038f1915b0343d851d46c3e8dd8f5dfd5bb79278bb77856f990260ec", "target_language": "tcl"}
# connect_node_10.10.0.2.sh — portiert nach tcl
# Quelle: shell, OpenClaw@gateway1:network/connect_node_10.10.0.2.sh
# auch in: OpenClaw@gateway2:vpn/connect_node_10.10.0.2.sh
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# Connect Node 10.10.0.2 to Gateway as Node Mode

set NODE_IP "10.10.0.2"
set GATEWAY_URL "ws://10.10.0.1:18789"
set SETUP_CODE "eyJ1cmwiOiJ3czovLzEwLjEwLjAuMToxODc4OSIsImJvb3RzdHJhcFRva2VuIjoidG1ia1IzVWtYd3ljeENWOC1raU11SzBFVkxTejRWRlFhb2VBOHhnR1VNTSJ9"

puts "=== Connecting Node $NODE_IP to Gateway ==="

# Check if openclaw is installed on node
if {[catch {exec ssh "root@$NODE_IP" "which openclaw"} result]} {
    puts "OpenClaw not installed on node $NODE_IP, installing..."
    if {[catch {exec ssh "root@$NODE_IP" "npm install -g openclaw"} result]} {
        puts "Error installing OpenClaw: $result"
        exit 1
    }
}

# Install and start node service
if {[catch {exec ssh "root@$NODE_IP" "openclaw node install"} result]} {
    puts "Error installing node service: $result"
    exit 1
}

# Configure node to connect to gateway
if {[catch {exec ssh "root@$NODE_IP" "openclaw config set gateway.remote.url '$GATEWAY_URL'"} result]} {
    puts "Error setting gateway URL: $result"
    exit 1
}

if {[catch {exec ssh "root@$NODE_IP" "openclaw config set gateway.mode remote"} result]} {
    puts "Error setting gateway mode: $result"
    exit 1
}

# Start node
if {[catch {exec ssh "root@$NODE_IP" "openclaw node start"} result]} {
    puts "Error starting node: $result"
    exit 1
}

puts "=== Node $NODE_IP should now be connecting to Gateway ==="
puts "Check pending approvals with: openclaw nodes pending"
