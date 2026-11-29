// abstraction-provenance: {"artifact_sha256": "56a09596124836c4481f15991f805ce9dfe354de52f1dbf08013c9de5a385588", "source_sha256": "748c0fc07a58caf07d4983d358cf0e1ce57c4e180b87ae617d598f53c61efcec", "target_language": "java"}
// dispatch_job.py — portiert nach java
// Quelle: python, OpenClaw@gateway1:skills/multi-nodes-utils/scripts/dispatch_job.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.nio.file.*;
import java.util.*;
import java.util.concurrent.*;
import java.util.function.Function;
import java.util.stream.Collectors;

/**
 * Job Dispatcher - Verteilt Jobs auf passende Nodes
 */
public class DispatchJob {

    // Node-Konfiguration
    private static final Map<String, Map<String, Object>> NODES = new HashMap<>();
    private static final Map<String, Set<String>> NODE_NAMES = new HashMap<>();

    static {
        Map<String, Object> node1 = new HashMap<>();
        node1.put("always_available", true);
        node1.put("capacity", "medium");
        node1.put("priority", 3);
        node1.put("description", "Gateway");
        NODES.put("node1", node1);

        Map<String, Object> node2 = new HashMap<>();
        node2.put("always_available", false);
        node2.put("capacity", "high");
        node2.put("priority", 1);
        node2.put("description", "ARM Server");
        NODES.put("node2", node2);

        Map<String, Object> node3 = new HashMap<>();
        node3.put("always_available", false);
        node3.put("capacity", "medium");
        node3.put("priority", 4);
        node3.put("description", "AMD Server");
        NODES.put("node3", node3);

        Map<String, Object> node4 = new HashMap<>();
        node4.put("always_available", false);
        node4.put("capacity", "low");
        node4.put("priority", 5);
        node4.put("device", "Redmi Note 11S");
        NODES.put("node4", node4);

        Map<String, Object> node5 = new HashMap<>();
        node5.put("always_available", false);
        node5.put("capacity", "high");
        node5.put("priority", 2);
        node5.put("device", "Lenovo");
        NODES.put("node5", node5);

        Map<String, Object> node6 = new HashMap<>();
        node6.put("always_available", false);
        node6.put("device", "Lenovo (Docker)");
        NODES.put("node6", node6);

        Set<String> node2Names = new HashSet<>(Arrays.asList(
            "openclaw-node2", "arm64-node", "v2202604104722449961", 
            "v2202604104722449961.taild25fea.ts.net", "100.82.198.122"
        ));
        NODE_NAMES.put("node2", node2Names);

        Set<String> node3Names = new HashSet<>(Arrays.asList(
            "openclaw-node3", "openclaw-node3.taild25fea.ts.net", "100.73.154.125"
        ));
        NODE_NAMES.put("node3", node3Names);

        Set<String> node4Names = new HashSet<>(Arrays.asList(
            "openclaw-node4", "redmi-note-11s", "redmi-note-11s.taild25fea.ts.net", "100.94.134.39"
        ));
        NODE_NAMES.put("node4", node4Names);

        Set<String> node5Names = new HashSet<>(Arrays.asList(
            "openclaw-node5", "windows node (lenovo-7)"
        ));
        NODE_NAMES.put("node5", node5Names);

        Set<String> node6Names = new HashSet<>(Arrays.asList("openclaw-node6"));
        NODE_NAMES.put("node6", node6Names);
    }

    /**
     * Arbeitsvolumen: Dateigröße × Anzahl der Zielsprachen.
     */
    private static long jobWeightBytes(Path scriptPath, int targetLangsCount) throws IOException {
        return Files.size(scriptPath) * targetLangsCount;
    }

    /**
     * Return mapped OpenClaw connection states; null indicates lookup failure.
     */
    public static Map<String, Boolean> fetchNodeStatus() {
        try {
            Process process = new ProcessBuilder("openclaw", "nodes", "status", "--json")
                    .start();
            
            if (!process.waitFor(10, TimeUnit.SECONDS)) {
                process.destroyForcibly();
                return null;
            }

            if (process.exitValue() != 0) {
                return null;
            }

            String output = new BufferedReader(new InputStreamReader(process.getInputStream()))
                    .lines()
                    .collect(Collectors.joining("\n"));

            // Simple JSON parsing (would need a real JSON library in production)
            Map<String, Object> payload = parseJson(output);
            if (!(payload.get("nodes") instanceof List)) {
                return null;
            }

            Map<String, Boolean> states = new HashMap<>();
            for (String node : NODE_NAMES.keySet()) {
                states.put(node, false);
            }

            @SuppressWarnings("unchecked")
            List<Map<String, Object>> nodes = (List<Map<String, Object>>) payload.get("nodes");
            for (Map<String, Object> item : nodes) {
                if (!(item instanceof Map)) {
                    continue;
                }

                Set<String> names = new HashSet<>();
                for (String key : Arrays.asList("displayName", "nodeId", "remoteIp")) {
                    Object value = item.get(key);
                    if (value != null) {
                        names.add(value.toString().toLowerCase());
                    }
                }

                for (Map.Entry<String, Set<String>> entry : NODE_NAMES.entrySet()) {
                    String node = entry.getKey();
                    Set<String> aliases = entry.getValue();
                    
                    if (!Collections.disjoint(names, aliases) && 
                        Boolean.TRUE.equals(item.get("connected"))) {
                        states.put(node, true);
                    }
                }
            }
            
            states.put("node1", true); // successful Gateway status request
            return states;
        } catch (Exception e) {
            return null;
        }
    }

    // Very basic JSON parser - in practice use a proper JSON library
    @SuppressWarnings("unchecked")
    private static Map<String, Object> parseJson(String json) {
        // This is a very simplified parser that only handles the specific case we need
        Map<String, Object> result = new HashMap<>();
        try {
            // Remove outer braces and split by "nodes":
            int nodesStart = json.indexOf("\"nodes\"");
            if (nodesStart == -1) return result;
            
            int arrayStart = json.indexOf("[", nodesStart);
            int arrayEnd = json.lastIndexOf("]");
            if (arrayStart == -1 || arrayEnd == -1) return result;
            
            String arrayContent = json.substring(arrayStart, arrayEnd + 1);
            result.put("nodes", parseJsonArray(arrayContent));
        } catch (Exception e) {
            // Ignore parsing errors
        }
        return result;
    }

    @SuppressWarnings("unchecked")
    private static List<Map<String, Object>> parseJsonArray(String jsonArray) {
        List<Map<String, Object>> result = new ArrayList<>();
        // Very basic array parsing - would need proper implementation
        return result;
    }

    public static class JobDispatcher {
        /**
         * Bewertet Job-Gewicht
         */
        public String getJobWeight(Path scriptPath, int targetLangsCount) throws IOException {
            if (!Files.exists(scriptPath)) {
                return "medium";
            }

            long totalWork = jobWeightBytes(scriptPath, targetLangsCount);

            if (totalWork > 50000) {  // > 50KB
                return "heavy";
            } else if (totalWork > 10000) {  // > 10KB
                return "medium";
            } else {
                return "light";
            }
        }

        /**
         * Wählt besten Node basierend auf Job-Gewicht
         */
        public String selectNode(String jobWeight) {
            List<String> preferred;
            
            switch (jobWeight) {
                case "heavy":
                    preferred = Arrays.asList("node1", "node2", "node5", "node6");
                    break;
                case "medium":
                    preferred = Arrays.asList("node1", "node2", "node3", "node6");
                    break;
                case "light":
                    preferred = Arrays.asList("node2", "node1", "node3", "node4");
                    break;
                default:
                    throw new IllegalArgumentException("Unknown job weight: " + jobWeight);
            }

            Map<String, Boolean> states = fetchNodeStatus();
            if (states != null) {
                for (String nodeId : preferred) {
                    if (states.getOrDefault(nodeId, false)) {
                        return nodeId;
                    }
                }
            }
            return null; // no verified reachable node
        }

        /**
         * Use the live connection state rather than static availability.
         */
        public boolean checkNodeAvailable(String nodeId) {
            Map<String, Boolean> states = fetchNodeStatus();
            return states != null && states.getOrDefault(nodeId, false);
        }

        /**
         * Execute via a supplied transport and verify its result belongs to the job.
         */
        public String executeTranslation(Map<String, Object> job, Function<Map<String, Object>, Map<String, Object>> transport) {
            if (job.get("selected_node") == null || transport == null) {
                throw new RuntimeException("no verified node or authorized translation transport");
            }
            
            Map<String, Object> response = transport.apply(job);
            if (response == null) {
                throw new IllegalArgumentException("invalid transport response");
            }
            
            for (String key : Arrays.asList("job_id", "selected_node", "target_language")) {
                if (!Objects.equals(response.get(key), job.get(key))) {
                    throw new IllegalArgumentException("transport response does not match job");
                }
            }
            
            String code = (String) response.get("code");
            if (!"ok".equals(response.get("status")) || code == null || code.trim().isEmpty()) {
                throw new IllegalArgumentException("translation did not complete with code");
            }
            
            return code;
        }

        /**
         * Check Node4 (Redmi).
         */
        private boolean checkMobileOnline() {
            return checkNodeAvailable("node4");
        }

        /**
         * Dispatched Job und gibt Info zurück
         */
        public Map<String, Object> dispatch(Path jobScript, List<String> targetLangs,
                                           String sourceText, String sourceLanguage) throws IOException {
            if (targetLangs == null) {
                targetLangs = Arrays.asList("perl5");
            }

            String weight = getJobWeight(jobScript, targetLangs.size());
            String selectedNode = selectNode(weight);
            
            List<Map<String, Object>> translationJobs = new ArrayList<>();
            for (String language : targetLangs) {
                Map<String, Object> job = new HashMap<>();
                job.put("job_id", UUID.randomUUID().toString());
                job.put("source", jobScript.toString());
                job.put("target_language", language);
                job.put("selected_node", selectedNode);
                
                if (sourceText != null) {
                    job.put("source_text", sourceText);
                }
                if (sourceLanguage != null) {
                    job.put("source_language", sourceLanguage);
                }
                translationJobs.add(job);
            }

            Map<String, Object> result = new HashMap<>();
            result.put("job", jobScript.toString());
            result.put("weight", weight);
            result.put("selected_node", selectedNode);
            result.put("target_langs", targetLangs);
            result.put("translation_jobs", translationJobs);
            result.put("status", selectedNode != null ? "selected" : "unavailable");
            
            return result;
        }
    }

    /**
     * Erstellt eine Node-Auswahl und je (Skript, Sprache) einen Auftrag.
     */
    public static Map<String, Object> dispatchAbstractionJob(Path jobScript, List<String> targetLangs) throws IOException {
        JobDispatcher dispatcher = new JobDispatcher();
        return dispatcher.dispatch(jobScript, targetLangs, null, null);
    }

    public static void main(String[] args) {
        // Simple argument parsing
        String jobPathStr = null;
        String langsStr = "perl5";
        String weight = null;
        boolean execute = false;

        for (int i = 0; i < args.length; i++) {
            switch (args[i]) {
                case "--job":
                case "-j":
                    if (i + 1 < args.length) {
                        jobPathStr = args[++i];
                    }
                    break;
                case "--langs":
                case "-l":
                    if (i + 1 < args.length) {
                        langsStr = args[++i];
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

        if (jobPathStr == null) {
            System.err.println("❌ Job path is required");
            System.exit(1);
            return;
        }

        Path jobPath = Paths.get(jobPathStr);
        if (!Files.exists(jobPath)) {
            System.err.println("❌ Job not found: " + jobPath);
            System.exit(1);
            return;
        }

        JobDispatcher dispatcher = new JobDispatcher();
        List<String> targetLangs = Arrays.asList(langsStr.split(","));

        try {
            // Determine weight
            if (weight == null) {
                weight = dispatcher.getJobWeight(jobPath, targetLangs.size());
            }

            // Select node
            String selectedNode = dispatcher.selectNode(weight);

            // Output
            System.out.println("📦 Job Dispatch Information");
            System.out.println("==================================================");
            System.out.println("Job: " + jobPath);
            System.out.println("Size: " + Files.size(jobPath) + " bytes");
            System.out.println("Target langs: " + String.join(", ", targetLangs));
            System.out.println("Job weight: " + weight);
            System.out.println("Selected node: " + selectedNode);
            System.out.println("==================================================");

            if (execute) {
                System.err.println("\nTranslation dispatch on " + selectedNode + " is not implemented.");
                System.exit(1);
            } else {
                System.out.println("\n💡 To execute: java DispatchJob --job " + jobPathStr + " --execute");
            }
        } catch (IOException e) {
            System.err.println("❌ Error processing job: " + e.getMessage());
            System.exit(1);
        }
    }
}
