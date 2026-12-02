// abstraction-provenance: {"artifact_sha256": "3f14d663ad6d1d2aad5564fc43dc17c44b2ae37b37584b9ef4eca4634991141c", "source_sha256": "f33feebe4dabe04351b324235b781146d07d5be8d440981249c7bee83dc6d768", "target_language": "java"}
// batch_results.py — portiert nach java
// Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_results.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.util.*;

public class BatchResults {
    /**
     * Serialize terminal results; incomplete batches must stay pending.
     */
    public static byte[] build(Map<String, Object> manifest, List<Map<String, Object>> records) {
        validateJobs(manifest, records.size());
        
        if (records.size() != getJobs(manifest).size()) {
            throw new IllegalArgumentException("batch result count mismatch");
        }
        
        List<Map<String, Object>> outputs = new ArrayList<>();
        List<Map<String, Object>> jobs = getJobs(manifest);
        
        for (int i = 0; i < jobs.size(); i++) {
            Map<String, Object> request = jobs.get(i);
            Map<String, Object> record = records.get(i);
            
            if (!(record instanceof Map) || !Arrays.asList("completed", "failed").contains(record.get("status"))) {
                throw new IllegalArgumentException("batch has unresolved jobs");
            }
            
            if (!Boolean.TRUE.equals(record.get("released"))) {
                throw new IllegalArgumentException("batch has unconfirmed releases");
            }
            
            @SuppressWarnings("unchecked")
            Map<String, Object> job = (Map<String, Object>) (record.get("job") != null ? record.get("job") : new HashMap<>());
            
            if (!Objects.equals(job.get("job_id"), request.get("job_id")) ||
                !Objects.equals(job.get("source_sha256"), request.get("source_sha256")) ||
                !Objects.equals(job.get("source_language"), request.get("source_language")) ||
                !Objects.equals(job.get("target_language"), request.get("target_language"))) {
                throw new IllegalArgumentException("result does not match request");
            }
            
            Map<String, Object> entry = new HashMap<>();
            entry.put("job_id", request.get("job_id"));
            entry.put("source_sha256", request.get("source_sha256"));
            entry.put("target_language", request.get("target_language"));
            entry.put("status", record.get("status"));
            
            if ("completed".equals(record.get("status"))) {
                @SuppressWarnings("unchecked")
                Map<String, Object> result = (Map<String, Object>) (record.get("result") != null ? record.get("result") : new HashMap<>());
                String code = (String) result.get("code");
                
                if (!"ok".equals(result.get("status")) || 
                    !(code instanceof String) || 
                    code.trim().isEmpty() ||
                    !Objects.equals(result.get("job_id"), job.get("job_id")) ||
                    !Objects.equals(result.get("target_language"), job.get("target_language")) ||
                    !Objects.equals(result.get("selected_node"), job.get("selected_node"))) {
                    throw new IllegalArgumentException("invalid node result");
                }
                
                entry.put("code", code);
                entry.put("code_sha256", sha256(code));
                entry.put("selected_node", job.get("selected_node"));
                entry.put("attempt_id", job.get("attempt_id"));
            }
            
            outputs.add(entry);
        }
        
        Map<String, Object> value = new HashMap<>();
        value.put("version", 1);
        value.put("run_id", manifest.get("run_id"));
        value.put("run_attempt", manifest.get("run_attempt"));
        value.put("workflow_sha", manifest.get("workflow_sha"));
        value.put("results", outputs);
        
        return canonical(value);
    }

    /**
     * Check run, job identity and content hashes before runner validation.
     */
    public static Map<String, Object> verify(byte[] data, Map<String, Object> manifest) {
        if (data == null || data.length > 100 * 1024 * 1024) {
            throw new IllegalArgumentException("invalid result envelope size");
        }
        
        validateJobs(manifest, (Integer) manifest.get("count"));
        
        String jsonData = new String(data, StandardCharsets.UTF_8);
        @SuppressWarnings("unchecked")
        Map<String, Object> value = JsonUtil.fromJson(jsonData);
        
        Set<String> expectedKeys = new HashSet<>(Arrays.asList("version", "run_id", "run_attempt", "workflow_sha", "results"));
        if (!(value instanceof Map) || !value.keySet().equals(expectedKeys)) {
            throw new IllegalArgumentException("invalid result envelope");
        }
        
        if (!Integer.valueOf(1).equals(value.get("version")) ||
            !Objects.equals(value.get("run_id"), manifest.get("run_id")) ||
            !Objects.equals(value.get("run_attempt"), manifest.get("run_attempt")) ||
            !Objects.equals(value.get("workflow_sha"), manifest.get("workflow_sha"))) {
            throw new IllegalArgumentException("result run mismatch");
        }
        
        @SuppressWarnings("unchecked")
        List<Map<String, Object>> results = (List<Map<String, Object>>) value.get("results");
        List<Map<String, Object>> jobs = getJobs(manifest);
        
        if (!(results instanceof List) || results.size() != jobs.size()) {
            throw new IllegalArgumentException("result count mismatch");
        }
        
        for (int i = 0; i < jobs.size(); i++) {
            Map<String, Object> expected = jobs.get(i);
            Map<String, Object> actual = results.get(i);
            
            if (!(actual instanceof Map) ||
                !Objects.equals(actual.get("job_id"), expected.get("job_id")) ||
                !Objects.equals(actual.get("source_sha256"), expected.get("source_sha256")) ||
                !Objects.equals(actual.get("target_language"), expected.get("target_language"))) {
                throw new IllegalArgumentException("result identity mismatch");
            }
            
            String status = (String) actual.get("status");
            if ("failed".equals(status)) {
                Set<String> expectedFailedKeys = new HashSet<>(Arrays.asList("job_id", "source_sha256", "target_language", "status"));
                if (!actual.keySet().equals(expectedFailedKeys)) {
                    throw new IllegalArgumentException("invalid failed result");
                }
            } else if ("completed".equals(status)) {
                Set<String> expectedCompletedKeys = new HashSet<>(Arrays.asList(
                    "job_id", "source_sha256", "target_language", "status", "code",
                    "code_sha256", "selected_node", "attempt_id"
                ));
                if (!actual.keySet().equals(expectedCompletedKeys)) {
                    throw new IllegalArgumentException("invalid completed result");
                }
                
                String code = (String) actual.get("code");
                String codeSha256 = (String) actual.get("code_sha256");
                String selectedNode = (String) actual.get("selected_node");
                String attemptId = (String) actual.get("attempt_id");
                
                if (!(code instanceof String) || 
                    code.trim().isEmpty() ||
                    !sha256(code).equals(codeSha256) ||
                    !(selectedNode instanceof String) || 
                    selectedNode.isEmpty() ||
                    !(attemptId instanceof String) || 
                    attemptId.isEmpty()) {
                    throw new IllegalArgumentException("invalid result content");
                }
            } else {
                throw new IllegalArgumentException("nonterminal result");
            }
        }
        
        return value;
    }

    private static byte[] canonical(Object value) {
        String json = JsonUtil.toJson(value);
        return json.getBytes(StandardCharsets.UTF_8);
    }

    private static String sha256(String input) {
        try {
            MessageDigest digest = MessageDigest.getInstance("SHA-256");
            byte[] hash = digest.digest(input.getBytes(StandardCharsets.UTF_8));
            StringBuilder hexString = new StringBuilder();
            for (byte b : hash) {
                String hex = Integer.toHexString(0xff & b);
                if (hex.length() == 1) hexString.append('0');
                hexString.append(hex);
            }
            return hexString.toString();
        } catch (NoSuchAlgorithmException e) {
            throw new RuntimeException(e);
        }
    }

    @SuppressWarnings("unchecked")
    private static List<Map<String, Object>> getJobs(Map<String, Object> manifest) {
        return (List<Map<String, Object>>) manifest.get("jobs");
    }

    private static void validateJobs(Map<String, Object> manifest, int count) {
        // This would call the equivalent of validate_jobs from github_actions_inbox
        // Implementation depends on what validate_jobs does exactly
        List<Map<String, Object>> jobs = getJobs(manifest);
        if (jobs.size() != count) {
            throw new IllegalArgumentException("Job count mismatch");
        }
    }
}

class JsonUtil {
    public static Map<String, Object> fromJson(String json) {
        // Simplified JSON parsing - in real implementation you'd use a proper JSON library like Jackson or Gson
        // This is just a placeholder to show the concept
        throw new UnsupportedOperationException("JSON parsing needs to be implemented with a proper library");
    }
    
    public static String toJson(Object obj) {
        // Simplified JSON serialization - in real implementation you'd use a proper JSON library
        // This is just a placeholder to show the concept
        throw new UnsupportedOperationException("JSON serialization needs to be implemented with a proper library");
    }
}
