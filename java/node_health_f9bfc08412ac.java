// abstraction-provenance: {"artifact_sha256": "643dcfca61ee62ace08bee50ea2b0d399c81c72b53c67f6f822ed4b9a15ae348", "source_sha256": "8cb73cb9ea3a2ccee09205fcea5d8d2e1f29c369b21a3dfcf948b8029436a339", "target_language": "java"}
// node_health.py — portiert nach java
// Quelle: python, OpenClaw@gateway1:skills/node-health-monitor/scripts/node_health.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.nio.file.*;
import java.time.*;
import java.time.format.DateTimeFormatter;
import java.util.*;
import java.util.stream.Collectors;

/**
 * Node Health Monitor - Multi-Node Gesundheitsüberwachung
 */
public class NodeHealth {

    // Konfiguration
    private static final Path WORKSPACE = Paths.get("/home/openclaw/.openclaw/workspace");
    private static final Path HEALTH_DB = WORKSPACE.resolve("db/health.db");
    private static final Path LOG_FILE = WORKSPACE.resolve("logs/node-health.log");

    // Node-Definitionen
    private static final Map<String, Map<String, Object>> NODES = new HashMap<>();

    static {
        Map<String, Object> node1 = new HashMap<>();
        node1.put("name", "Gateway");
        node1.put("host", "localhost");
        node1.put("user", "openclaw");
        node1.put("critical", true);
        NODES.put("node1", node1);

        Map<String, Object> node2 = new HashMap<>();
        node2.put("name", "Worker");
        node2.put("host", "100.92.155.34");
        node2.put("user", "root");
        node2.put("ssh_key", "~/.ssh/id_rsa");
        NODES.put("node2", node2);

        Map<String, Object> node3 = new HashMap<>();
        node3.put("name", "Relay");
        node3.put("host", "185.242.xxx.xxx");
        node3.put("user", "root");
        node3.put("disk_warning", 85);
        NODES.put("node3", node3);

        Map<String, Object> node5 = new HashMap<>();
        node5.put("name", "Redmi");
        node5.put("host", "192.168.1.x");
        node5.put("user", "openclaw");
        node5.put("optional", true);
        NODES.put("node5", node5);
    }

    /**
     * Logging
     */
    private static void log(String message, String level) {
        String timestamp = LocalDateTime.now().format(DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm:ss"));
        String entry = String.format("[%s] [%s] %s", timestamp, level, message);
        System.out.println(entry);
        try {
            Path logDir = LOG_FILE.getParent();
            if (logDir != null && !Files.exists(logDir)) {
                Files.createDirectories(logDir);
            }
            Files.write(LOG_FILE, (entry + "\n").getBytes(), StandardOpenOption.CREATE, StandardOpenOption.APPEND);
        } catch (IOException e) {
            System.err.println("Failed to write log: " + e.getMessage());
        }
    }

    private static void log(String message) {
        log(message, "INFO");
    }

    /**
     * Prüft Erreichbarkeit
     */
    private static boolean checkPing(String host, int timeout) {
        try {
            ProcessBuilder pb = new ProcessBuilder("ping", "-c", "1", "-W", String.valueOf(timeout), host);
            Process process = pb.start();
            int exitCode = process.waitFor();
            return exitCode == 0;
        } catch (Exception e) {
            return false;
        }
    }

    /**
     * Prüft SSH-Verbindung
     */
    private static boolean checkSsh(Map<String, Object> nodeConfig) {
        String host = (String) nodeConfig.get("host");
        String user = (String) nodeConfig.getOrDefault("user", "root");

        List<String> cmd = Arrays.asList(
            "ssh",
            "-o", "ConnectTimeout=10",
            "-o", "BatchMode=yes",
            user + "@" + host,
            "echo OK"
        );

        try {
            ProcessBuilder pb = new ProcessBuilder(cmd);
            Process process = pb.start();
            String output = new String(process.getInputStream().readAllBytes());
            int exitCode = process.waitFor();
            return exitCode == 0 && output.contains("OK");
        } catch (Exception e) {
            return false;
        }
    }

    /**
     * Holt Metriken via SSH
     */
    private static Map<String, Object> getNodeMetrics(Map<String, Object> nodeConfig) {
        Map<String, Object> metrics = new HashMap<>();
        metrics.put("timestamp", LocalDateTime.now().toString());
        metrics.put("available", false);
        metrics.put("cpu", null);
        metrics.put("ram", null);
        metrics.put("disk", null);
        metrics.put("load", null);

        String host = (String) nodeConfig.get("host");
        String user = (String) nodeConfig.getOrDefault("user", "root");

        String sshCommand = String.join(" ", Arrays.asList(
            "ssh",
            "-o", "ConnectTimeout=10",
            user + "@" + host
        ));

        String remoteScript = String.join("\n", Arrays.asList(
            "# CPU",
            "echo \"CPU:$(top -bn1 | grep \\\"Cpu(s)\\\" | awk '{print $2}' | cut -d\\\"%\\\" -f1)\"",
            "",
            "# RAM",
            "echo \"RAM:$(free | grep Mem | awk '{print ($3/$2) * 100.0}')\"",
            "",
            "# Disk",
            "echo \"DISK:$(df -h / | tail -1 | awk '{print $5}' | tr -d '%')\"",
            "",
            "# Load",
            "echo \"LOAD:$(uptime | awk -F\\\"load average:\\\" '{print $2}' | awk '{print $1}' | tr -d ',')\"",
            "",
            "# Gateway Status",
            "if command -v openclaw >/dev/null 2>&1; then",
            "    systemctl is-active openclaw-gateway 2>/dev/null || echo \"GATEWAY:inactive\"",
            "fi"
        ));

        String fullCommand = sshCommand + " '" + remoteScript.replace("'", "'\"'\"'") + "'";

        ProcessBuilder pb = new ProcessBuilder("/bin/sh", "-c", fullCommand);
        pb.redirectErrorStream(true);

        try {
            Process process = pb.start();
            boolean finished = process.waitFor(15, TimeUnit.SECONDS);
            if (!finished) {
                process.destroy();
                log("SSH timeout for " + nodeConfig.get("name"), "WARN");
                return metrics;
            }

            String output = new String(process.getInputStream().readAllBytes());
            int exitCode = process.exitValue();

            if (exitCode == 0) {
                metrics.put("available", true);
                for (String line : output.strip().split("\n")) {
                    if (line.contains(":")) {
                        String[] parts = line.split(":", 2);
                        String key = parts[0];
                        String value = parts[1].trim();
                        switch (key) {
                            case "CPU":
                                try {
                                    metrics.put("cpu", Double.parseDouble(value));
                                } catch (NumberFormatException e) {
                                    // ignore
                                }
                                break;
                            case "RAM":
                                try {
                                    metrics.put("ram", Double.parseDouble(value));
                                } catch (NumberFormatException e) {
                                    // ignore
                                }
                                break;
                            case "DISK":
                                try {
                                    metrics.put("disk", Integer.parseInt(value));
                                } catch (NumberFormatException e) {
                                    // ignore
                                }
                                break;
                            case "LOAD":
                                try {
                                    metrics.put("load", Double.parseDouble(value));
                                } catch (NumberFormatException e) {
                                    // ignore
                                }
                                break;
                            case "GATEWAY":
                                metrics.put("gateway_status", value);
                                break;
                        }
                    }
                }
            }
        } catch (Exception e) {
            log("Error checking " + nodeConfig.get("name") + ": " + e.getMessage(), "ERROR");
        }

        return metrics;
    }

    /**
     * Prüft Schwellwerte und generiert Alerts
     */
    private static List<Map<String, String>> checkAlerts(String nodeId, Map<String, Object> nodeConfig, Map<String, Object> metrics) {
        List<Map<String, String>> alerts = new ArrayList<>();

        Boolean available = (Boolean) metrics.get("available");
        if (available == null || !available) {
            Boolean optional = (Boolean) nodeConfig.getOrDefault("optional", false);
            if (!optional) {
                Map<String, String> alert = new HashMap<>();
                alert.put("level", "CRITICAL");
                alert.put("message", "Node " + nodeConfig.get("name") + " nicht erreichbar!");
                alerts.add(alert);
            }
        } else {
            // CPU
            Object cpuObj = metrics.get("cpu");
            if (cpuObj != null) {
                double cpu = (Double) cpuObj;
                if (cpu > 90) {
                    Map<String, String> alert = new HashMap<>();
                    alert.put("level", "WARNING");
                    alert.put("message", String.format("Node %s: CPU bei %.1f%%", nodeConfig.get("name"), cpu));
                    alerts.add(alert);
                }
            }

            // RAM
            Object ramObj = metrics.get("ram");
            if (ramObj != null) {
                double ram = (Double) ramObj;
                if (ram > 90) {
                    Map<String, String> alert = new HashMap<>();
                    alert.put("level", "WARNING");
                    alert.put("message", String.format("Node %s: RAM bei %.1f%%", nodeConfig.get("name"), ram));
                    alerts.add(alert);
                }
            }

            // Disk
            Object diskObj = metrics.get("disk");
            if (diskObj != null) {
                int disk = (Integer) diskObj;
                int diskThreshold = (Integer) nodeConfig.getOrDefault("disk_warning", 85);
                if (disk > diskThreshold) {
                    String level = disk > 95 ? "CRITICAL" : "WARNING";
                    Map<String, String> alert = new HashMap<>();
                    alert.put("level", level);
                    alert.put("message", String.format("Node %s: Disk bei %d%%", nodeConfig.get("name"), disk));
                    alerts.add(alert);
                }
            }

            // Gateway
            Boolean critical = (Boolean) nodeConfig.getOrDefault("critical", false);
            if (critical && "inactive".equals(metrics.get("gateway_status"))) {
                Map<String, String> alert = new HashMap<>();
                alert.put("level", "CRITICAL");
                alert.put("message", "Node " + nodeConfig.get("name") + ": OpenClaw Gateway nicht aktiv!");
                alerts.add(alert);
            }
        }

        return alerts;
    }

    /**
     * Sendet Alert via channel-status-agent
     */
    private static void sendAlert(Map<String, String> alert) {
        try {
            Path scriptPath = WORKSPACE.resolve("skills/channel-status-agent/scripts/channel_status.py");
            List<String> cmd = Arrays.asList(
                "python3",
                scriptPath.toString(),
                "--type", "alert",
                "--message", alert.get("level") + ": " + alert.get("message")
            );
            ProcessBuilder pb = new ProcessBuilder(cmd);
            pb.start();
            log("Alert sent: " + alert.get("message"));
        } catch (Exception e) {
            log("Failed to send alert: " + e.getMessage(), "ERROR");
        }
    }

    /**
     * Hauptfunktion
     */
    public static void main(String[] args) {
        // Argumente parsen
        String nodeArg = "all";
        String checkArg = "all";
        boolean alertFlag = false;

        for (int i = 0; i < args.length; i++) {
            switch (args[i]) {
                case "--node":
                    if (i + 1 < args.length) nodeArg = args[++i];
                    break;
                case "--check":
                    if (i + 1 < args.length) checkArg = args[++i];
                    break;
                case "--alert":
                    alertFlag = true;
                    break;
            }
        }

        if (!Arrays.asList("ping", "ssh", "metrics", "all").contains(checkArg)) {
            log("Invalid check type: " + checkArg, "ERROR");
            System.exit(1);
        }

        // Nodes bestimmen
        List<Map.Entry<String, Map<String, Object>>> nodesToCheck;
        if ("all".equals(nodeArg)) {
            nodesToCheck = new ArrayList<>(NODES.entrySet());
        } else {
            if (NODES.containsKey(nodeArg)) {
                nodesToCheck = Arrays.asList(new AbstractMap.SimpleEntry<>(nodeArg, NODES.get(nodeArg)));
            } else {
                log("Unknown node: " + nodeArg, "ERROR");
                System.exit(1);
                return;
            }
        }

        // Health-Checks durchführen
        List<Map<String, String>> allAlerts = new ArrayList<>();

        for (Map.Entry<String, Map<String, Object>> entry : nodesToCheck) {
            String nodeId = entry.getKey();
            Map<String, Object> nodeConfig = entry.getValue();
            log("Checking " + nodeConfig.get("name") + " (" + nodeId + ")");

            String host = (String) nodeConfig.get("host");

            // Ping
            if (checkArg.equals("ping") || checkArg.equals("all")) {
                if (!"localhost".equals(host)) {
                    boolean pingOk = checkPing(host, 5);
                    log("  Ping: " + (pingOk ? "OK" : "FAILED"));
                }
            }

            // SSH
            if (checkArg.equals("ssh") || checkArg.equals("all")) {
                boolean sshOk = checkSsh(nodeConfig);
                log("  SSH: " + (sshOk ? "OK" : "FAILED"));
            }

            // Metriken
            if (checkArg.equals("metrics") || checkArg.equals("all")) {
                Map<String, Object> metrics = getNodeMetrics(nodeConfig);

                if (Boolean.TRUE.equals(metrics.get("available"))) {
                    log("  CPU: " + (metrics.get("cpu") != null ? String.format("%.1f%%", metrics.get("cpu")) : "N/A"));
                    log("  RAM: " + (metrics.get("ram") != null ? String.format("%.1f%%", metrics.get("ram")) : "N/A"));
                    log("  Disk: " + (metrics.get("disk") != null ? metrics.get("disk") + "%" : "N/A"));
                    log("  Load: " + (metrics.get("load") != null ? metrics.get("load") : "N/A"));
                } else {
                    log("  Metrics: UNAVAILABLE");
                }

                // Alerts prüfen
                List<Map<String, String>> alerts = checkAlerts(nodeId, nodeConfig, metrics);
                allAlerts.addAll(alerts);
            }
        }

        // Alerts senden
        if (alertFlag && !allAlerts.isEmpty()) {
            log("\nSending " + allAlerts.size() + " alerts...");
            for (Map<String, String> alert : allAlerts) {
                sendAlert(alert);
            }
        } else if (!allAlerts.isEmpty()) {
            log("\n" + allAlerts.size() + " alerts found (use --alert to send)");
        } else {
            log("\nAll nodes healthy!");
        }
    }
}
