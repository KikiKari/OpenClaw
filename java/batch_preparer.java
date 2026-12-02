// abstraction-provenance: {"artifact_sha256": "76df65dc2673e43cb90336a516ed5d612f76418b8c14e3559f4802478d4b299a", "source_sha256": "1b3d4270ebf1e5e7b0b5c73ef171b82d09fdbe43acc20a1e2f8a8359f379ef7a", "target_language": "java"}
// batch_preparer.py — portiert nach java
// Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_preparer.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.net.*;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.util.*;
import java.util.concurrent.*;
import java.util.stream.Collectors;

/**
 * Prepare authenticated, content-checked Gateway translation jobs.
 */
public class BatchPreparer {

    private static final Path SCRIPTS = Paths.get("/home/openclaw/.openclaw/workspace/skills/script-abstractions-manager/scripts");
    
    // These would need to be implemented based on your specific requirements
    private static final Map<String, Object> QUELLSPRACHEN = new HashMap<>();
    private static final int MAX_BYTES = 1000000; // Example value
    private static final Map<String, Map<String, String>> ZIELSPRACHEN = new HashMap<>();
    private static final Set<String> MODELLE = new HashSet<>();

    public static class SourceExcluded extends Exception {
        public final String reason;
        
        public SourceExcluded(String reason) {
            super("source contains excluded credentials".equals(reason) ? 
                  "source contains excluded credentials" : reason);
            this.reason = reason;
        }
    }

    public static void main(String[] args) {
        // Main method would need implementation based on how you want to call this
    }

    private static Object loadManager() {
        // This is a simplified version - Python's importlib equivalent in Java
        // would require more complex reflection or dynamic compilation
        return new Object(); // Placeholder
    }

    private static String fetchSource(Map<String, Object> item, String token, Object manager) 
            throws SourceExcluded, IOException, NoSuchAlgorithmException {
        
        String path = URLEncoder.encode((String)item.get("source_path"), StandardCharsets.UTF_8.toString());
        String query = "ref=" + URLEncoder.encode((String)item.get("source_commit"), StandardCharsets.UTF_8.toString());
        
        // This would need to be implemented with HTTP client
        String data = apiJson("/repos/" + item.get("source_repository") + "/contents/" + path + "?" + query, token);
        
        // Parse JSON response (would need a JSON library like Jackson or Gson)
        Map<String, Object> parsedData = parseJson(data); // Placeholder
        
        if (!"file".equals(parsedData.get("type")) || !"base64".equals(parsedData.get("encoding"))) {
            throw new IllegalArgumentException("source content unavailable");
        }
        
        String content = (String)parsedData.get("content");
        byte[] raw = Base64.getDecoder().decode(content);
        
        MessageDigest digest = MessageDigest.getInstance("SHA-256");
        String sha256hex = bytesToHex(digest.digest(raw));
        
        if (!sha256hex.equals(item.get("source_sha256"))) {
            throw new IllegalArgumentException("source identity mismatch");
        }
        
        String suffix = getFileExtension((String)item.get("source_path")).toLowerCase();
        if (!Objects.equals(QUELLSPRACHEN.get(suffix), item.get("source_language"))) {
            throw new IllegalArgumentException("source language mismatch");
        }
        
        // These classes would need to be implemented
        ArtifactEvidence evidence = new ArtifactEvidence(
            (String)item.get("source_repository"),
            (String)item.get("source_path"),
            (String)item.get("source_commit"),
            (String)item.get("source_sha256"),
            "source_contains_credentials"
        );
        
        if (raw.length > MAX_BYTES) {
            ArtifactEvidence large = new ArtifactEvidence(
                evidence.repository, evidence.path, evidence.commitSha, evidence.contentSha256, "source_too_large"
            );
            try (ObservationQueueConnection db = connect()) {
                assessSourceExclusion(db, large);
            }
            throw new SourceExcluded("source_too_large");
        }
        
        boolean raiseAfterCommit = false;
        try (ObservationQueueConnection db = connect()) {
            if (isCredentialSourceExcluded(db, evidence)) {
                throw new SourceExcluded("source_contains_credentials");
            }
            if (enthaeltZugangsdaten(raw)) { // This method needs implementation
                excludeCredentialSource(db, evidence);
                raiseAfterCommit = true;
            }
        }
        
        if (raiseAfterCommit) {
            throw new SourceExcluded("source_contains_credentials");
        }
        
        String text;
        try {
            text = new String(raw, StandardCharsets.UTF_8);
        } catch (Exception e) {
            ArtifactEvidence invalid = new ArtifactEvidence(
                evidence.repository, evidence.path, evidence.commitSha, evidence.contentSha256, "source_invalid_utf8"
            );
            try (ObservationQueueConnection db = connect()) {
                assessSourceExclusion(db, invalid);
            }
            throw new SourceExcluded("source_invalid_utf8");
        }
        
        if (text.trim().isEmpty()) {
            ArtifactEvidence empty = new ArtifactEvidence(
                evidence.repository, evidence.path, evidence.commitSha, evidence.contentSha256, "source_empty"
            );
            try (ObservationQueueConnection db = connect()) {
                assessSourceExclusion(db, empty);
            }
            throw new SourceExcluded("source_empty");
        }
        
        return text;
    }

    public static List<Map<String, Object>> prepare(Map<String, Object> manifest, String token, Transport transport) 
            throws Exception {
        
        validateJobs((List<Map<String, Object>>)manifest.get("jobs"), (Integer)manifest.get("count"));
        Object manager = loadManager();
        Map<String, Object> available = transport.available();
        Map<String, Object> nodeIds = (Map<String, Object>)available.get("node_ids");
        
        if (!(nodeIds instanceof Map)) {
            throw new IllegalArgumentException("node identities unavailable");
        }
        
        Map<String, Integer> free = nodeSpeicherstatus(); // This method needs implementation
        
        Map<String, List<Map<String, Object>>> grouped = new HashMap<>();
        for (Map<String, Object> item : (List<Map<String, Object>>)manifest.get("jobs")) {
            String identity = String.format("%s:%s:%s:%s:%s",
                item.get("source_repository"),
                item.get("source_commit"),
                item.get("source_path"),
                item.get("source_sha256"),
                item.get("source_language")
            );
            grouped.computeIfAbsent(identity, k -> new ArrayList<>()).add(item);
        }
        
        List<Map<String, Object>> jobs = new ArrayList<>();
        Map<String, Integer> assigned = new HashMap<>();
        
        List<List<Map<String, Object>>> groups = new ArrayList<>(grouped.values());
        List<Pair<String, SourceExcluded>> checked = new ArrayList<>();
        
        if (!groups.isEmpty()) {
            ExecutorService executor = Executors.newFixedThreadPool(Math.min(4, groups.size()));
            List<Future<Pair<String, SourceExcluded>>> futures = new ArrayList<>();
            
            for (List<Map<String, Object>> items : groups) {
                futures.add(executor.submit(() -> {
                    try {
                        return new Pair<>(fetchSource(items.get(0), token, manager), null);
                    } catch (SourceExcluded error) {
                        return new Pair<>(null, error);
                    }
                }));
            }
            
            for (Future<Pair<String, SourceExcluded>> future : futures) {
                checked.add(future.get());
            }
            
            executor.shutdown();
        }
        
        Iterator<List<Map<String, Object>>> groupsIter = groups.iterator();
        Iterator<Pair<String, SourceExcluded>> checkedIter = checked.iterator();
        
        while (groupsIter.hasNext() && checkedIter.hasNext()) {
            List<Map<String, Object>> items = groupsIter.next();
            Pair<String, SourceExcluded> result = checkedIter.next();
            String text = result.first;
            SourceExcluded error = result.second;
            
            if (error != null) {
                for (Map<String, Object> item : items) {
                    String attemptId = generateUuid5(String.format("openclaw-actions:%s:%s:%s",
                        manifest.get("run_id"),
                        manifest.get("run_attempt"),
                        item.get("job_id")
                    ));
                    Map<String, Object> job = new HashMap<>(item);
                    job.put("attempt_id", attemptId);
                    job.put("excluded_reason", error.reason);
                    jobs.add(job);
                }
                continue;
            }
            
            Set<String> permitted = zielsprachenFuer((String)items.get(0).get("source_language"), text); // This method needs implementation
            List<Map<String, Object>> eligibleItems = new ArrayList<>();
            
            for (Map<String, Object> item : items) {
                if (permitted.contains(item.get("target_language"))) {
                    eligibleItems.add(item);
                    continue;
                }
                
                ArtifactEvidence evidence = new ArtifactEvidence(
                    (String)item.get("source_repository"),
                    (String)item.get("source_path"),
                    (String)item.get("source_commit"),
                    (String)item.get("source_sha256"),
                    "source_target_ineligible"
                );
                
                try (ObservationQueueConnection db = connect()) {
                    assessSourceExclusion(db, evidence);
                }
                
                String attemptId = generateUuid5(String.format("openclaw-actions:%s:%s:%s",
                    manifest.get("run_id"),
                    manifest.get("run_attempt"),
                    item.get("job_id")
                ));
                
                Map<String, Object> job = new HashMap<>(item);
                job.put("attempt_id", attemptId);
                job.put("excluded_reason", "source_target_ineligible");
                jobs.add(job);
            }
            
            if (eligibleItems.isEmpty()) {
                continue;
            }
            
            List<String> choices = Arrays.asList("node1", "node2", "node3", "node4", "node5", "node6");
            List<String> eligible = new ArrayList<>();
            
            for (String n : choices) {
                if (Boolean.TRUE.equals(available.get(n)) && 
                    nodeIds.get(n) instanceof String && 
                    nodeIds.get(n) != null && 
                    nodeHatReserve(n, (String)nodeIds.get(n), free)) { // This method needs implementation
                    eligible.add(n);
                }
            }
            
            if (eligible.isEmpty()) {
                throw new RuntimeException("no verified node has required storage reserve");
            }
            
            for (Map<String, Object> item : eligibleItems) {
                String node = eligible.stream()
                    .min(Comparator.comparingInt(n -> assigned.getOrDefault(n, 0)))
                    .orElseThrow();
                
                assigned.put(node, assigned.getOrDefault(node, 0) + 1);
                
                if (!zielsprachenFuer((String)item.get("source_language"), text).contains(item.get("target_language"))) {
                    throw new IllegalArgumentException("target not eligible for source");
                }
                
                String language = (String)item.get("target_language");
                String attemptId = generateUuid5(String.format("openclaw-actions:%s:%s:%s",
                    manifest.get("run_id"),
                    manifest.get("run_attempt"),
                    item.get("job_id")
                ));
                
                Map<String, Object> job = new HashMap<>();
                job.put("job_id", item.get("job_id"));
                job.put("attempt_id", attemptId);
                job.put("selected_node", node);
                job.put("selected_device_id", nodeIds.get(node));
                job.put("source", item.get("source_path"));
                job.put("source_name", Paths.get((String)item.get("source_path")).getFileName().toString());
                job.put("source_text", text);
                job.put("source_sha256", item.get("source_sha256"));
                job.put("source_language", item.get("source_language"));
                job.put("target_language", language);
                job.put("target_description", ZIELSPRACHEN.get(language).get("bezeichnung"));
                job.put("system_prompt", systemAnweisung(language)); // This method needs implementation
                job.put("model_settings", Map.of(
                    "models", new ArrayList<>(MODELLE),
                    "attempts", 2,
                    "timeout_seconds", 60
                ));
                job.put("markup_hint", markupHinweis((String)item.get("source_language"), language)); // This method needs implementation
                
                if (Arrays.asList("node2", "node3", "node4", "node6").contains(node)) {
                    Map<String, Object> correction = propose(text, (String)item.get("source_sha256"), (String)item.get("source_language")); // This method needs implementation
                    if (correction != null) {
                        job.putAll(correction);
                    }
                }
                
                jobs.add(job);
            }
        }
        
        return jobs;
    }

    // Helper methods that would need implementation
    private static String apiJson(String url, String token) throws IOException {
        // Implementation for API call
        return "{}"; // Placeholder
    }
    
    private static Map<String, Object> parseJson(String json) {
        // Implementation for JSON parsing
        return new HashMap<>(); // Placeholder
    }
    
    private static String bytesToHex(byte[] bytes) {
        StringBuilder sb = new StringBuilder();
        for (byte b : bytes) {
            sb.append(String.format("%02x", b));
        }
        return sb.toString();
    }
    
    private static String getFileExtension(String filename) {
        int lastDotIndex = filename.lastIndexOf('.');
        return lastDotIndex > 0 ? filename.substring(lastDotIndex) : "";
    }
    
    private static String generateUuid5(String name) {
        // Implementation for UUID v5 generation
        return UUID.randomUUID().toString(); // Placeholder
    }
    
    private static void validateJobs(List<Map<String, Object>> jobs, Integer count) {
        // Implementation for job validation
    }
    
    private static ObservationQueueConnection connect() {
        // Implementation for database connection
        return new ObservationQueueConnection(); // Placeholder
    }
    
    private static void assessSourceExclusion(ObservationQueueConnection db, ArtifactEvidence evidence) {
        // Implementation for assessing source exclusion
    }
    
    private static boolean isCredentialSourceExcluded(ObservationQueueConnection db, ArtifactEvidence evidence) {
        // Implementation for checking if source is excluded
        return false; // Placeholder
    }
    
    private static void excludeCredentialSource(ObservationQueueConnection db, ArtifactEvidence evidence) {
        // Implementation for excluding credential source
    }
    
    private static boolean enthaeltZugangsdaten(byte[] raw) {
        // Implementation for checking if content contains credentials
        return false; // Placeholder
    }
    
    private static Set<String> zielsprachenFuer(String sourceLanguage, String text) {
        // Implementation for getting target languages
        return new HashSet<>(); // Placeholder
    }
    
    private static Map<String, Integer> nodeSpeicherstatus() {
        // Implementation for getting node storage status
        return new HashMap<>(); // Placeholder
    }
    
    private static boolean nodeHatReserve(String node, String nodeId, Map<String, Integer> free) {
        // Implementation for checking node reserve
        return true; // Placeholder
    }
    
    private static String systemAnweisung(String language) {
        // Implementation for system instruction
        return ""; // Placeholder
    }
    
    private static String markupHinweis(String sourceLanguage, String targetLanguage) {
        // Implementation for markup hint
        return ""; // Placeholder
    }
    
    private static Map<String, Object> propose(String text, String sourceSha256, String sourceLanguage) {
        // Implementation for proposing correction
        return new HashMap<>(); // Placeholder
    }
    
    // Placeholder classes
    static class ArtifactEvidence {
        String repository;
        String path;
        String commitSha;
        String contentSha256;
        String reason;
        
        ArtifactEvidence(String repository, String path, String commitSha, String contentSha256, String reason) {
            this.repository = repository;
            this.path = path;
            this.commitSha = commitSha;
            this.contentSha256 = contentSha256;
            this.reason = reason;
        }
    }
    
    static class ObservationQueueConnection implements AutoCloseable {
        @Override
        public void close() {
            // Close connection
        }
    }
    
    static class Transport {
        public Map<String, Object> available() {
            // Implementation for getting available nodes
            return new HashMap<>(); // Placeholder
        }
    }
    
    static class Pair<T, U> {
        T first;
        U second;
        
        Pair(T first, U second) {
            this.first = first;
            this.second = second;
        }
    }
}
