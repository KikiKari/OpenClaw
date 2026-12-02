// abstraction-provenance: {"artifact_sha256": "0bb15a37905d279c931a0bc03e93441014b1a8d55fed7b3858a7026832f79a3e", "source_sha256": "e589b5d8038f1915b0343d851d46c3e8dd8f5dfd5bb79278bb77856f990260ec", "target_language": "java"}
// connect_node_10.10.0.2.sh — portiert nach java
// Quelle: shell, OpenClaw@gateway1:network/connect_node_10.10.0.2.sh
// auch in: OpenClaw@gateway2:vpn/connect_node_10.10.0.2.sh
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

import java.io.BufferedReader;
import java.io.InputStreamReader;
import java.util.Arrays;

public class ConnectNode {

    public static void main(String[] args) {
        String NODE_IP = "10.10.0.2";
        String GATEWAY_URL = "ws://10.10.0.1:18789";
        String SETUP_CODE = "eyJ1cmwiOiJ3czovLzEwLjEwLjAuMToxODc4OSIsImJvb3RzdHJhcFRva2VuIjoidG1ia1IzVWtYd3ljeENWOC1raU11SzBFVkxTejRWRlFhb2VBOHhnR1VNTSJ9";

        System.out.println("=== Connecting Node " + NODE_IP + " to Gateway ===");

        // Check if openclaw is installed on node
        if (!executeSSHCommand("root@" + NODE_IP, "which openclaw")) {
            System.out.println("OpenClaw not installed on node " + NODE_IP + ", installing...");
            executeSSHCommand("root@" + NODE_IP, "npm install -g openclaw");
        }

        // Install and start node service
        executeSSHCommand("root@" + NODE_IP, "openclaw node install");

        // Configure node to connect to gateway
        executeSSHCommand("root@" + NODE_IP, "openclaw config set gateway.remote.url '" + GATEWAY_URL + "'");
        executeSSHCommand("root@" + NODE_IP, "openclaw config set gateway.mode remote");

        // Start node
        executeSSHCommand("root@" + NODE_IP, "openclaw node start");

        System.out.println("=== Node " + NODE_IP + " should now be connecting to Gateway ===");
        System.out.println("Check pending approvals with: openclaw nodes pending");
    }

    private static boolean executeSSHCommand(String host, String command) {
        try {
            ProcessBuilder processBuilder = new ProcessBuilder(Arrays.asList("ssh", host, command));
            Process process = processBuilder.start();
            
            BufferedReader reader = new BufferedReader(new InputStreamReader(process.getInputStream()));
            String line;
            while ((line = reader.readLine()) != null) {
                System.out.println(line);
            }
            
            int exitCode = process.waitFor();
            return exitCode == 0;
        } catch (Exception e) {
            e.printStackTrace();
            return false;
        }
    }
}
