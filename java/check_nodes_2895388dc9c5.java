// abstraction-provenance: {"artifact_sha256": "ca869e6b1b6cfd40bc6df34e95aa3d070a386140578ada3711024f3bdb1169ce", "source_sha256": "5a841c728d9c1585b5c3191e88fdd38cf887a0d51560ce803b8c0172412bef3d", "target_language": "java"}
// check_nodes.py — portiert nach java
// Quelle: python, OpenClaw@gateway1:skills/multi-nodes-utils/scripts/check_nodes.py
// auch in: OpenClaw@gateway2:skills/multi-nodes-utils/scripts/check_nodes.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.util.*;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;

public class CheckNodes {
    
    // Node-Konfiguration (sollte aus config file geladen werden)
    private static final Map<String, Map<String, Object>> NODES = new HashMap<>();
    
    static {
        Map<String, Object> node1 = new HashMap<>();
        node1.put("always_available", true);
        node1.put("capacity", "medium");
        node1.put("priority", 2);
        node1.put("description", "Gateway-Master");
        NODES.put("node1", node1);
        
        Map<String, Object> node2 = new HashMap<>();
        node2.put("always_available", true);
        node2.put("capacity", "medium");
        node2.put("priority", 3);
        node2.put("description", "Stable Worker");
        NODES.put("node2", node2);
        
        Map<String, Object> node3 = new HashMap<>();
        node3.put("always_available", false);
        node3.put("capacity", "medium");
        node3.put("priority", 4);
        node3.put("description", "Bald verfügbar (nach Reorganisation)");
        NODES.put("node3", node3);
        
        Map<String, Object> node5 = new HashMap<>();
        node5.put("always_available", false);
        node5.put("capacity", "low");
        node5.put("priority", 5);
        node5.put("device", "Redmi Note 11S");
        node5.put("description", "Mobile (bei Internet verfügbar)");
        NODES.put("node5", node5);
        
        Map<String, Object> node7 = new HashMap<>();
        node7.put("always_available", true);
        node7.put("capacity", "high");
        node7.put("priority", 1);
        node7.put("description", "Docker Hauptarbeitspferd (bald verfügbar)");
        NODES.put("node7", node7);
    }
    
    static class NodeStatus {
        String id;
        boolean online;
        boolean available;
        String response;
        
        NodeStatus(String id, boolean online, boolean available, String response) {
            this.id = id;
            this.online = online;
            this.available = available;
            this.response = response;
        }
    }
    
    public static NodeStatus checkNodeStatus(String nodeId) {
        /**Prüft Status eines einzelnen Nodes*/
        try {
            ProcessBuilder pb = new ProcessBuilder("openclaw", "nodes", "status", nodeId);
            Process process = pb.start();
            
            if (!process.waitFor(5, java.util.concurrent.TimeUnit.SECONDS)) {
                process.destroyForcibly();
                return new NodeStatus(nodeId, false, (Boolean) NODES.get(nodeId).get("always_available"), "Timeout");
            }
            
            int exitCode = process.exitValue();
            String output = readProcessOutput(process.getInputStream());
            
            boolean isOnline = exitCode == 0 && 
                (output.toLowerCase().contains("online") || 
                 output.toLowerCase().contains("active"));
            
            return new NodeStatus(nodeId, isOnline, (Boolean) NODES.get(nodeId).get("always_available"), 
                                output.isEmpty() ? "No response" : output.substring(0, Math.min(100, output.length())));
                                
        } catch (Exception e) {
            return new NodeStatus(nodeId, false, (Boolean) NODES.get(nodeId).get("always_available"), "Error: " + e.getMessage());
        }
    }
    
    private static String readProcessOutput(InputStream inputStream) throws IOException {
        StringBuilder sb = new StringBuilder();
        BufferedReader reader = new BufferedReader(new InputStreamReader(inputStream));
        String line;
        while ((line = reader.readLine()) != null) {
            sb.append(line).append("\n");
        }
        return sb.toString().trim();
    }
    
    public static void printTable(List<NodeStatus> nodesStatus) {
        /**Gibt Node-Status als Tabelle aus*/
        System.out.println("\n" + "=".repeat(90));
        System.out.printf("%-8s %-12s %-12s %-10s %-10s %s%n", "Node", "Status", "Verfügbar", "Kapazität", "Priorität", "Gerät/Beschreibung");
        System.out.println("=".repeat(90));
        
        for (NodeStatus status : nodesStatus) {
            String nodeId = status.id;
            Map<String, Object> config = NODES.get(nodeId);
            
            String statusIcon = status.online ? "🟢 Online" : "🔴 Offline";
            String availIcon = status.available ? "✅ Immer" : "📱 Bedingt";
            String capacity = (String) config.getOrDefault("capacity", "unknown");
            Object priorityObj = config.get("priority");
            String priority = priorityObj != null ? priorityObj.toString() : "-";
            String device = (String) config.getOrDefault("device", config.getOrDefault("description", ""));
            
            System.out.printf("%-8s %-12s %-12s %-10s %-10s %s%n", nodeId, statusIcon, availIcon, capacity, priority, device);
        }
        
        System.out.println("=".repeat(90));
        System.out.println("\nGeprüft am: " + LocalDateTime.now().format(DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm:ss")));
    }
    
    public static void printJson(List<NodeStatus> nodesStatus) {
        /**Gibt Node-Status als JSON aus*/
        Map<String, Object> output = new HashMap<>();
        output.put("timestamp", LocalDateTime.now().toString());
        
        Map<String, Map<String, Object>> nodesMap = new HashMap<>();
        for (NodeStatus status : nodesStatus) {
            Map<String, Object> nodeInfo = new HashMap<>();
            nodeInfo.put("status", Map.of(
                "id", status.id,
                "online", status.online,
                "available", status.available,
                "response", status.response
            ));
            nodeInfo.put("config", NODES.get(status.id));
            nodesMap.put(status.id, nodeInfo);
        }
        output.put("nodes", nodesMap);
        
        System.out.println(toJson(output));
    }
    
    private static String toJson(Map<String, Object> map) {
        StringBuilder sb = new StringBuilder();
        sb.append("{\n");
        for (Map.Entry<String, Object> entry : map.entrySet()) {
            sb.append("  \"").append(entry.getKey()).append("\": ");
            if (entry.getValue() instanceof String) {
                sb.append("\"").append(entry.getValue()).append("\"");
            } else if (entry.getValue() instanceof Map) {
                sb.append(toJson((Map<String, Object>) entry.getValue()));
            } else {
                sb.append(entry.getValue().toString());
            }
            sb.append(",\n");
        }
        if (sb.length() > 2) {
            sb.setLength(sb.length() - 2); // Entferne das letzte Komma und Zeilenumbruch
        }
        sb.append("\n}");
        return sb.toString();
    }
    
    private static String toJson(Map<String, Object> map, int indent) {
        StringBuilder sb = new StringBuilder();
        sb.append("{\n");
        String spaces = "  ".repeat(indent + 1);
        for (Map.Entry<String, Object> entry : map.entrySet()) {
            sb.append(spaces).append("\"").append(entry.getKey()).append("\": ");
            if (entry.getValue() instanceof String) {
                sb.append("\"").append(entry.getValue()).append("\"");
            } else if (entry.getValue() instanceof Map) {
                sb.append(toJson((Map<String, Object>) entry.getValue(), indent + 1));
            } else if (entry.getValue() instanceof Integer) {
                sb.append(entry.getValue().toString());
            } else if (entry.getValue() instanceof Boolean) {
                sb.append(entry.getValue().toString());
            } else {
                sb.append("\"").append(entry.getValue().toString()).append("\"");
            }
            sb.append(",\n");
        }
        if (sb.length() > 2 + indent * 2) {
            sb.setLength(sb.length() - 2); // Entferne das letzte Komma und Zeilenumbruch
        }
        sb.append("\n").append("  ".repeat(indent)).append("}");
        return sb.toString();
    }
    
    public static void main(String[] args) {
        String format = "table";
        String saveFile = null;
        
        // Einfache Argumentverarbeitung
        for (int i = 0; i < args.length; i++) {
            if (args[i].equals("--format") || args[i].equals("-f")) {
                if (i + 1 < args.length) {
                    format = args[++i];
                }
            } else if (args[i].equals("--save") || args[i].equals("-s")) {
                if (i + 1 < args.length) {
                    saveFile = args[++i];
                }
            }
        }
        
        System.out.println("🔍 Prüfe Node-Status...");
        
        // Prüfe alle Nodes
        List<NodeStatus> nodesStatus = new ArrayList<>();
        List<String> sortedNodeIds = new ArrayList<>(NODES.keySet());
        Collections.sort(sortedNodeIds);
        
        for (String nodeId : sortedNodeIds) {
            System.out.print("  → " + nodeId + "... ");
            NodeStatus status = checkNodeStatus(nodeId);
            nodesStatus.add(status);
            System.out.println(status.online ? "✓" : "✗");
        }
        
        // Ausgabe
        if ("table".equals(format)) {
            printTable(nodesStatus);
        } else {
            printJson(nodesStatus);
        }
        
        // Speichern
        if (saveFile != null) {
            try (PrintWriter writer = new PrintWriter(new FileWriter(saveFile))) {
                Map<String, Object> output = new HashMap<>();
                output.put("timestamp", LocalDateTime.now().toString());
                
                Map<String, NodeStatus> nodesMap = new HashMap<>();
                for (NodeStatus status : nodesStatus) {
                    nodesMap.put(status.id, status);
                }
                output.put("nodes", nodesMap);
                
                writer.println(toJson(output));
                System.out.println("\n💾 Gespeichert: " + saveFile);
            } catch (IOException e) {
                System.err.println("Fehler beim Speichern: " + e.getMessage());
            }
        }
        
        // Zusammenfassung
        long onlineCount = nodesStatus.stream().filter(s -> s.online).count();
        System.out.println("\n📊 Zusammenfassung: " + onlineCount + "/" + nodesStatus.size() + " Nodes online");
    }
}
