#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "2fa3848eec5274b7cff6883003dffbb2a59ee3f5ce9b0e3c384bb31cb6e58571", "source_sha256": "e589b5d8038f1915b0343d851d46c3e8dd8f5dfd5bb79278bb77856f990260ec", "target_language": "perl5"}
# connect_node_10.10.0.2.sh — portiert nach perl5
# Quelle: shell, OpenClaw@gateway1:network/connect_node_10.10.0.2.sh
# auch in: OpenClaw@gateway2:vpn/connect_node_10.10.0.2.sh
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use IPC::Run3;

# Connect Node 10.10.0.2 to Gateway as Node Mode

my $NODE_IP = "10.10.0.2";
my $GATEWAY_URL = "ws://10.10.0.1:18789";
my $SETUP_CODE = "eyJ1cmwiOiJ3czovLzEwLjEwLjAuMToxODc4OSIsImJvb3RzdHJhcFRva2VuIjoidG1ia1IzVWtYd3ljeENWOC1raU11SzBFVkxTejRWRlFhb2VBOHhnR1VNTSJ9";

print "=== Connecting Node $NODE_IP to Gateway ===\n";

# Check if openclaw is installed on node
my $check_cmd = "ssh root\@$NODE_IP 'which openclaw'";
my $stdout;
my $stderr;
my $exit_status;

run3($check_cmd, undef, \$stdout, \$stderr);
$exit_status = $? >> 8;

if ($exit_status != 0) {
    print "OpenClaw not installed on node $NODE_IP, installing...\n";
    my $install_cmd = "ssh root\@$NODE_IP 'npm install -g openclaw'";
    system($install_cmd) == 0 or die "Failed to install OpenClaw: $?\n";
}

# Install and start node service
my $install_service_cmd = "ssh root\@$NODE_IP 'openclaw node install'";
system($install_service_cmd) == 0 or die "Failed to install node service: $?\n";

# Configure node to connect to gateway
my $config_url_cmd = "ssh root\@$NODE_IP 'openclaw config set gateway.remote.url \"$GATEWAY_URL\"'";
system($config_url_cmd) == 0 or die "Failed to configure gateway URL: $?\n";

my $config_mode_cmd = "ssh root\@$NODE_IP 'openclaw config set gateway.mode remote'";
system($config_mode_cmd) == 0 or die "Failed to configure gateway mode: $?\n";

# Start node
my $start_node_cmd = "ssh root\@$NODE_IP 'openclaw node start'";
system($start_node_cmd) == 0 or die "Failed to start node: $?\n";

print "=== Node $NODE_IP should now be connecting to Gateway ===\n";
print "Check pending approvals with: openclaw nodes pending\n";
