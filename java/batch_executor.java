// abstraction-provenance: {"artifact_sha256": "e899177876fa1715ad66b3676642870ce6416d1b708c5c3a31039e5d89907895", "source_sha256": "e586d4db5d99e8557c494f921bc7b731de30fced80a0edf945027fc98bc1cea0", "target_language": "java"}
// batch_executor.py — portiert nach java
// Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_executor.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.sql.SQLException;
import java.util.*;

public class BatchExecutor {

    /**
     * Release only after saving the outcome; retry cleanup without resubmitting.
     */
    public static Map<String, Object> releaseTerminal(String runId, String runAttempt, 
            Map<String, Object> record, Transport transport) {
        @SuppressWarnings("unchecked")
        Map<String, Object> job = (Map<String, Object>) record.get("job");
        
        if (!"completed".equals(record.get("status")) && !"failed".equals(record.get("status")) 
                || (Boolean) record.get("released")) {
            return record;
        }
        
        try {
            Map<String, Object> response = transport.request((String) job.get("selected_node"), 
                Map.of(
                    "operation", "release",
                    "job_id", job.get("job_id"),
                    "attempt_id", job.get("attempt_id")
                ), 
                (String) job.get("selected_device_id"));
                
            if (response != null && "released".equals(response.get("status"))) {
                boolean matches = true;
                for (String key : Arrays.asList("job_id", "attempt_id", "selected_node", "target_language")) {
                    if (!Objects.equals(response.get(key), job.get(key))) {
                        matches = false;
                        break;
                    }
                }
                if (matches) {
                    BatchState.recordRelease(runId, runAttempt, (String) job.get("job_id"), (String) job.get("attempt_id"));
                    return BatchState.getJob(runId, runAttempt, (String) job.get("job_id"));
                }
            }
        } catch (Exception e) {
            // Ignore exception, return original record
        }
        return record;
    }

    /**
     * Submit once; after an uncertain result query the same node and attempt.
     *
     * A caller must first fetch the commit-pinned source, apply secret/content and
     * CSS checks, and choose a connected node with the required storage reserve.
     * The result is stored on the gateway; publishing it remains the caller's job.
     */
    public static Map<String, Object> executeOrResume(String runId, String runAttempt, 
            Map<String, Object> job, Transport transport) throws SQLException {
        
        List<String> required = Arrays.asList("job_id", "attempt_id", "selected_node", 
                "selected_device_id", "target_language", "source_text", "source_sha256");
        
        if (job == null) {
            throw new IllegalArgumentException("incomplete translation job");
        }
        
        for (String k : required) {
            Object value = job.get(k);
            if (!(value instanceof String) || ((String) value).isEmpty()) {
                throw new IllegalArgumentException("incomplete translation job");
            }
        }
        
        if (!GithubActionsInbox.LANGUAGES.contains(job.get("target_language"))) {
            throw new IllegalArgumentException("unsupported target language");
        }
        
        Integer sourceContractVersion = (Integer) job.get("source_contract_version");
        if (sourceContractVersion != null && sourceContractVersion == 2) {
            SourceContract.verify(job);
        } else {
            try {
                MessageDigest digest = MessageDigest.getInstance("SHA-256");
                byte[] hashBytes = digest.digest(((String) job.get("source_text")).getBytes("UTF-8"));
                StringBuilder hexString = new StringBuilder();
                for (byte b : hashBytes) {
                    String hex = String.format("%02x", b);
                    hexString.append(hex);
                }
                if (!hexString.toString().equals(job.get("source_sha256"))) {
                    throw new IllegalArgumentException("source hash mismatch");
                }
            } catch (NoSuchAlgorithmException | java.io.UnsupportedEncodingException e) {
                throw new RuntimeException(e);
            }
        }
        
        BatchState.registerJob(runId, runAttempt, job);
        Map<String, Object> claimed = BatchState.claimJob(runId, runAttempt, (String) job.get("job_id"));
        Map<String, Object> current = BatchState.getJob(runId, runAttempt, (String) job.get("job_id"));
        
        if ("completed".equals(current.get("status")) || "failed".equals(current.get("status"))) {
            return releaseTerminal(runId, runAttempt, current, transport);
        }
        
        @SuppressWarnings("unchecked")
        Map<String, Object> original = (Map<String, Object>) current.get("job");
        
        Map<String, Object> operation;
        if (claimed != null) {
            operation = Map.of("operation", "execute", "job", original);
        } else {
            operation = Map.of(
                "operation", "status",
                "job_id", original.get("job_id"),
                "attempt_id", original.get("attempt_id")
            );
        }
        
        Map<String, Object> response;
        try {
            response = transport.request((String) original.get("selected_node"), operation, 
                    (String) original.get("selected_device_id"));
        } catch (Exception e) {
            // The execute request may already have reached the node. Never resend.
            if (!"unknown".equals(current.get("status"))) {
                BatchState.recordOutcome(runId, runAttempt, (String) job.get("job_id"), 
                        (String) original.get("attempt_id"), "unknown", null);
            }
            return BatchState.getJob(runId, runAttempt, (String) job.get("job_id"));
        }
        
        if (response == null) {
            if (!"unknown".equals(current.get("status"))) {
                BatchState.recordOutcome(runId, runAttempt, (String) job.get("job_id"), 
                        (String) original.get("attempt_id"), "unknown", null);
            }
            return BatchState.getJob(runId, runAttempt, (String) job.get("job_id"));
        }
        
        boolean validResponse = true;
        for (String k : Arrays.asList("job_id", "attempt_id", "selected_node", "target_language")) {
            if (!Objects.equals(response.get(k), original.get(k))) {
                validResponse = false;
                break;
            }
        }
        
        if (!validResponse) {
            if (!"unknown".equals(current.get("status"))) {
                BatchState.recordOutcome(runId, runAttempt, (String) job.get("job_id"), 
                        (String) original.get("attempt_id"), "unknown", null);
            }
            return BatchState.getJob(runId, runAttempt, (String) job.get("job_id"));
        }
        
        if ("completed".equals(response.get("status")) || "failed".equals(response.get("status"))) {
            String reasonPrefix = "";
            Object reasonObj = response.get("reason");
            if (reasonObj instanceof String) {
                reasonPrefix = (String) reasonObj;
            }
            
            if (!reasonPrefix.startsWith("source_correction_")) {
                Object contract = response.get("diagnostic_contract");
                String state = null;
                
                if (contract instanceof String && !((String) contract).isEmpty()) {
                    if (!"provider-errors-v2".equals(contract)) {
                        state = "worker_installed_diagnostics_mismatch";
                    }
                } else if (contract != null) {
                    state = "worker_loaded_diagnostics_unverified";
                }
                
                if (state != null) {
                    try {
                        DependabotMonitor.health("gateway_worker_diagnostics", 
                                runId + "/" + runAttempt + "/" + job.get("job_id"), state);
                    } catch (Exception ex) {
                        // Ignore exceptions from health monitoring
                    }
                }
            }
        }
        
        if ("completed".equals(response.get("status"))) {
            BatchState.recordOutcome(runId, runAttempt, (String) job.get("job_id"), 
                    (String) original.get("attempt_id"), "completed", response.get("response"));
        } else if ("failed".equals(response.get("status")) || "unknown".equals(response.get("status"))) {
            Set<String> allowed = Set.of(
                "provider_multiple_failures", "provider_billing", "provider_authentication", 
                "provider_permission", "provider_rate_limit", "provider_invalid_request", 
                "provider_model_unavailable", "provider_server_error", "provider_timeout", 
                "provider_transport", "provider_invalid_response", "provider_http_error",
                "provider_response_too_large", "provider_invalid_json", "provider_missing_fields", 
                "provider_incomplete_finish", "provider_empty_content", "worker_failed", 
                "worker_input_or_system", "worker_invalid_response", "worker_spawn_error",
                "worker_response_too_large", "worker_exit_nonzero", "worker_invalid_job", 
                "worker_node_mismatch", "worker_credential_missing", "worker_invalid_settings", 
                "provider_usage_limit", "worker_installed_diagnostics_mismatch", 
                "worker_loaded_diagnostics_unverified", "source_correction_unsupported", 
                "source_correction_source_hash_mismatch", "source_correction_corrected_hash_mismatch", 
                "source_correction_rejected"
            );
            
            String reason = "worker_unclassified";
            Object reasonObj = response.get("reason");
            if (reasonObj instanceof String && allowed.contains(reasonObj)) {
                reason = (String) reasonObj;
            }
            
            try {
                DependabotMonitor.health("gateway_worker", 
                        runId + "/" + runAttempt + "/" + job.get("job_id"), reason);
            } catch (Exception ex) {
                // Ignore exceptions from health monitoring
            }
            
            BatchState.recordOutcome(runId, runAttempt, (String) job.get("job_id"), 
                    (String) original.get("attempt_id"), (String) response.get("status"));
        }
        
        current = BatchState.getJob(runId, runAttempt, (String) job.get("job_id"));
        return releaseTerminal(runId, runAttempt, current, transport);
    }
}
