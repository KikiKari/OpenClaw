#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "54a06f1e23b6ee022c3c4e53ca7ec35784d93429b236e0070a66e585750bf5f8", "source_sha256": "e589b5d8038f1915b0343d851d46c3e8dd8f5dfd5bb79278bb77856f990260ec", "target_language": "ruby"}
# connect_node_10.10.0.2.sh — portiert nach ruby
# Quelle: shell, OpenClaw@gateway1:network/connect_node_10.10.0.2.sh
# auch in: OpenClaw@gateway2:vpn/connect_node_10.10.0.2.sh
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# Connect Node 10.10.0.2 to Gateway as Node Mode

NODE_IP = "10.10.0.2"
GATEWAY_URL = "ws://10.10.0.1:18789"
SETUP_CODE = "eyJ1cmwiOiJ3czovLzEwLjEwLjAuMToxODc4OSIsImJvb3RzdHJhcFRva2VuIjoidG1ia1IzVWtYd3ljeENWOC1raU11SzBFVkxTejRWRlFhb2VBOHhnR1VNTSJ9"

puts "=== Connecting Node #{NODE_IP} to Gateway ==="

# Check if openclaw is installed on node
def execute_ssh(node_ip, command)
  system("ssh", "root@#{node_ip}", command)
end

unless execute_ssh(NODE_IP, "which openclaw")
  puts "OpenClaw not installed on node #{NODE_IP}, installing..."
  execute_ssh(NODE_IP, "npm install -g openclaw")
end

# Install and start node service
execute_ssh(NODE_IP, "openclaw node install")

# Configure node to connect to gateway
execute_ssh(NODE_IP, "openclaw config set gateway.remote.url '#{GATEWAY_URL}'")
execute_ssh(NODE_IP, "openclaw config set gateway.mode remote")

# Start node
execute_ssh(NODE_IP, "openclaw node start")

puts "=== Node #{NODE_IP} should now be connecting to Gateway ==="
puts "Check pending approvals with: openclaw nodes pending"
