// abstraction-provenance: {"artifact_sha256": "02028812d6eb9e148a6e111273d7d1e7eeb662a3f343513f7f80fe1a0a0599fc", "source_sha256": "6f37af17fe377136e402f0aac2f480c9111ea1ae62877a98194b7e77c1f4a3e1", "target_language": "java"}
// gateway_transport.py — portiert nach java
// Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/gateway_transport.py
// Erzeugt: 2026-11-30 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.net.*;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.time.Instant;
import java.util.*;
import java.util.concurrent.ThreadLocalRandom;
import java.util.logging.Logger;
import java.util.regex.Pattern;
import java.util.stream.Collectors;

import com.fasterxml.jackson.core.type.TypeReference;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.node.ObjectNode;

class TransportUnresolved extends RuntimeException {
    public TransportUnresolved(String message) {
        super(message);
    }

    public TransportUnresolved(String message, Throwable cause) {
        super(message, cause);
    }
}

class model_phases {
    public static String can_retry_failed(Map<String, Object> entry, String modelPhase) {
        // Placeholder: Implement actual logic from model_phases.py
        // For now, return null to indicate no retry
        return null;
    }
}

public class GatewayTransport {
    private static final Set<String> FAILURE_REASONS = Set.of(
        "provider_billing", "provider_authentication", "provider_permission",
        "provider_rate_limit", "provider_invalid_request", "provider_model_unavailable", "provider_server_error",
        "provider_timeout", "provider_transport", "provider_invalid_response", "provider_http_error",
        "provider_response_too_large", "provider_invalid_json", "provider_missing_fields",
        "provider_incomplete_finish", "provider_empty_content", "provider_usage_limit",
        "worker_failed", "worker_input_or_system", "worker_invalid_job", "worker_node_mismatch",
        "worker_credential_missing", "worker_invalid_settings", "worker_response_too_large", "worker_exit_nonzero",
        "worker_unavailable", "worker_job_already_admitted", "worker_capacity", "node_process_restarted",
        "worker_invalid_response", "source_correction_unsupported", "source_correction_source_hash_mismatch",
        "source_correction_corrected_hash_mismatch", "source_correction_rejected"
    );

    private static final Logger logger = Logger.getLogger("abstractions");
    private static final Pattern MODEL_PATTERN = Pattern.compile("^[A-Za-z0-9_.:/-]{1,160}$");
    private static final Set<String> VALID_PROVIDERS = Set.of("openai", "openrouter", "ollama", "docker");
    private static final Set<String> VALID_NODES = Set.of("node1", "node2", "node3", "node4", "node5", "node6");
    private static final ObjectMapper mapper = new ObjectMapper();

    private final Map<String, Object> state;
    private final Consumer<Map<String, Object>> save;
    private final String url;
    private final String token;
    private final int timeout;
    private final int interval;
    private final int node4Timeout;
    private final int otherTimeout;

    public interface Opener {
        InputStream open(URLConnection connection) throws IOException;
    }

    public interface Clock {
        long currentTimeMillis();
    }

    public interface Sleep {
        void sleep(long millis) throws InterruptedException;
    }

    private final Opener opener;
    private final Clock clock;
    private final Sleep sleep;

    public GatewayTransport(Map<String, Object> state, Consumer<Map<String, Object>> save, String url, String token) {
        this(state, save, url, token, 3900, 3, null, null, null);
    }

    @SuppressWarnings("unchecked")
    public GatewayTransport(Map<String, Object> state, Consumer<Map<String, Object>> save, String url, String token,
                            int timeout, int interval, Opener opener, Clock clock, Sleep sleep) {
        this.state = state;
        this.save = save;
        this.url = url;
        this.token = token.trim();
        this.timeout = timeout;
        this.interval = interval;
        this.opener = opener != null ? opener : conn -> {
            conn.connect();
            return ((HttpURLConnection) conn).getInputStream();
        };
        this.clock = clock != null ? clock : System::currentTimeMillis;
        this.sleep = sleep != null ? sleep : Thread::sleep;
        this.node4Timeout = 150;
        this.otherTimeout = 40;

        try {
            URI uri = new URI(this.url);
            String scheme = uri.getScheme();
            String host = uri.getHost();
            if (scheme == null || host == null) {
                throw new IllegalArgumentException("invalid Gateway URL");
            }
            if (!scheme.equalsIgnoreCase("http") && !scheme.equalsIgnoreCase("https")) {
                throw new IllegalArgumentException("invalid Gateway URL");
            }
            if (scheme.equalsIgnoreCase("http") &&
                !(host.equals("127.0.0.1") || host.equals("localhost") || host.equals("::1"))) {
                throw new IllegalArgumentException("unencrypted Gateway must use loopback");
            }
        } catch (URISyntaxException e) {
            throw new IllegalArgumentException("invalid Gateway URL", e);
        }

        if (this.token.isEmpty() || timeout <= 0 || interval <= 0) {
            throw new IllegalArgumentException("Gateway token and positive timeouts required");
        }
    }

    public static String failure_reason(Object statusObj) {
        if (!(statusObj instanceof Map)) {
            return "unspecified";
        }
        Map<String, Object> status = (Map<String, Object>) statusObj;
        Object reasonObj = status.get("reason");
        if (reasonObj instanceof String reason && FAILURE_REASONS.contains(reason)) {
            return reason;
        }
        return "unspecified";
    }

    @SuppressWarnings("unchecked")
    public static List<Map<String, Object>> safe_diagnostics(Object statusObj) {
        List<Map<String, Object>> result = new ArrayList<>();
        if (!(statusObj instanceof Map)) {
            return result;
        }
        Map<String, Object> status = (Map<String, Object>) statusObj;
        Object rawObj = status.get("diagnostics");
        if (!(rawObj instanceof List)) {
            return result;
        }
        List<Object> raw = (List<Object>) rawObj;
        for (int i = 0; i < raw.size() && i < 48; i++) {
            Object itemObj = raw.get(i);
            if (!(itemObj instanceof Map)) {
                continue;
            }
            Map<String, Object> item = (Map<String, Object>) itemObj;
            Object modelObj = item.get("model");
            Object providerObj = item.get("provider");
            Object reasonObj = item.get("reason");
            if (!(modelObj instanceof String model) || !MODEL_PATTERN.matcher(model).matches() ||
                !(providerObj instanceof String provider) || !VALID_PROVIDERS.contains(provider) ||
                !(reasonObj instanceof String reason) || !FAILURE_REASONS.contains(reason)) {
                continue;
            }
            Map<String, Object> detail = new HashMap<>();
            detail.put("model", model);
            detail.put("provider", provider);
            detail.put("reason", reason);
            Object codeObj = item.get("http_status");
            if (codeObj instanceof Integer code && code >= 100 && code <= 599) {
                detail.put("http_status", code);
            }
            result.add(detail);
        }
        return result;
    }

    public static void log_diagnostics(String node, Object status) {
        if (!VALID_NODES.contains(node)) {
            return;
        }
        for (Map<String, Object> item : safe_diagnostics(status)) {
            String model = (String) item.get("model");
            String provider = (String) item.get("provider");
            String reason = (String) item.get("reason");
            Object httpStatusObj = item.get("http_status");
            int httpStatus = httpStatusObj instanceof Integer i ? i : 0;
            logger.warning(String.format("provider_detail node=%s model=%s provider=%s reason=%s http=%s",
                node, model, provider, reason, httpStatus));
        }
    }

    public static String gateway_token() {
        String token = System.getenv("OPENCLAW_GATEWAY_TOKEN");
        if (token != null && !token.trim().isEmpty()) {
            return token.trim();
        }
        Path path;
        String configPath = System.getenv("OPENCLAW_CONFIG_PATH");
        if (configPath != null && !configPath.isEmpty()) {
            path = Paths.get(configPath);
        } else {
            path = Paths.get(System.getProperty("user.home"), ".openclaw", "openclaw.json");
        }
        try {
            String content = Files.readString(path, StandardCharsets.UTF_8);
            JsonNode config = mapper.readTree(content);
            JsonNode gatewayNode = config.get("gateway");
            if (gatewayNode != null) {
                JsonNode authNode = gatewayNode.get("auth");
                if (authNode != null) {
                    JsonNode tokenNode = authNode.get("token");
                    if (tokenNode != null && tokenNode.isTextual()) {
                        token = tokenNode.asText();
                        if (token != null && !token.startsWith("${")) {
                            return token;
                        }
                    }
                }
            }
        } catch (IOException e) {
            // Ignore and return empty string
        }
        return "";
    }

    @SuppressWarnings("unchecked")
    private Map<String, Object> _request(String node, Map<String, Object> request, String deviceId) throws TransportUnresolved {
        try {
            Map<String, Object> payloadMap = new HashMap<>();
            payloadMap.put("node", node);
            payloadMap.put("device_id", deviceId);
            payloadMap.put("request", request);
            String payloadStr = mapper.writeValueAsString(payloadMap);
            byte[] payload = payloadStr.getBytes(StandardCharsets.UTF_8);

            URL targetUrl = new URL(url);
            HttpURLConnection conn = (HttpURLConnection) targetUrl.openConnection();
            conn.setRequestMethod("POST");
            conn.setRequestProperty("Authorization", "Bearer " + token);
            conn.setRequestProperty("Content-Type", "application/json");
            conn.setDoOutput(true);
            conn.setConnectTimeout(5000);
            conn.setReadTimeout(node.equals("node4") ? node4Timeout * 1000 : otherTimeout * 1000);

            try (OutputStream os = conn.getOutputStream()) {
                os.write(payload);
            }

            int responseCode = conn.getResponseCode();
            if (responseCode < 200 || responseCode >= 300) {
                throw new IOException("HTTP error: " + responseCode);
            }

            InputStream is;
            if (responseCode >= 200 && responseCode < 300) {
                is = opener.open(conn);
            } else {
                is = conn.getErrorStream();
                if (is == null) throw new IOException("No error stream");
            }

            byte[] raw = is.readNBytes(4_000_001);
            if (raw.length > 4_000_000) {
                throw new IOException("response too large");
            }

            String responseStr = new String(raw, StandardCharsets.UTF_8);
            Map<String, Object> data = mapper.readValue(responseStr, new TypeReference<Map<String, Object>>() {});

            if (!(data instanceof Map) || !data.containsKey("result")) {
                throw new IOException("invalid gateway response");
            }

            Object result = data.get("result");
            if (!(result instanceof Map)) {
                throw new IOException("invalid gateway response");
            }

            if (deviceId != null) {
                Object receivedDeviceId = data.get("device_id");
                if (!Objects.equals(deviceId, receivedDeviceId)) {
                    throw new IOException("gateway device identity mismatch");
                }
            }

            return (Map<String, Object>) result;
        } catch (Exception e) {
            if (e instanceof TransportUnresolved) {
                throw e;
            }
            throw new TransportUnresolved("Gateway request failed", e);
        }
    }

    @SuppressWarnings("unchecked")
    public Map<String, Object> available() throws TransportUnresolved {
        Map<String, Object> request = new HashMap<>();
        request.put("operation", "availability");
        Map<String, Object> result = _request("node1", request, null);
        if (!(result instanceof Map)) {
            throw new TransportUnresolved("invalid node availability");
        }
        return result;
    }

    @SuppressWarnings("unchecked")
    private void _release(Map<String, Object> original, Map<String, Object> entry) throws TransportUnresolved {
        if (entry.containsKey("released") && (Boolean) entry.get("released")) {
            return;
        }
        try {
            Map<String, Object> request = new HashMap<>();
            request.put("operation", "release");
            request.put("job_id", original.get("job_id"));
            request.put("attempt_id", original.get("attempt_id"));
            Map<String, Object> result = _request((String) original.get("selected_node"), request,
                (String) original.get("selected_device_id"));

            if (result instanceof Map &&
                "released".equals(result.get("status")) &&
                Objects.equals(result.get("job_id"), original.get("job_id")) &&
                Objects.equals(result.get("attempt_id"), original.get("attempt_id")) &&
                Objects.equals(result.get("selected_node"), original.get("selected_node")) &&
                Objects.equals(result.get("target_language"), original.get("target_language"))) {
                entry.put("released", true);
                save.accept(state);
            }
        } catch (TransportUnresolved e) {
            // Retry cleanup later; the result is durable in manager state.
        }
    }

    @SuppressWarnings("unchecked")
    public void release_pending() {
        Object auftraegeObj = state.get("auftraege");
        if (!(auftraegeObj instanceof Map)) {
            return;
        }
        Map<String, Object> auftraege = (Map<String, Object>) auftraegeObj;
        for (Object entryObj : auftraege.values()) {
            if (!(entryObj instanceof Map)) {
                continue;
            }
            Map<String, Object> entry = (Map<String, Object>) entryObj;
            Object statusObj = entry.get("status");
            if (!(statusObj instanceof String status) ||
                (!"completed".equals(status) && !"rejected".equals(status) && !"failed".equals(status))) {
                continue;
            }
            Object jobObj = entry.get("job");
            if (!(jobObj instanceof Map)) {
                continue;
            }
            try {
                _release((Map<String, Object>) jobObj, entry);
            } catch (TransportUnresolved e) {
                // Ignore and continue with next
            }
        }
    }

    @SuppressWarnings("unchecked")
    public void reject(Map<String, Object> job, Object reason) throws TransportUnresolved {
        String key = job.get("source_sha256") + ":" + job.get("target_language");
        Object auftraegeObj = state.get("auftraege");
        if (!(auftraegeObj instanceof Map)) {
            return;
        }
        Map<String, Object> auftraege = (Map<String, Object>) auftraegeObj;
        Object entryObj = auftraege.get(key);
        if (!(entryObj instanceof Map)) {
            return;
        }
        Map<String, Object> entry = (Map<String, Object>) entryObj;
        if (!"completed".equals(entry.get("status"))) {
            return;
        }
        Map<String, Object> jobInEntry = (Map<String, Object>) entry.get("job");
        if (jobInEntry == null || !Objects.equals(jobInEntry.get("attempt_id"), job.get("attempt_id"))) {
            throw new TransportUnresolved("rejected attempt identity mismatch");
        }
        entry.put("status", "rejected");
        entry.put("validation_error", String.valueOf(reason).substring(0, Math.min(500, String.valueOf(reason).length())));
        save.accept(state);
    }

    @SuppressWarnings("unchecked")
    public Map<String, Object> call(Map<String, Object> job) throws TransportUnresolved {
        if (job.get("source_sha256") == null || job.get("target_language") == null || job.get("selected_device_id") == null) {
            throw new IllegalArgumentException("missing source identity");
        }
        String key = job.get("source_sha256") + ":" + job.get("target_language");
        Map<String, Object> auftraege = (Map<String, Object>) state.computeIfAbsent("auftraege", k -> new HashMap<>());
        Map<String, Object> entry = (Map<String, Object>) auftraege.get(key);

        String nextPhase = model_phases.can_retry_failed(entry, (String) job.get("model_phase"));
        boolean fresh;
        Map<String, Object> original;

        if (entry instanceof Map && ("rejected".equals(entry.get("status")) || nextPhase != null)) {
            _release((Map<String, Object>) entry.get("job"), entry);
            if (!Boolean.TRUE.equals(entry.get("released"))) {
                throw new TransportUnresolved("previous attempt release is unresolved");
            }
            Map<String, Object> previous = entry;
            original = new HashMap<>(job);
            original.put("attempt_id", generateUUID());
            entry = new HashMap<>();
            entry.put("job", original);
            entry.put("status", "submitted");

            List<Map<String, Object>> previousAttempts = (List<Map<String, Object>>) previous.get("previous_attempts");
            if (previousAttempts == null) {
                previousAttempts = new ArrayList<>();
            }
            Map<String, Object> jobInPrevious = (Map<String, Object>) previous.get("job");
            Map<String, Object> attempt = new HashMap<>();
            attempt.put("job_id", jobInPrevious.get("job_id"));
            attempt.put("attempt_id", jobInPrevious.get("attempt_id"));
            attempt.put("selected_node", jobInPrevious.get("selected_node"));
            attempt.put("status", previous.get("status"));
            attempt.put("model_phase", jobInPrevious.get("model_phase"));
            attempt.put("validation_error", previous.get("validation_error"));
            List<Map<String, Object>> newPreviousAttempts = new ArrayList<>(previousAttempts);
            newPreviousAttempts.add(attempt);
            entry.put("previous_attempts", newPreviousAttempts);

            auftraege.put(key, entry);
            save.accept(state);
            fresh = true;
        } else {
            fresh = entry == null;
        }

        if (entry == null) {
            original = new HashMap<>(job);
            original.put("attempt_id", generateUUID());
            entry = new HashMap<>();
            entry.put("job", original);
            entry.put("status", "submitted");
            auftraege.put(key, entry);
            save.accept(state);
        }

        original = (Map<String, Object>) entry.get("job");
        job.putAll(original);

        if (entry.get("response") != null) {
            _release(original, entry);
            return (Map<String, Object>) entry.get("response");
        }

        if ("failed".equals(entry.get("status"))) {
            throw new TransportUnresolved("attempt requires reconciliation");
        }

        Map<String, Object> status = null;
        if (fresh) {
            try {
                Map<String, Object> request = new HashMap<>();
                request.put("operation", "execute");
                request.put("job", original);
                status = _request((String) original.get("selected_node"), request, (String) original.get("selected_device_id"));
            } catch (TransportUnresolved e) {
                // The request may have been accepted. Query, never resend.
            }
        }

        long deadline = clock.currentTimeMillis() + (timeout * 1000L);
        while (true) {
            if (status == null) {
                Map<String, Object> request = new HashMap<>();
                request.put("operation", "status");
                request.put("job_id", original.get("job_id"));
                request.put("attempt_id", original.get("attempt_id"));
                status = _request((String) original.get("selected_node"), request, (String) original.get("selected_device_id"));
            }

            if (!(status instanceof Map)) {
                throw new TransportUnresolved("attempt is not known by the node");
            }

            for (String keyField : Arrays.asList("job_id", "attempt_id", "selected_node", "target_language")) {
                if (!Objects.equals(status.get(keyField), original.get(keyField))) {
                    throw new TransportUnresolved("status identity mismatch");
                }
            }

            Object stateObj = status.get("status");
            if (!(stateObj instanceof String stateStr)) {
                stateStr = "unknown";
            }

            if ("completed".equals(stateStr)) {
                Object responseObj = status.get("response");
                if (!(responseObj instanceof Map)) {
                    throw new TransportUnresolved("invalid translation result");
                }
                Map<String, Object> response = (Map<String, Object>) responseObj;
                if (!"ok".equals(response.get("status"))) {
                    throw new TransportUnresolved("invalid translation result");
                }
                for (String keyField : Arrays.asList("job_id", "selected_node", "target_language")) {
                    if (!Objects.equals(response.get(keyField), original.get(keyField))) {
                        throw new TransportUnresolved("invalid translation result");
                    }
                }
                Object codeObj = response.get("code");
                if (!(codeObj instanceof String code) || code.trim().isEmpty()) {
                    throw new TransportUnresolved("invalid translation result");
                }

                entry.put("response", response);
                entry.put("status", "completed");
                save.accept(state);
                log_diagnostics((String) original.get("selected_node"), response);
                _release(original, entry);
                return response;
            } else if ("failed".equals(stateStr) || "unknown".equals(stateStr)) {
                entry.put("status", stateStr);
                entry.put("failure_reason", failure_reason(status));
                entry.put("diagnostics", safe_diagnostics(status));
                if ("failed".equals(stateStr)) {
                    entry.put("failed_at", Instant.now().getEpochSecond());
                }
                save.accept(state);
                log_diagnostics((String) original.get("selected_node"), status);
                if ("failed".equals(stateStr)) {
                    _release(original, entry);
                }
                throw new TransportUnresolved("worker_" + stateStr + ":" + entry.get("failure_reason"));
            } else if (!"running".equals(stateStr) || clock.currentTimeMillis() >= deadline) {
                throw new TransportUnresolved("attempt is unresolved");
            }

            try {
                sleep.sleep(interval * 1000L);
            } catch (InterruptedException e) {
                Thread.currentThread().interrupt();
                throw new TransportUnresolved("interrupted", e);
            }
            status = null;
        }
    }

    private String generateUUID() {
        // Simple UUID generator (not RFC 4122 compliant, but sufficient for this use)
        return String.format("%08x-%04x-%04x-%04x-%012x",
            ThreadLocalRandom.current().nextInt(),
            ThreadLocalRandom.current().nextInt(0, 65536),
            ThreadLocalRandom.current().nextInt(0, 65536),
            ThreadLocalRandom.current().nextInt(0, 65536),
            ThreadLocalRandom.current().nextLong(0, 281474976710656L));
    }
}
