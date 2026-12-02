// abstraction-provenance: {"artifact_sha256": "22c469feb8fabfdf4175f71c90907f54f382f7925119bb405633392051bc72e5", "source_sha256": "e589b5d8038f1915b0343d851d46c3e8dd8f5dfd5bb79278bb77856f990260ec", "target_language": "go"}
// connect_node_10.10.0.2.sh — portiert nach go
// Quelle: shell, OpenClaw@gateway1:network/connect_node_10.10.0.2.sh
// auch in: OpenClaw@gateway2:vpn/connect_node_10.10.0.2.sh
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

// Connect Node 10.10.0.2 to Gateway as Node Mode

package main

import (
	"fmt"
	"log"
	"os"
	"os/exec"
)

func main() {
	NODE_IP := "10.10.0.2"
	GATEWAY_URL := "ws://10.10.0.1:18789"

	fmt.Println("=== Connecting Node", NODE_IP, "to Gateway ===")

	// Check if openclaw is installed on node
	if err := sshExec(fmt.Sprintf("root@%s", NODE_IP), "which openclaw"); err != nil {
		fmt.Println("OpenClaw not installed on node", NODE_IP, ", installing...")
		if err := sshExec(fmt.Sprintf("root@%s", NODE_IP), "npm install -g openclaw"); err != nil {
			log.Fatal("Failed to install OpenClaw: ", err)
		}
	}

	// Install and start node service
	if err := sshExec(fmt.Sprintf("root@%s", NODE_IP), "openclaw node install"); err != nil {
		log.Fatal("Failed to install node service: ", err)
	}

	// Configure node to connect to gateway
	if err := sshExec(fmt.Sprintf("root@%s", NODE_IP), fmt.Sprintf("openclaw config set gateway.remote.url '%s'", GATEWAY_URL)); err != nil {
		log.Fatal("Failed to configure gateway URL: ", err)
	}

	if err := sshExec(fmt.Sprintf("root@%s", NODE_IP), "openclaw config set gateway.mode remote"); err != nil {
		log.Fatal("Failed to configure gateway mode: ", err)
	}

	// Start node
	if err := sshExec(fmt.Sprintf("root@%s", NODE_IP), "openclaw node start"); err != nil {
		log.Fatal("Failed to start node: ", err)
	}

	fmt.Println("=== Node", NODE_IP, "should now be connecting to Gateway ===")
	fmt.Println("Check pending approvals with: openclaw nodes pending")
}

func sshExec(userHost string, command string) error {
	cmd := exec.Command("ssh", userHost, command)
	cmd.Stdout = os.Stdout
	cmd.Stderr = os.Stderr
	return cmd.Run()
}
