// abstraction-provenance: {"artifact_sha256": "fd04378d84902e4a10ce4dc662d31109ef14027ceed108cf2687334276cf4f80", "source_sha256": "8f8a6b0dbd6de6cd3061742d10bee7ff634605d694ceb987db9352d7c390268f", "target_language": "java"}
// actions_batch_service.py — portiert nach java
// Quelle: python, OpenClaw@gateway1:work/abstractions-observer/actions_batch_service.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

import java.nio.file.*;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.util.*;
import java.io.IOException;

/**
 * Gateway-side handling of authenticated Projects Actions batches.
 */
public class ActionsBatchService {

    private static final Path SCRIPTS = Paths.get("/home/openclaw/.openclaw/workspace/skills/script-abstractions-manager/scripts");
    private static final Path SIGNING_KEY = Paths.get("/home/openclaw/.ssh/id_ed25519_openclaw_admin");

    /**
     * Computes the identity of a request based on the manifest.
     *
     * @param manifest The input manifest map
     * @return A map containing the computed identity fields
     */
    public static Map<String, Object> requestIdentity(Map<String, Object> manifest) {
        // artifact_id is assigned by GitHub after the runner wrote request.json.
        Map<String, Object> request = new HashMap<>();
        for (Map.Entry<String, Object> entry : manifest.entrySet()) {
            if (!entry.getKey().equals("artifact_id")) {
                request.put(entry.getKey(), entry.getValue());
            }
        }

        String jsonString = convertToSortedJsonString(request);
        try {
            MessageDigest digest = MessageDigest.getInstance("SHA-256");
            byte[] hashBytes = digest.digest(jsonString.getBytes("UTF-8"));
            String sha256Hex = bytesToHex(hashBytes);

            Map<String, Object> result = new HashMap<>();
            result.put("run_id", manifest.get("run_id"));
            result.put("run_attempt", manifest.get("run_attempt"));
            result.put("workflow_sha", manifest.get("workflow_sha"));
            result.put("request_sha256", sha256Hex);
            return result;
        } catch (NoSuchAlgorithmException | java.io.UnsupportedEncodingException e) {
            throw new RuntimeException(e);
        }
    }

    /**
     * Converts a map to a sorted JSON string representation without extra whitespace.
     *
     * @param map The map to convert
     * @return Sorted JSON string
     */
    private static String convertToSortedJsonString(Map<String, Object> map) {
        StringBuilder sb = new StringBuilder("{");
        List<String> keys = new ArrayList<>(map.keySet());
        Collections.sort(keys);
        boolean first = true;
        for (String key : keys) {
            if (!first) sb.append(",");
            sb.append("\"").append(key.replace("\"", "\\\"")).append("\":");
            Object value = map.get(key);
            if (value instanceof String) {
                sb.append("\"").append(((String) value).replace("\"", "\\\"")).append("\"");
            } else {
                sb.append(value.toString());
            }
            first = false;
        }
        sb.append("}");
        return sb.toString();
    }

    /**
     * Converts byte array to hexadecimal string.
     *
     * @param bytes Byte array to convert
     * @return Hexadecimal string representation
     */
    private static String bytesToHex(byte[] bytes) {
        StringBuilder sb = new StringBuilder();
        for (byte b : bytes) {
            sb.append(String.format("%02x", b));
        }
        return sb.toString();
    }

    /**
     * Creates and returns a GatewayTransport instance.
     * Note: This method assumes that GatewayTransport and related classes are available.
     *
     * @return GatewayTransport instance
     */
    public static GatewayTransport gatewayTransport() {
        // In Python this modifies sys.path dynamically which isn't needed in Java classpath model
        String url = System.getenv().getOrDefault("ABSTRACTIONS_GATEWAY_URL", "http://127.0.0.1:18789/plugins/abstractions-transport");
        String token = GatewayTransport.gatewayToken(); // Assuming such method exists
        return new GatewayTransport(new HashMap<>(), state -> {}, url, token);
    }

    /**
     * Advances a verified v2 batch; retries an already persisted result first.
     *
     * @param manifest       Batch manifest data
     * @param token          Authentication token
     * @param transport      Optional transport object
     * @param signingKey     Signing key path
     * @param deliverFunc   Function to deliver results
     * @return Status string indicating outcome
     */
    public static String tick(
            Map<String, Object> manifest,
            String token,
            GatewayTransport transport,
            Path signingKey,
            GithubResultOutbox.DeliverFunction deliverFunc) throws IOException, NoSuchAlgorithmException {

        if (!manifest.containsKey("runner_public_key")) {
            throw new IllegalArgumentException("request lacks authenticated-result public key");
        }

        long runId = ((Number) manifest.get("run_id")).longValue();
        int attempt = ((Number) manifest.get("run_attempt")).intValue();

        if (GithubResultOutbox.queued(runId, attempt)) {
            return deliverFunc.deliver(runId, attempt, token) ? "delivered" : "delivery_pending";
        }

        if (!Files.exists(signingKey)) {
            throw new IllegalArgumentException("gateway signing key unavailable");
        }

        List<Map<String, Object>> records = BatchCoordinator.process(manifest, token, transport != null ? transport : gatewayTransport());

        boolean allCompletedOrFailed = true;
        for (Map<String, Object> record : records) {
            String status = (String) record.get("status");
            if (!"completed".equals(status) && !"failed".equals(status)) {
                allCompletedOrFailed = false;
                break;
            }
        }

        if (!allCompletedOrFailed) {
            return "running";
        }

        boolean allReleased = true;
        for (Map<String, Object> record : records) {
            Boolean released = (Boolean) record.get("released");
            if (released == null || !released) {
                allReleased = false;
                break;
            }
        }

        if (!allReleased) {
            return "cleanup_pending";
        }

        Map<String, Object> payload = BatchResults.build(manifest, records);
        byte[] publicKeyBytes = ((String) manifest.get("runner_public_key")).getBytes("ASCII");
        Map<String, Object> identity = requestIdentity(manifest);

        byte[] envelope = SecureResultChannel.seal(payload, publicKeyBytes, identity, signingKey);

        String workflowSha = (String) manifest.get("workflow_sha");
        GithubResultOutbox.put(runId, attempt, workflowSha, envelope);

        return deliverFunc.deliver(runId, attempt, token) ? "delivered" : "delivery_pending";
    }

    // Overloaded version using default parameters
    public static String tick(Map<String, Object> manifest, String token) throws IOException, NoSuchAlgorithmException {
        return tick(manifest, token, null, SIGNING_KEY, GithubResultOutbox::deliver);
    }
}
