// abstraction-provenance: {"artifact_sha256": "a3d22a48c037f56b79541cd60d072695a61ec748cf5f7b2bc0af0cb697587351", "source_sha256": "e589b5d8038f1915b0343d851d46c3e8dd8f5dfd5bb79278bb77856f990260ec", "target_language": "c"}
// connect_node_10.10.0.2.sh — portiert nach c
// Quelle: shell, OpenClaw@gateway1:network/connect_node_10.10.0.2.sh
// auch in: OpenClaw@gateway2:vpn/connect_node_10.10.0.2.sh
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#define NODE_IP "10.10.0.2"
#define GATEWAY_URL "ws://10.10.0.1:18789"
#define SETUP_CODE "eyJ1cmwiOiJ3czovLzEwLjEwLjAuMToxODc4OSIsImJvb3RzdHJhcFRva2VuIjoidG1ia1IzVWtYd3ljeENWOC1raU11SzBFVkxTejRWRlFhb2VBOHhnR1VNTSJ9"

void execute_ssh_command(const char* command) {
    char full_command[512];
    snprintf(full_command, sizeof(full_command), "ssh root@%s \"%s\"", NODE_IP, command);
    system(full_command);
}

int main() {
    printf("=== Connecting Node %s to Gateway ===\n", NODE_IP);

    // Check if openclaw is installed on node
    char check_command[256];
    snprintf(check_command, sizeof(check_command), "ssh root@%s \"which openclaw\"", NODE_IP);
    
    if (system(check_command) != 0) {
        printf("OpenClaw not installed on node %s, installing...\n", NODE_IP);
        execute_ssh_command("npm install -g openclaw");
    }

    // Install and start node service
    execute_ssh_command("openclaw node install");

    // Configure node to connect to gateway
    char config_command1[256];
    snprintf(config_command1, sizeof(config_command1), "openclaw config set gateway.remote.url '%s'", GATEWAY_URL);
    execute_ssh_command(config_command1);
    
    execute_ssh_command("openclaw config set gateway.mode remote");

    // Start node
    execute_ssh_command("openclaw node start");

    printf("=== Node %s should now be connecting to Gateway ===\n", NODE_IP);
    printf("Check pending approvals with: openclaw nodes pending\n");

    return 0;
}
