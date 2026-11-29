// abstraction-provenance: {"artifact_sha256": "a4a22d23f1854e129cc2c72486cb850e2e0591b2a5758553989b8c13041aa490", "source_sha256": "12c3ea0e67b1e873ac253df6f3f06d5ed42b603005d56186c531d8a5b0d7f377", "target_language": "java"}
// gateway_transport.py — portiert nach java
// Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/gateway_transport.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.net.*;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.time.Instant;
import java.util.*;
import java.util.concurrent.TimeUnit;
import java.util.regex.Pattern;

public class GatewayTransport {
    public static class TransportUnresolved extends RuntimeException {
        public TransportUnresolved(String message, Throwable cause) {
            super(message, cause);
        }
        public TransportUnresolved(String message) {
            super(message);
        }
    }

    private static final Pattern PLACEHOLDER_PATTERN = Pattern.compile("^\\$\\{.*}$");

    public static String gatewayToken() {
        String token = System.getenv("OPENCLAW_GATEWAY_TOKEN");
        if (token != null && !token.trim().isEmpty()) {
            return token.trim();
        }

        String configPathStr = System.getenv("OPENCLAW_CONFIG_PATH");
        Path configPath;
        if (configPathStr != null && !configPathStr.trim().isEmpty()) {
            configPath = Paths.get(configPathStr);
        } else {
            configPath = Paths.get(System.getProperty("user.home"), ".openclaw", "openclaw.json");
        }

        try {
            String content = Files.readString(configPath, StandardCharsets.UTF_8);
            Map<?, ?> config = parseJson(content);
            Object gatewayObj = config.get("gateway");
            if (gatewayObj instanceof Map) {
                Object authObj = ((Map<?, ?>) gatewayObj).get("auth");
                if (authObj instanceof Map) {
                    Object tokenObj = ((Map<?, ?>) authObj).get("token");
                    if (tokenObj instanceof String) {
                        String tok = (String) tokenObj;
                        if (!tok.trim().isEmpty() && !PLACEHOLDER_PATTERN.matcher(tok).matches()) {
                            return tok.trim();
                        }
                    }
                }
            }
        } catch (IOException | RuntimeException e) {
            return "";
        }
        return "";
    }

    private final Map<String, Object> state;
    private final StateSaver save;
    private final String url;
    private final String token;
    private final int timeout;
    private final int interval;
    private final Opener opener;
    private final Clock clock;
    private final Sleeper sleep;

    public interface StateSaver {
        void save(Map<String, Object> state);
    }

    public interface Opener {
        InputStream open(URLConnection connection) throws IOException;
    }

    public interface Clock {
        long currentTimeMillis();
    }

    public interface Sleeper {
        void sleep(long millis) throws InterruptedException;
    }

    public GatewayTransport(Map<String, Object> state, StateSaver save, String url, String token) {
        this(state, save, url, token, 3900, 3);
    }

    public GatewayTransport(Map<String, Object> state, StateSaver save, String url, String token, int timeout, int interval) {
        this(state, save, url, token, timeout, interval, null, null, null);
    }

    @SuppressWarnings("unchecked")
    public GatewayTransport(Map<String, Object> state, StateSaver save, String url, String token,
                            int timeout, int interval, Opener opener, Clock clock, Sleeper sleep) {
        this.state = state;
        this.save = save;
        this.url = url;
        this.token = token != null ? token.trim() : "";
        this.timeout = timeout;
        this.interval = interval;
        this.opener = opener != null ? opener : conn -> {
            conn.connect();
            return ((HttpURLConnection) conn).getResponseCode() < 400 ?
                    conn.getInputStream() : conn.getErrorStream();
        };
        this.clock = clock != null ? clock : System::currentTimeMillis;
        this.sleep = sleep != null ? sleep : Thread::sleep;

        URI uri;
        try {
            uri = new URI(url);
        } catch (URISyntaxException e) {
            throw new IllegalArgumentException("invalid Gateway URL", e);
        }
        String scheme = uri.getScheme();
        String host = uri.getHost();
        if (host == null || (scheme == null || (!"http".equals(scheme) && !"https".equals(scheme)))) {
            throw new IllegalArgumentException("invalid Gateway URL");
        }
        if ("http".equals(scheme) && !isLoopback(host)) {
            throw new IllegalArgumentException("unencrypted Gateway must use loopback");
        }
        if (this.token.isEmpty() || timeout <= 0 || interval <= 0) {
            throw new IllegalArgumentException("Gateway token and positive timeouts required");
        }
    }

    private boolean isLoopback(String host) {
        return "127.0.0.1".equals(host) || "localhost".equals(host) || "::1".equals(host);
    }

    @SuppressWarnings("unchecked")
    private Object request(String node, Map<String, Object> request, String deviceId) throws TransportUnresolved {
        try {
            Map<String, Object> payloadMap = new HashMap<>();
            payloadMap.put("node", node);
            payloadMap.put("device_id", deviceId);
            payloadMap.put("request", request);
            String payloadStr = toJson(payloadMap);
            byte[] payload = payloadStr.getBytes(StandardCharsets.UTF_8);

            HttpURLConnection conn = (HttpURLConnection) new URI(this.url).toURL().openConnection();
            conn.setRequestMethod("POST");
            conn.setDoOutput(true);
            conn.setConnectTimeout(15000);
            conn.setReadTimeout((node.equals("node4") ? 150 : 40) * 1000);
            conn.setRequestProperty("Authorization", "Bearer " + this.token);
            conn.setRequestProperty("Content-Type", "application/json");

            try (OutputStream os = conn.getOutputStream()) {
                os.write(payload);
            }

            InputStream is = opener.open(conn);
            byte[] buffer = new byte[4000001];
            int totalRead = 0;
            int n;
            while (totalRead < buffer.length && (n = is.read(buffer, totalRead, buffer.length - totalRead)) != -1) {
                totalRead += n;
            }
            is.close();

            if (totalRead >= 4000000) {
                throw new IllegalArgumentException("response too large");
            }

            String raw = new String(Arrays.copyOf(buffer, totalRead), StandardCharsets.UTF_8);
            Map<String, Object> data = parseJson(raw);
            if (!(data instanceof Map) || !data.containsKey("result")) {
                throw new IllegalArgumentException("invalid gateway response");
            }
            Object result = data.get("result");
            if (deviceId != null) {
                Object responseDeviceId = data.get("device_id");
                if (!Objects.equals(deviceId, responseDeviceId)) {
                    throw new IllegalArgumentException("gateway device identity mismatch");
                }
            }
            return result;
        } catch (IOException | URISyntaxException | RuntimeException e) {
            throw new TransportUnresolved("Gateway request failed", e);
        }
    }

    @SuppressWarnings("unchecked")
    public Map<String, Object> available() throws TransportUnresolved {
        Object result = request("node1", Collections.singletonMap("operation", "availability"), null);
        if (!(result instanceof Map)) {
            throw new TransportUnresolved("invalid node availability");
        }
        return (Map<String, Object>) result;
    }

    private void release(Map<String, Object> original, Map<String, Object> entry) throws TransportUnresolved {
        if (Boolean.TRUE.equals(entry.get("released"))) {
            return;
        }
        try {
            String node = (String) original.get("selected_node");
            Map<String, Object> req = new HashMap<>();
            req.put("operation", "release");
            req.put("job_id", original.get("job_id"));
            req.put("attempt_id", original.get("attempt_id"));
            Object result = request(node, req, (String) original.get("selected_device_id"));
            if (result instanceof Map) {
                Map<String, Object> resultMap = (Map<String, Object>) result;
                if ("released".equals(resultMap.get("status"))) {
                    String[] keys = {"job_id", "attempt_id", "selected_node", "target_language"};
                    boolean matches = true;
                    for (String key : keys) {
                        if (!Objects.equals(resultMap.get(key), original.get(key))) {
                            matches = false;
                            break;
                        }
                    }
                    if (matches) {
                        entry.put("released", true);
                        save.save(state);
                    }
                }
            }
        } catch (TransportUnresolved e) {
            // Retry cleanup later; the result is durable in manager state.
        }
    }

    public void releasePending() {
        Object auftraegeObj = state.get("auftraege");
        if (!(auftraegeObj instanceof Map)) return;
        @SuppressWarnings("unchecked")
        Map<String, Object> auftraege = (Map<String, Object>) auftraegeObj;
        for (Object entryObj : auftraege.values()) {
            if (!(entryObj instanceof Map)) continue;
            @SuppressWarnings("unchecked")
            Map<String, Object> entry = (Map<String, Object>) entryObj;
            Object statusObj = entry.get("status");
            if (!(statusObj instanceof String)) continue;
            String status = (String) statusObj;
            if (!("completed".equals(status) || "rejected".equals(status) || "failed".equals(status))) continue;
            Object jobObj = entry.get("job");
            if (!(jobObj instanceof Map)) continue;
            try {
                release((Map<String, Object>) jobObj, entry);
            } catch (TransportUnresolved e) {
                // Ignore and continue with others
            }
        }
    }

    public void reject(Map<String, Object> job, Object reason) throws TransportUnresolved {
        String sourceSha256 = (String) job.get("source_sha256");
        String targetLanguage = (String) job.get("target_language");
        if (sourceSha256 == null || targetLanguage == null) return;
        String key = sourceSha256 + ":" + targetLanguage;
        Object auftraegeObj = state.get("auftraege");
        if (!(auftraegeObj instanceof Map)) return;
        @SuppressWarnings("unchecked")
        Map<String, Object> auftraege = (Map<String, Object>) auftraegeObj;
        Object entryObj = auftraege.get(key);
        if (!(entryObj instanceof Map)) return;
        @SuppressWarnings("unchecked")
        Map<String, Object> entry = (Map<String, Object>) entryObj;
        if (!"completed".equals(entry.get("status"))) return;
        Object jobObj = entry.get("job");
        if (!(jobObj instanceof Map)) return;
        @SuppressWarnings("unchecked")
        Map<String, Object> entryJob = (Map<String, Object>) jobObj;
        if (!Objects.equals(entryJob.get("attempt_id"), job.get("attempt_id"))) {
            throw new TransportUnresolved("rejected attempt identity mismatch");
        }
        entry.put("status", "rejected");
        entry.put("validation_error", reason != null ? reason.toString().substring(0, Math.min(500, reason.toString().length())) : "");
        save.save(state);
    }

    @SuppressWarnings("unchecked")
    public Map<String, Object> call(Map<String, Object> job) throws TransportUnresolved {
        if (job.get("source_sha256") == null || job.get("target_language") == null || job.get("selected_device_id") == null) {
            throw new IllegalArgumentException("missing source identity");
        }

        String sourceSha256 = (String) job.get("source_sha256");
        String targetLanguage = (String) job.get("target_language");
        String key = sourceSha256 + ":" + targetLanguage;

        Map<String, Object> auftraege = (Map<String, Object>) state.computeIfAbsent("auftraege", k -> new HashMap<>());
        Object entryObj = auftraege.get(key);
        Map<String, Object> entry = null;
        boolean fresh = false;

        if (entryObj instanceof Map) {
            entry = (Map<String, Object>) entryObj;
            if ("rejected".equals(entry.get("status"))) {
                release((Map<String, Object>) entry.get("job"), entry);
                if (!Boolean.TRUE.equals(entry.get("released"))) {
                    throw new TransportUnresolved("rejected attempt release is unresolved");
                }
                Map<String, Object> previous = entry;
                Map<String, Object> original = new HashMap<>(job);
                original.put("attempt_id", UUID.randomUUID().toString());
                entry = new HashMap<>();
                entry.put("job", original);
                entry.put("status", "submitted");
                List<Map<String, Object>> previousAttempts = new ArrayList<>((List<Map<String, Object>>) previous.getOrDefault("previous_attempts", new ArrayList<>()));
                Map<String, Object> prevRecord = new HashMap<>();
                prevRecord.put("job_id", ((Map<String, Object>) previous.get("job")).get("job_id"));
                prevRecord.put("attempt_id", ((Map<String, Object>) previous.get("job")).get("attempt_id"));
                prevRecord.put("selected_node", ((Map<String, Object>) previous.get("job")).get("selected_node"));
                prevRecord.put("validation_error", previous.get("validation_error"));
                previousAttempts.add(prevRecord);
                entry.put("previous_attempts", previousAttempts);
                auftraege.put(key, entry);
                save.save(state);
                fresh = true;
            }
        }

        if (entry == null) {
            Map<String, Object> original = new HashMap<>(job);
            original.put("attempt_id", UUID.randomUUID().toString());
            entry = new HashMap<>();
            entry.put("job", original);
            entry.put("status", "submitted");
            auftraege.put(key, entry);
            save.save(state);
            fresh = true;
        }

        Map<String, Object> original = (Map<String, Object>) entry.get("job");
        job.putAll(original);

        Object responseObj = entry.get("response");
        if (responseObj != null) {
            release(original, entry);
            return (Map<String, Object>) responseObj;
        }

        if ("failed".equals(entry.get("status"))) {
            throw new TransportUnresolved("attempt requires reconciliation");
        }

        Object status = null;
        if (fresh) {
            try {
                Map<String, Object> req = new HashMap<>();
                req.put("operation", "execute");
                req.put("job", original);
                status = request((String) original.get("selected_node"), req, (String) original.get("selected_device_id"));
            } catch (TransportUnresolved e) {
                // The request may have been accepted. Query, never resend.
            }
        }

        long deadline = clock.currentTimeMillis() + TimeUnit.SECONDS.toMillis(timeout);
        while (true) {
            if (status == null) {
                Map<String, Object> req = new HashMap<>();
                req.put("operation", "status");
                req.put("job_id", original.get("job_id"));
                req.put("attempt_id", original.get("attempt_id"));
                status = request((String) original.get("selected_node"), req, (String) original.get("selected_device_id"));
            }

            if (!(status instanceof Map)) {
                throw new TransportUnresolved("attempt is not known by the node");
            }
            Map<String, Object> statusMap = (Map<String, Object>) status;

            String[] keys = {"job_id", "attempt_id", "selected_node", "target_language"};
            for (String k : keys) {
                if (!Objects.equals(statusMap.get(k), original.get(k))) {
                    throw new TransportUnresolved("status identity mismatch");
                }
            }

            Object stateObj = statusMap.get("status");
            if (!(stateObj instanceof String)) {
                throw new TransportUnresolved("status identity mismatch");
            }
            String stateStr = (String) stateObj;

            if ("completed".equals(stateStr)) {
                Object response = statusMap.get("response");
                if (!(response instanceof Map)) {
                    throw new TransportUnresolved("invalid translation result");
                }
                Map<String, Object> responseMap = (Map<String, Object>) response;
                if (!"ok".equals(responseMap.get("status"))) {
                    throw new TransportUnresolved("invalid translation result");
                }
                for (String k : Arrays.asList("job_id", "selected_node", "target_language")) {
                    if (!Objects.equals(responseMap.get(k), original.get(k))) {
                        throw new TransportUnresolved("invalid translation result");
                    }
                }
                if (!(responseMap.get("code") instanceof String) || ((String) responseMap.get("code")).trim().isEmpty()) {
                    throw new TransportUnresolved("invalid translation result");
                }
                entry.put("response", responseMap);
                entry.put("status", "completed");
                save.save(state);
                release(original, entry);
                return responseMap;
            }

            if ("failed".equals(stateStr) || "unknown".equals(stateStr)) {
                entry.put("status", stateStr);
                save.save(state);
                if ("failed".equals(stateStr)) {
                    release(original, entry);
                }
                throw new TransportUnresolved("attempt requires reconciliation");
            }

            if (!"running".equals(stateStr) || clock.currentTimeMillis() >= deadline) {
                throw new TransportUnresolved("attempt is unresolved");
            }

            try {
                sleep.sleep(interval * 1000L);
            } catch (InterruptedException e) {
                Thread.currentThread().interrupt();
                throw new TransportUnresolved("attempt is unresolved", e);
            }
            status = null;
        }
    }

    private String toJson(Object obj) {
        if (obj == null) return "null";
        if (obj instanceof String) {
            return "\"" + escapeJsonString((String) obj) + "\"";
        }
        if (obj instanceof Number || obj instanceof Boolean) {
            return obj.toString();
        }
        if (obj instanceof Map) {
            StringBuilder sb = new StringBuilder();
            sb.append("{");
            boolean first = true;
            @SuppressWarnings("unchecked")
            Map<Object, Object> map = (Map<Object, Object>) obj;
            for (Map.Entry<Object, Object> entry : map.entrySet()) {
                if (first) first = false; else sb.append(",");
                sb.append(toJson(entry.getKey())).append(":").append(toJson(entry.getValue()));
            }
            sb.append("}");
            return sb.toString();
        }
        if (obj instanceof Collection) {
            StringBuilder sb = new StringBuilder();
            sb.append("[");
            boolean first = true;
            for (Object elem : (Collection<?>) obj) {
                if (first) first = false; else sb.append(",");
                sb.append(toJson(elem));
            }
            sb.append("]");
            return sb.toString();
        }
        return "\"" + escapeJsonString(obj.toString()) + "\"";
    }

    private String escapeJsonString(String s) {
        return s.replace("\\", "\\\\")
                .replace("\"", "\\\"")
                .replace("\b", "\\b")
                .replace("\f", "\\f")
                .replace("\n", "\\n")
                .replace("\r", "\\r")
                .replace("\t", "\\t");
    }

    @SuppressWarnings("unchecked")
    private Map<String, Object> parseJson(String json) {
        json = json.trim();
        if (json.startsWith("{") && json.endsWith("}")) {
            Map<String, Object> map = new HashMap<>();
            int i = 1;
            while (i < json.length() - 1) {
                i = skipWhitespace(json, i);
                if (json.charAt(i) == '"') {
                    String key = parseJsonString(json, i);
                    i += key.length() + 2;
                    i = skipWhitespace(json, i);
                    if (json.charAt(i) != ':') throw new IllegalArgumentException("Invalid JSON");
                    i++;
                    i = skipWhitespace(json, i);
                    Object value = parseJsonValue(json, i);
                    int valueLen = getValueLength(json, i);
                    i += valueLen;
                    map.put(key, value);
                    i = skipWhitespace(json, i);
                    if (i < json.length() - 1 && json.charAt(i) == ',') {
                        i++;
                    }
                } else {
                    break;
                }
            }
            return map;
        }
        throw new IllegalArgumentException("Invalid JSON");
    }

    private int skipWhitespace(String s, int i) {
        while (i < s.length() && Character.isWhitespace(s.charAt(i))) i++;
        return i;
    }

    private String parseJsonString(String s, int start) {
        if (s.charAt(start) != '"') throw new IllegalArgumentException();
        int i = start + 1;
        StringBuilder sb = new StringBuilder();
        while (i < s.length()) {
            char c = s.charAt(i);
            if (c == '\\') {
                i++;
                if (i >= s.length()) break;
                char next = s.charAt(i);
                switch (next) {
                    case 'b': sb.append('\b'); break;
                    case 'f': sb.append('\f'); break;
                    case 'n': sb.append('\n'); break;
                    case 'r': sb.append('\r'); break;
                    case 't': sb.append('\t'); break;
                    case '\\': sb.append('\\'); break;
                    case '"': sb.append('"'); break;
                    default: sb.append(next); break;
                }
                i++;
            } else if (c == '"') {
                return sb.toString();
            } else {
                sb.append(c);
                i++;
            }
        }
        throw new IllegalArgumentException("Unterminated string");
    }

    private Object parseJsonValue(String s, int start) {
        int i = skipWhitespace(s, start);
        if (i >= s.length()) throw new IllegalArgumentException();
        char c = s.charAt(i);
        if (c == '"') {
            return parseJsonString(s, i);
        } else if (c == '{') {
            int depth = 0;
            int end = i;
            for (; end < s.length(); end++) {
                if (s.charAt(end) == '{') depth++;
                else if (s.charAt(end) == '}') depth--;
                if (depth == 0) break;
            }
            if (depth != 0) throw new IllegalArgumentException();
            return parseJson(s.substring(i, end + 1));
        } else if (c == '[') {
            int depth = 0;
            int end = i;
            for (; end < s.length(); end++) {
                if (s.charAt(end) == '[') depth++;
                else if (s.charAt(end) == ']') depth--;
                if (depth == 0) break;
            }
            if (depth != 0) throw new IllegalArgumentException();
            return parseJsonArray(s.substring(i, end + 1));
        } else if (c == 't' && s.startsWith("true", i)) {
            return Boolean.TRUE;
        } else if (c == 'f' && s.startsWith("false", i)) {
            return Boolean.FALSE;
        } else if (c == 'n' && s.startsWith("null", i)) {
            return null;
        } else {
            // Number
            int end = i;
            while (end < s.length() && (Character.isDigit(s.charAt(end)) || s.charAt(end) == '.' || s.charAt(end) == '-' || s.charAt(end) == 'e' || s.charAt(end) == 'E')) {
                end++;
            }
            String numStr = s.substring(i, end);
            try {
                if (numStr.contains(".") || numStr.contains("e") || numStr.contains("E")) {
                    return Double.parseDouble(numStr);
                } else {
                    return Long.parseLong(numStr);
                }
            } catch (NumberFormatException e) {
                throw new IllegalArgumentException(e);
            }
        }
    }

    private int getValueLength(String s, int start) {
        int i = skipWhitespace(s, start);
        if (i >= s.length()) return 0;
        char c = s.charAt(i);
        if (c == '"') {
            int j = i + 1;
            while (j < s.length()) {
                char ch = s.charAt(j);
                if (ch == '"') {
                    return j - i + 1;
                } else if (ch == '\\') {
                    j += 2;
                } else {
                    j++;
                }
            }
            return s.length() - i;
        } else if (c == '{') {
            int depth = 0;
            int j = i;
            for (; j < s.length(); j++) {
                if (s.charAt(j) == '{') depth++;
                else if (s.charAt(j) == '}') depth--;
                if (depth == 0) break;
            }
            return j - i + 1;
        } else if (c == '[') {
            int depth = 0;
            int j = i;
            for (; j < s.length(); j++) {
                if (s.charAt(j) == '[') depth++;
                else if (s.charAt(j) == ']') depth--;
                if (depth == 0) break;
            }
            return j - i + 1;
        } else {
            int j = i;
            while (j < s.length() && !Character.isWhitespace(s.charAt(j)) && ",}]".indexOf(s.charAt(j)) == -1) {
                j++;
            }
            return j - i;
        }
    }

    @SuppressWarnings("unchecked")
    private List<Object> parseJsonArray(String json) {
        List<Object> list = new ArrayList<>();
        int i = 1;
        while (i < json.length() - 1) {
            i = skipWhitespace(json, i);
            if (i >= json.length() - 1) break;
            Object value = parseJsonValue(json, i);
            int valueLen = getValueLength(json, i);
            i += valueLen;
            list.add(value);
            i = skipWhitespace(json, i);
            if (i < json.length() - 1 && json.charAt(i) == ',') {
                i++;
            }
        }
        return list;
    }
}
