#!/usr/bin/env raku
# abstraction-provenance: {"artifact_sha256": "98b206858462a18ec31a1d6c2defa5de304549569a471cd7a12f9e2cc406090f", "source_sha256": "e589b5d8038f1915b0343d851d46c3e8dd8f5dfd5bb79278bb77856f990260ec", "target_language": "perl6"}
# connect_node_10.10.0.2.sh — portiert nach perl6
# Quelle: shell, OpenClaw@gateway1:network/connect_node_10.10.0.2.sh
# auch in: OpenClaw@gateway2:vpn/connect_node_10.10.0.2.sh
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# Connect Node 10.10.0.2 to Gateway as Node Mode

my $NODE_IP = "10.10.0.2";
my $GATEWAY_URL = "ws://10.10.0.1:18789";
my $SETUP_CODE = "eyJ1cmwiOiJ3czovLzEwLjEwLjAuMToxODc4OSIsImJvb3RzdHJhcFRva2VuIjoidG1ia1IzVWtYd3ljeENWOC1raU11SzBFVkxTejRWRlFhb2VBOHhnR1VNTSJ9";

say "=== Connecting Node $NODE_IP to Gateway ===";

# Check if openclaw is installed on node
my $check-result = run 'ssh', "root@$NODE_IP", "which openclaw", :out;
unless $check-result.status == 0 {
    say "OpenClaw not installed on node $NODE_IP, installing...";
    run 'ssh', "root@$NODE_IP", "npm install -g openclaw";
}

# Install and start node service
run 'ssh', "root@$NODE_IP", "openclaw node install";

# Configure node to connect to gateway
run 'ssh', "root@$NODE_IP", "openclaw config set gateway.remote.url '$GATEWAY_URL'";
run 'ssh', "root@$NODE_IP", "openclaw config set gateway.mode remote";

# Start node
run 'ssh', "root@$NODE_IP", "openclaw node start";

say "=== Node $NODE_IP should now be connecting to Gateway ===";
say "Check pending approvals with: openclaw nodes pending";
