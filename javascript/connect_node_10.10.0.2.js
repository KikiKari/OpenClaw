#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "e856e901e0ec73ac5169956939a9ad4debd44292c133bef1e8a1a39fbf1a5576", "source_sha256": "e589b5d8038f1915b0343d851d46c3e8dd8f5dfd5bb79278bb77856f990260ec", "target_language": "javascript"}
// connect_node_10.10.0.2.sh — portiert nach javascript
// Quelle: shell, OpenClaw@gateway1:network/connect_node_10.10.0.2.sh
// auch in: OpenClaw@gateway2:vpn/connect_node_10.10.0.2.sh
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

// Connect Node 10.10.0.2 to Gateway as Node Mode

const { execSync } = require('child_process');

const NODE_IP = "10.10.0.2";
const GATEWAY_URL = "ws://10.10.0.1:18789";
const SETUP_CODE = "eyJ1cmwiOiJ3czovLzEwLjEwLjAuMToxODc4OSIsImJvb3RzdHJhcFRva2VuIjoidG1ia1IzVWtYd3ljeENWOC1raU11SzBFVkxTejRWRlFhb2VBOHhnR1VNTSJ9";

console.log("=== Connecting Node " + NODE_IP + " to Gateway ===");

function runSSHCommand(command) {
    try {
        return execSync("ssh root@" + NODE_IP + " \"" + command + "\"", { encoding: 'utf8' });
    } catch (error) {
        throw new Error("SSH command failed: " + error.message);
    }
}

try {
    // Check if openclaw is installed on node
    try {
        runSSHCommand("which openclaw");
    } catch (error) {
        console.log("OpenClaw not installed on node " + NODE_IP + ", installing...");
        runSSHCommand("npm install -g openclaw");
    }

    // Install and start node service
    runSSHCommand("openclaw node install");

    // Configure node to connect to gateway
    runSSHCommand("openclaw config set gateway.remote.url '" + GATEWAY_URL + "'");
    runSSHCommand("openclaw config set gateway.mode remote");

    // Start node
    runSSHCommand("openclaw node start");

    console.log("=== Node " + NODE_IP + " should now be connecting to Gateway ===");
    console.log("Check pending approvals with: openclaw nodes pending");
} catch (error) {
    console.error("Error occurred:", error.message);
    process.exit(1);
}
