// abstraction-provenance: {"artifact_sha256": "3d451b2f801740b91e985e2027ca3e5a51dae2e686ede21e95fc1eb2bc7ce384", "source_sha256": "e589b5d8038f1915b0343d851d46c3e8dd8f5dfd5bb79278bb77856f990260ec", "target_language": "cpp"}
// connect_node_10.10.0.2.sh — portiert nach cpp
// Quelle: shell, OpenClaw@gateway1:network/connect_node_10.10.0.2.sh
// auch in: OpenClaw@gateway2:vpn/connect_node_10.10.0.2.sh
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <string>
#include <cstdlib>

int main() {
    const std::string NODE_IP = "10.10.0.2";
    const std::string GATEWAY_URL = "ws://10.10.0.1:18789";
    const std::string SETUP_CODE = "eyJ1cmwiOiJ3czovLzEwLjEwLjAuMToxODc4OSIsImJvb3RzdHJhcFRva2VuIjoidG1ia1IzVWtYd3ljeENWOC1raU11SzBFVkxTejRWRlFhb2VBOHhnR1VNTSJ9";

    std::cout << "=== Connecting Node " << NODE_IP << " to Gateway ===" << std::endl;

    // Check if openclaw is installed on node
    std::string check_cmd = "ssh root@" + NODE_IP + " \"which openclaw\"";
    if (std::system(check_cmd.c_str()) != 0) {
        std::cout << "OpenClaw not installed on node " << NODE_IP << ", installing..." << std::endl;
        std::string install_cmd = "ssh root@" + NODE_IP + " \"npm install -g openclaw\"";
        std::system(install_cmd.c_str());
    }

    // Install and start node service
    std::string install_service_cmd = "ssh root@" + NODE_IP + " \"openclaw node install\"";
    std::system(install_service_cmd.c_str());

    // Configure node to connect to gateway
    std::string config_url_cmd = "ssh root@" + NODE_IP + " \"openclaw config set gateway.remote.url '" + GATEWAY_URL + "'\"";
    std::system(config_url_cmd.c_str());
    
    std::string config_mode_cmd = "ssh root@" + NODE_IP + " \"openclaw config set gateway.mode remote\"";
    std::system(config_mode_cmd.c_str());

    // Start node
    std::string start_cmd = "ssh root@" + NODE_IP + " \"openclaw node start\"";
    std::system(start_cmd.c_str());

    std::cout << "=== Node " << NODE_IP << " should now be connecting to Gateway ===" << std::endl;
    std::cout << "Check pending approvals with: openclaw nodes pending" << std::endl;

    return 0;
}
