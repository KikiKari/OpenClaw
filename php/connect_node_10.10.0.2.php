<?php
// abstraction-provenance: {"artifact_sha256": "b8092c5097eda53cab29ac80cc96c44e1305d2d129142abe698ee3a3e915a9a8", "source_sha256": "e589b5d8038f1915b0343d851d46c3e8dd8f5dfd5bb79278bb77856f990260ec", "target_language": "php"}
// connect_node_10.10.0.2.sh — portiert nach php
// Quelle: shell, OpenClaw@gateway1:network/connect_node_10.10.0.2.sh
// auch in: OpenClaw@gateway2:vpn/connect_node_10.10.0.2.sh
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py
// Connect Node 10.10.0.2 to Gateway as Node Mode

$NODE_IP = "10.10.0.2";
$GATEWAY_URL = "ws://10.10.0.1:18789";
$SETUP_CODE = "eyJ1cmwiOiJ3czovLzEwLjEwLjAuMToxODc4OSIsImJvb3RzdHJhcFRva2VuIjoidG1ia1IzVWtYd3ljeENWOC1raU11SzBFVkxTejRWRlFhb2VBOHhnR1VNTSJ9";

echo "=== Connecting Node $NODE_IP to Gateway ===\n";

// Check if openclaw is installed on node
$checkCommand = "ssh root@$NODE_IP 'which openclaw'";
exec($checkCommand, $output, $returnCode);

if ($returnCode !== 0) {
    echo "OpenClaw not installed on node $NODE_IP, installing...\n";
    $installCommand = "ssh root@$NODE_IP 'npm install -g openclaw'";
    exec($installCommand, $installOutput, $installReturnCode);
    
    if ($installReturnCode !== 0) {
        echo "Failed to install OpenClaw on node $NODE_IP\n";
        exit(1);
    }
}

// Install and start node service
$installNodeCommand = "ssh root@$NODE_IP 'openclaw node install'";
exec($installNodeCommand, $installNodeOutput, $installNodeReturnCode);

if ($installNodeReturnCode !== 0) {
    echo "Failed to install node service on $NODE_IP\n";
    exit(1);
}

// Configure node to connect to gateway
$configUrlCommand = "ssh root@$NODE_IP 'openclaw config set gateway.remote.url \"$GATEWAY_URL\"'";
exec($configUrlCommand, $configUrlOutput, $configUrlReturnCode);

if ($configUrlReturnCode !== 0) {
    echo "Failed to configure gateway URL on $NODE_IP\n";
    exit(1);
}

$configModeCommand = "ssh root@$NODE_IP 'openclaw config set gateway.mode remote'";
exec($configModeCommand, $configModeOutput, $configModeReturnCode);

if ($configModeReturnCode !== 0) {
    echo "Failed to configure gateway mode on $NODE_IP\n";
    exit(1);
}

// Start node
$startNodeCommand = "ssh root@$NODE_IP 'openclaw node start'";
exec($startNodeCommand, $startNodeOutput, $startNodeReturnCode);

if ($startNodeReturnCode !== 0) {
    echo "Failed to start node on $NODE_IP\n";
    exit(1);
}

echo "=== Node $NODE_IP should now be connecting to Gateway ===\n";
echo "Check pending approvals with: openclaw nodes pending\n";
?>
