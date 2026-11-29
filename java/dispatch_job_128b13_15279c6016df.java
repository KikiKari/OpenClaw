// abstraction-provenance: {"artifact_sha256": "4ab9479517b373eab969f964e4ecc8742d5434992033e2e8eeda3819a65bf82e", "source_sha256": "128b137e5c7d86f81ea7fdb61718540c70e4ed38de4430ae6a23a5739962c024", "target_language": "java"}
// dispatch_job.py — portiert nach java
// Quelle: python, OpenClaw@gateway2:skills/multi-nodes-utils/scripts/dispatch_job.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

import java.io.BufferedReader;
import java.io.File;
import java.io.IOException;
import java.io.InputStreamReader;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.*;

/**
 * Job Dispatcher - Verteilt Jobs auf passende Nodes
 */
public class DispatchJob {

    // Node-Konfiguration
    private static final Map<String, Map<String, Object>> NODES = new HashMap<>();

    static {
        Map<String, Object> node1 = new HashMap<>();
        node1.put("always_available", true);
        node1.put("capacity", "medium");
        node1.put("priority", 2);
        NODES.put("node1", node1);

        Map<String, Object> node2 = new HashMap<>();
        node2.put("always_available", true);
        node2.put("capacity", "medium");
        node2.put("priority", 3);
        NODES.put("node2", node2);

        Map<String, Object> node3 = new HashMap<>();
        node3.put("always_available", false);
        node3.put("capacity", "medium");
        node3.put("priority", 4);
        NODES.put("node3", node3);

        Map<String, Object> node5 = new HashMap<>();
        node5.put("always_available", false);
        node5.put("capacity", "low");
        node5.put("priority", 5);
        node5.put("device", "Redmi Note 11S");
        NODES.put("node5", node5);

        Map<String, Object> node7 = new HashMap<>();
        node7.put("always_available", true);
        node7.put("capacity", "high");
        node7.put("priority", 1);
        NODES.put("node7", node7);
    }

    public static class JobDispatcher {
        /** Bewertet Job-Gewicht */
        public String getJobWeight(Path scriptPath, int targetLangsCount) {
            if (!Files.exists(scriptPath)) {
                return "medium";
            }

            try {
                long scriptSize = Files.size(scriptPath);
                long totalWork = scriptSize * targetLangsCount;

                if (totalWork > 50000) {  // > 50KB
                    return "heavy";
                } else if (totalWork > 10000) {  // > 10KB
                    return "medium";
                } else {
                    return "light";
                }
            } catch (IOException e) {
                return "medium";
            }
        }

        /** Wählt besten Node basierend auf Job-Gewicht */
        public String selectNode(String jobWeight) {
            List<String> preferred;

            if ("heavy".equals(jobWeight)) {
                // Schwere Jobs → Node 7 (Docker), dann Node 2, dann Node 1
                preferred = Arrays.asList("node7", "node2", "node1");
            } else if ("medium".equals(jobWeight)) {
                // Mittlere Jobs → Stable Nodes
                preferred = Arrays.asList("node2", "node1", "node7");
            } else {  // light
                // Leichte Jobs → Mobile/verfügbare Nodes
                preferred = Arrays.asList("node5", "node1", "node2");
            }

            // Prüfe Verfügbarkeit
            for (String nodeId : preferred) {
                if (checkNodeAvailable(nodeId)) {
                    return nodeId;
                }
            }

            // Fallback
            return "node1";
        }

        /** Prüft ob Node erreichbar ist */
        public boolean checkNodeAvailable(String nodeId) {
            if (!NODES.containsKey(nodeId)) {
                return false;
            }

            Map<String, Object> node = NODES.get(nodeId);

            // Nicht immer-verfügbare Nodes nur wenn explizit requested
            Boolean alwaysAvailable = (Boolean) node.getOrDefault("always_available", false);
            if (!alwaysAvailable) {
                // Für light-jobs prüfen wir ob online
                if ("node5".equals(nodeId)) {  // Redmi
                    return checkMobileOnline();
                }
                return false;
            }

            // Für immer-verfügbare Nodes: prüfe ob wirklich online
            try {
                ProcessBuilder pb = new ProcessBuilder("openclaw", "nodes", "status", nodeId);
                Process process = pb.start();
                process.waitFor();
                return process.exitValue() == 0;
            } catch (Exception e) {
                return alwaysAvailable;
            }
        }

        /** Prüft ob Redmi (Node 5) Internet hat */
        private boolean checkMobileOnline() {
            try {
                ProcessBuilder pb = new ProcessBuilder("openclaw", "nodes", "status", "node5");
                Process process = pb.start();
                process.waitFor();

                StringBuilder output = new StringBuilder();
                try (BufferedReader reader = new BufferedReader(new InputStreamReader(process.getInputStream()))) {
                    String line;
                    while ((line = reader.readLine()) != null) {
                        output.append(line.toLowerCase());
                    }
                }

                return process.exitValue() == 0 && output.toString().contains("online");
            } catch (Exception e) {
                return false;
            }
        }

        /** Dispatched Job und gibt Info zurück */
        public Map<String, Object> dispatch(Path jobScript, List<String> targetLangs) {
            if (targetLangs == null) {
                targetLangs = Arrays.asList("perl5");
            }

            String weight = getJobWeight(jobScript, targetLangs.size());
            String selectedNode = selectNode(weight);

            Map<String, Object> result = new HashMap<>();
            result.put("job", jobScript.toString());
            result.put("weight", weight);
            result.put("selected_node", selectedNode);
            result.put("target_langs", targetLangs);
            result.put("status", "dispatched");

            return result;
        }
    }

    public static void main(String[] args) {
        // Simple argument parsing
        String jobPath = null;
        String langs = "perl5";
        String weight = null;
        boolean execute = false;

        for (int i = 0; i < args.length; i++) {
            switch (args[i]) {
                case "--job":
                case "-j":
                    if (i + 1 < args.length) {
                        jobPath = args[++i];
                    }
                    break;
                case "--langs":
                case "-l":
                    if (i + 1 < args.length) {
                        langs = args[++i];
                    }
                    break;
                case "--weight":
                case "-w":
                    if (i + 1 < args.length) {
                        weight = args[++i];
                    }
                    break;
                case "--execute":
                case "-x":
                    execute = true;
                    break;
            }
        }

        if (jobPath == null) {
            System.err.println("❌ Job path is required");
            System.exit(1);
            return;
        }

        File jobFile = new File(jobPath);
        if (!jobFile.exists()) {
            System.err.println("❌ Job not found: " + jobPath);
            System.exit(1);
            return;
        }

        JobDispatcher dispatcher = new JobDispatcher();
        List<String> targetLangs = Arrays.asList(langs.split(","));

        // Determine weight
        if (weight == null) {
            weight = dispatcher.getJobWeight(jobFile.toPath(), targetLangs.size());
        }

        // Select node
        String selectedNode = dispatcher.selectNode(weight);

        // Output
        System.out.println("📦 Job Dispatch Information");
        System.out.println("==================================================");
        System.out.println("Job: " + jobPath);
        System.out.println("Size: " + jobFile.length() + " bytes");
        System.out.println("Target langs: " + String.join(", ", targetLangs));
        System.out.println("Job weight: " + weight);
        System.out.println("Selected node: " + selectedNode);
        System.out.println("==================================================");

        if (execute) {
            System.out.println("\n🚀 Executing on " + selectedNode + "...");
            // TODO: Implement remote execution
            System.out.println("(Remote execution not yet implemented)");
        } else {
            System.out.println("\n💡 To execute: java DispatchJob --job " + jobPath + " --execute");
        }
    }
}
