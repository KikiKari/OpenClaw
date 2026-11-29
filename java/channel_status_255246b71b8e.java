// abstraction-provenance: {"artifact_sha256": "282697f0f8cd0339ecbd25677cb75b8842e288051708c52023e61b94429d0e90", "source_sha256": "705cb2cc5900c507db1038d107f06e2f8452a95c37d0611cd27dfe2ed61dd498", "target_language": "java"}
// channel_status.py — portiert nach java
// Quelle: python, OpenClaw@gateway1:skills/channel-status-agent/scripts/channel_status.py
// auch in: OpenClaw@gateway2:skills/channel-status-agent/scripts/channel_status.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.nio.file.*;
import java.time.*;
import java.time.format.DateTimeFormatter;
import java.util.*;
import java.util.concurrent.*;

/**
 * Channel Status Agent - Automatische Status-Updates
 */
public class ChannelStatusAgent {
    // Konfiguration
    private static final Path WORKSPACE = Paths.get(System.getProperty("user.home"), ".openclaw", "workspace");
    private static final Path LOGS_DB = WORKSPACE.resolve("db/logs.db");
    private static final Path CONFIG_FILE = WORKSPACE.resolve("config/channel-status.json");
    private static final Path LOG_FILE = WORKSPACE.resolve("logs/channel-status.log");

    public static void log(String message, String level) {
        /** Logging */
        String timestamp = LocalDateTime.now().format(DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm:ss"));
        String entry = "[" + timestamp + "] [" + level + "] " + message;
        System.out.println(entry);
        
        try {
            Files.createDirectories(LOG_FILE.getParent());
            Files.write(LOG_FILE, (entry + "\n").getBytes(), StandardOpenOption.CREATE, StandardOpenOption.APPEND);
        } catch (IOException e) {
            System.err.println("Failed to write log: " + e.getMessage());
        }
    }

    public static void log(String message) {
        log(message, "INFO");
    }

    public static Map<String, Object> getSystemStatus() {
        /** Sammelt System-Status */
        Map<String, Object> status = new HashMap<>();
        status.put("timestamp", LocalDateTime.now().toString());
        
        Map<String, Map<String, String>> nodes = new HashMap<>();
        Map<String, String> node1 = new HashMap<>();
        node1.put("name", "Gateway");
        node1.put("status", "online");
        nodes.put("node1", node1);
        
        Map<String, String> node2 = new HashMap<>();
        node2.put("name", "Worker");
        node2.put("status", "online");
        nodes.put("node2", node2);
        
        Map<String, String> node3 = new HashMap<>();
        node3.put("name", "Relay");
        node3.put("status", "offline");
        node3.put("reason", "disk full");
        nodes.put("node3", node3);
        
        Map<String, String> node5 = new HashMap<>();
        node5.put("name", "Redmi");
        node5.put("status", "intermittent");
        nodes.put("node5", node5);
        
        Map<String, String> node7 = new HashMap<>();
        node7.put("name", "Docker");
        node7.put("status", "planned");
        nodes.put("node7", node7);
        
        status.put("nodes", nodes);
        
        Map<String, Object> agents = new HashMap<>();
        try {
            Process process = Runtime.getRuntime().exec(new String[]{"crontab", "-l"});
            BufferedReader reader = new BufferedReader(new InputStreamReader(process.getInputStream()));
            String line;
            int count = 0;
            while ((line = reader.readLine()) != null) {
                if (!line.trim().startsWith("#") && !line.trim().isEmpty()) {
                    count++;
                }
            }
            agents.put("active_crons", count);
        } catch (Exception e) {
            agents.put("active_crons", "unknown");
        }
        status.put("agents", agents);
        
        Map<String, String> system = new HashMap<>();
        try {
            Process dfProcess = Runtime.getRuntime().exec(new String[]{"df", "-h", "/"});
            BufferedReader dfReader = new BufferedReader(new InputStreamReader(dfProcess.getInputStream()));
            String dfLine;
            while ((dfLine = dfReader.readLine()) != null) {
                if (dfLine.contains("/") && dfLine.contains("%")) {
                    String[] parts = dfLine.split("\\s+");
                    if (parts.length >= 5) {
                        system.put("disk_used", parts[4]);
                        break;
                    }
                }
            }
            
            Process freeProcess = Runtime.getRuntime().exec(new String[]{"free", "-h"});
            BufferedReader freeReader = new BufferedReader(new InputStreamReader(freeProcess.getInputStream()));
            String freeLine;
            while ((freeLine = freeReader.readLine()) != null) {
                if (freeLine.contains("Mem:")) {
                    String[] parts = freeLine.split("\\s+");
                    if (parts.length >= 3) {
                        system.put("ram_total", parts[1]);
                        system.put("ram_used", parts[2]);
                        break;
                    }
                }
            }
        } catch (Exception e) {
            // Ignore exceptions
        }
        status.put("system", system);
        
        return status;
    }

    public static String formatDailyStatus(Map<String, Object> status) {
        /** Formatiert täglichen Status */
        @SuppressWarnings("unchecked")
        Map<String, Map<String, String>> nodes = (Map<String, Map<String, String>>) status.get("nodes");
        long online = nodes.values().stream()
                .filter(node -> "online".equals(node.get("status")))
                .count();
        
        StringBuilder message = new StringBuilder();
        message.append("📊 **Täglicher Status-Report**\n");
        message.append("🗓️ ").append(LocalDateTime.now().format(DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm"))).append("\n\n");
        message.append("**🖥️ Nodes (").append(online).append("/5 online):**\n");
        
        for (Map.Entry<String, Map<String, String>> entry : nodes.entrySet()) {
            Map<String, String> info = entry.getValue();
            String emoji = "online".equals(info.get("status")) ? "🟢" : 
                          "offline".equals(info.get("status")) ? "🔴" : "🟡";
            message.append(emoji).append(" ").append(info.get("name")).append(": ").append(info.get("status"));
            if (info.containsKey("reason")) {
                message.append(" (").append(info.get("reason")).append(")");
            }
            message.append("\n");
        }
        
        message.append("\n**🤖 Agents:**\n");
        @SuppressWarnings("unchecked")
        Map<String, Object> agents = (Map<String, Object>) status.get("agents");
        message.append("Aktive Cron-Jobs: ").append(agents.get("active_crons")).append("\n");
        
        @SuppressWarnings("unchecked")
        Map<String, String> system = (Map<String, String>) status.get("system");
        if (system.containsKey("disk_used")) {
            message.append("\n**💾 System:**\n");
            message.append("Disk: ").append(system.get("disk_used")).append(" belegt\n");
            message.append("RAM: ").append(system.get("ram_used")).append(" / ").append(system.get("ram_total")).append("\n");
        }
        
        return message.toString();
    }

    public static String formatWeeklyStatus(Map<String, Object> status) {
        /** Formatiert wöchentlichen Status */
        StringBuilder message = new StringBuilder();
        message.append("📈 **Wöchentlicher Report**\n");
        message.append("📅 Woche ").append(LocalDateTime.now().format(DateTimeFormatter.ofPattern("VV"))).append(" - ").append(LocalDateTime.now().format(DateTimeFormatter.ofPattern("yyyy"))).append("\n\n");
        message.append("**Zusammenfassung:**\n");
        message.append("- 5 aktive Sub-Agents\n");
        message.append("- 11 Skills synchronisiert\n");
        message.append("- 3 neue Features implementiert\n\n");
        message.append("**Top-Ereignisse:**\n");
        message.append("1. ClawHub-Git Sync implementiert ✅\n");
        message.append("2. Node 3 Disk voll (95%) ⚠️\n");
        message.append("3. Channel-Status-Agent aktiviert 🆕\n\n");
        message.append("**Geplante Wartungen:**\n");
        message.append("- Node 3: Disk-Cleanup erforderlich\n");
        message.append("- Node 7: Docker-Setup ausstehend\n");
        return message.toString();
    }

    public static boolean sendToChannel(String message, String channelType, String channelId) {
        /** Sendet Nachricht an Channel */
        List<String> cmd = new ArrayList<>();
        if ("telegram".equals(channelType)) {
            cmd.addAll(Arrays.asList("openclaw", "message", "send", "--target", channelId, "--message", message));
        } else {
            log("Channel type " + channelType + " not implemented", "WARN");
            return false;
        }
        
        try {
            ProcessBuilder pb = new ProcessBuilder(cmd);
            Process process = pb.start();
            int exitCode = process.waitFor();
            if (exitCode == 0) {
                log("Message sent to " + channelType + " " + channelId);
                return true;
            } else {
                BufferedReader reader = new BufferedReader(new InputStreamReader(process.getErrorStream()));
                StringBuilder error = new StringBuilder();
                String line;
                while ((line = reader.readLine()) != null) {
                    error.append(line).append("\n");
                }
                log("Failed to send: " + error.toString(), "ERROR");
                return false;
            }
        } catch (Exception e) {
            log("Send error: " + e.getMessage(), "ERROR");
            return false;
        }
    }

    public static void main(String[] args) {
        /** Hauptfunktion */
        String type = null;
        String messageArg = null;
        String channel = "-1002381931352";
        boolean dryRun = false;
        
        for (int i = 0; i < args.length; i++) {
            if ("--type".equals(args[i]) && i + 1 < args.length) {
                type = args[++i];
            } else if ("--message".equals(args[i]) && i + 1 < args.length) {
                messageArg = args[++i];
            } else if ("--channel".equals(args[i]) && i + 1 < args.length) {
                channel = args[++i];
            } else if ("--dry-run".equals(args[i])) {
                dryRun = true;
            }
        }
        
        if (type == null) {
            System.err.println("Error: --type is required");
            System.exit(1);
            return;
        }
        
        log("Starting " + type + " status update");
        
        // Status sammeln
        Map<String, Object> status = getSystemStatus();
        
        // Message formatieren
        String message;
        switch (type) {
            case "daily":
                message = formatDailyStatus(status);
                break;
            case "weekly":
                message = formatWeeklyStatus(status);
                break;
            case "alert":
                message = "🚨 **ALERT**\n" + (messageArg != null ? messageArg : "Manual alert");
                break;
            default:
                System.err.println("Invalid type: " + type);
                System.exit(1);
                return;
        }
        
        // Senden oder Dry-Run
        if (dryRun) {
            System.out.println("\n--- DRY RUN ---");
            System.out.println(message);
            System.out.println("--- END ---");
        } else {
            sendToChannel(message, "telegram", channel);
        }
        
        log("Status update completed");
    }
}
