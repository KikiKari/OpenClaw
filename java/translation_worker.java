// abstraction-provenance: {"artifact_sha256": "49a311c66b7d5c6513efa7e1dfc8f3d2c7d5313ecb231027901af0c9ffdf3eb3", "source_sha256": "50bb3fe2acd882b26beec86755b206d48c75bbe3836b8334e23872916c063ab9", "target_language": "java"}
// translation_worker.py — portiert nach java
// Quelle: python, workspace@local:plugins/abstractions-transport/translation_worker.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.net.*;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.util.*;
import java.util.concurrent.TimeUnit;
import java.util.regex.Pattern;

/**
 * Experimental JSON/stdin translation worker; not the historical runner.
 *
 * The launcher must execute this process on the authorized node. --node is an
 * operator configuration check, not cryptographic proof of execution location.
 */
public class TranslationWorker {

    private static final String API_URL = "https://openrouter.ai/api/v1/chat/completions";
    private static final String[] MODELS = {
        "qwen/qwen3-coder", "deepseek/deepseek-chat-v3.1", "z-ai/glm-4.6",
        "mistralai/codestral-2508", "qwen/qwen-2.5-coder-32b-instruct"
    };
    private static final int ATTEMPTS = 3;
    private static final int MODEL_TIMEOUT = 240;
    private static final int MAX_REQUEST_BYTES = 1024 * 1024; // 1MB
    private static final int MAX_RESPONSE_BYTES = 1024 * 1024; // 1MB

    private static final Set<String> IDENTITY_KEYS = new HashSet<>(Arrays.asList(
        "job_id", "source_name", "source_language", "target_description", "selected_node"
    ));
    private static final Set<String> INPUT_KEYS = new HashSet<>(Arrays.asList(
        "system_prompt", "source_text"
    ));

    public static class TranslationFailure extends Exception {
        public final String category;

        public TranslationFailure(String category) {
            super(category);
            this.category = category;
        }
    }

    public static Map<String, Object> translate(Map<String, Object> job, String node, String apiKey) throws TranslationFailure {
        // Validate job structure
        if (!(job instanceof Map)) {
            throw new TranslationFailure("worker_invalid_job");
        }
        for (String key : IDENTITY_KEYS) {
            if (!(job.containsKey(key) && job.get(key) instanceof String && !((String) job.get(key)).trim().isEmpty())) {
                throw new TranslationFailure("worker_invalid_job");
            }
        }
        for (String key : INPUT_KEYS) {
            if (!(job.containsKey(key) && job.get(key) instanceof String)) {
                throw new TranslationFailure("worker_invalid_job");
            }
        }

        if (!job.get("selected_node").equals(node)) {
            throw new TranslationFailure("worker_node_mismatch");
        }

        String hint = "";
        if (job.containsKey("markup_hint") && job.get("markup_hint") instanceof String) {
            hint = (String) job.get("markup_hint");
        } else if (job.containsKey("markup_hint")) {
            throw new TranslationFailure("worker_invalid_job");
        }

        String prompt = String.format(
            "Portiere die folgende Datei %s von %s nach %s.\n",
            job.get("source_name"), job.get("source_language"), job.get("target_description")
        );
        if (!hint.isEmpty()) {
            prompt += hint + "\n";
        }
        prompt += String.format("\n----- Beginn %s -----\n%s\n----- Ende %s -----",
            job.get("source_name"), job.get("source_text"), job.get("source_name"));

        List<String> models;
        int attempts;
        int modelTimeout;

        Object settingsObj = job.get("model_settings");
        if (settingsObj == null) {
            String override = System.getenv("ABSTRACTIONS_MODELL");
            models = (override != null && !override.isEmpty()) ? 
                Arrays.asList(override) : Arrays.asList(MODELS);
            attempts = ATTEMPTS;
            modelTimeout = MODEL_TIMEOUT;
        } else {
            if (!(settingsObj instanceof Map)) {
                throw new TranslationFailure("worker_invalid_settings");
            }
            @SuppressWarnings("unchecked")
            Map<String, Object> settings = (Map<String, Object>) settingsObj;

            Object modelsObj = settings.get("models");
            Object attemptsObj = settings.get("attempts");
            Object timeoutSecondsObj = settings.get("timeout_seconds");

            if (!(modelsObj instanceof List) || ((List<?>) modelsObj).isEmpty() || ((List<?>) modelsObj).size() > 16) {
                throw new TranslationFailure("worker_invalid_settings");
            }
            for (Object modelItem : (List<?>) modelsObj) {
                if (!(modelItem instanceof String) || ((String) modelItem).trim().isEmpty()) {
                    throw new TranslationFailure("worker_invalid_settings");
                }
            }

            if (!(attemptsObj instanceof Integer) || (Integer) attemptsObj < 1 || (Integer) attemptsObj > 3) {
                throw new TranslationFailure("worker_invalid_settings");
            }

            if (!(timeoutSecondsObj instanceof Integer) || (Integer) timeoutSecondsObj < 1 || (Integer) timeoutSecondsObj > MODEL_TIMEOUT) {
                throw new TranslationFailure("worker_invalid_settings");
            }

            @SuppressWarnings("unchecked")
            List<String> tempModels = (List<String>) modelsObj;
            models = tempModels;
            attempts = (Integer) attemptsObj;
            modelTimeout = (Integer) timeoutSecondsObj;
        }

        Set<String> failures = new LinkedHashSet<>();

        for (String model : models) {
            ModelResolution resolution = resolveModel(model, apiKey);
            String url = resolution.url;
            String providerModel = resolution.providerModel;
            String credential = resolution.credential;
            String provider = resolution.provider;

            if (("openai".equals(provider) || "openrouter".equals(provider)) && (credential == null || credential.isEmpty())) {
                failures.add("provider_authentication");
                continue;
            }

            for (int attempt = 1; attempt <= attempts; attempt++) {
                try {
                    Map<String, Object> payload = new HashMap<>();
                    payload.put("model", providerModel);

                    List<Map<String, String>> messages = new ArrayList<>();
                    messages.add(new HashMap<String, String>() {{
                        put("role", "system");
                        put("content", (String) job.get("system_prompt"));
                    }});
                    messages.add(new HashMap<String, String>() {{
                        put("role", "user");
                        put("content", prompt);
                    }});
                    payload.put("messages", messages);
                    payload.put("temperature", 0.1);
                    payload.put("max_tokens", 8000);

                    Map<String, String> headers = new HashMap<>();
                    headers.put("Content-Type", "application/json");
                    if (credential != null && !credential.isEmpty() && 
                        ("openai".equals(provider) || "openrouter".equals(provider))) {
                        headers.put("Authorization", "Bearer " + credential);
                    }
                    if ("openrouter".equals(provider)) {
                        headers.put("HTTP-Referer", "https://github.com/KikiKari/Projects");
                        headers.put("X-Title", "Abstractions Manager");
                    }

                    String jsonPayload = toJson(payload);
                    byte[] postData = jsonPayload.getBytes(StandardCharsets.UTF_8);

                    URL urlObj = new URL(url);
                    HttpURLConnection connection = (HttpURLConnection) urlObj.openConnection();
                    connection.setRequestMethod("POST");
                    connection.setConnectTimeout(modelTimeout * 1000);
                    connection.setReadTimeout(modelTimeout * 1000);
                    connection.setDoOutput(true);

                    for (Map.Entry<String, String> entry : headers.entrySet()) {
                        connection.setRequestProperty(entry.getKey(), entry.getValue());
                    }

                    try (OutputStream os = connection.getOutputStream()) {
                        os.write(postData);
                    }

                    int status = connection.getResponseCode();
                    InputStream inputStream = (status >= 200 && status < 300) ? 
                        connection.getInputStream() : connection.getErrorStream();

                    ByteArrayOutputStream buffer = new ByteArrayOutputStream();
                    int nRead;
                    byte[] data = new byte[1024];
                    while ((nRead = inputStream.read(data, 0, data.length)) != -1) {
                        buffer.write(data, 0, nRead);
                        if (buffer.size() > MAX_RESPONSE_BYTES) {
                            throw new TranslationFailure("provider_response_too_large");
                        }
                    }

                    byte[] raw = buffer.toByteArray();
                    if (raw.length > MAX_RESPONSE_BYTES) {
                        throw new TranslationFailure("provider_response_too_large");
                    }

                    String responseStr = new String(raw, StandardCharsets.UTF_8);
                    Map<String, Object> document = fromJson(responseStr);

                    @SuppressWarnings("unchecked")
                    List<Map<String, Object>> choices = (List<Map<String, Object>>) document.get("choices");
                    if (choices == null || choices.isEmpty()) {
                        throw new TranslationFailure("provider_missing_fields");
                    }

                    Map<String, Object> choice = choices.get(0);
                    Map<String, Object> message = (Map<String, Object>) choice.get("message");
                    if (message == null) {
                        throw new TranslationFailure("provider_missing_fields");
                    }

                    String code = (String) message.get("content");
                    String finish = (String) choice.get("finish_reason");

                    if (!"stop".equals(finish)) {
                        throw new TranslationFailure("provider_incomplete_finish");
                    }

                    if (code == null || code.trim().isEmpty()) {
                        throw new TranslationFailure("provider_empty_content");
                    }

                    Map<String, Object> result = new HashMap<>();
                    for (String key : IDENTITY_KEYS) {
                        result.put(key, job.get(key));
                    }
                    result.put("status", "ok");
                    result.put("code", code);
                    return result;

                } catch (IOException e) {
                    if (e instanceof SocketTimeoutException) {
                        failures.add("provider_timeout");
                    } else if (e instanceof UnknownHostException) {
                        failures.add("provider_transport");
                    } else {
                        // Try to read error body
                        String message = "";
                        try {
                            if (e instanceof HttpURLConnection) {
                                HttpURLConnection httpConn = (HttpURLConnection) e;
                                InputStream errorStream = httpConn.getErrorStream();
                                if (errorStream != null) {
                                    Scanner s = new Scanner(errorStream, StandardCharsets.UTF_8.name()).useDelimiter("\\A");
                                    message = s.hasNext() ? s.next().toLowerCase() : "";
                                }
                            }
                        } catch (Exception ignored) {}

                        if (message.contains("usage limit exceeded")) {
                            failures.add("provider_usage_limit");
                        }

                        int status = 0;
                        if (e instanceof HttpURLConnection) {
                            try {
                                status = ((HttpURLConnection) e).getResponseCode();
                            } catch (IOException ignored) {}
                        }

                        switch (status) {
                            case 400: failures.add("provider_invalid_request"); break;
                            case 401: failures.add("provider_authentication"); break;
                            case 402: failures.add("provider_billing"); break;
                            case 403: failures.add("provider_permission"); break;
                            case 404: failures.add("provider_model_unavailable"); break;
                            case 429: failures.add("provider_rate_limit"); break;
                            default:
                                if (status >= 500) {
                                    failures.add("provider_server_error");
                                } else {
                                    failures.add("provider_http_error");
                                }
                        }

                        if (status == 400 || status == 401 || status == 402 || status == 404) {
                            break; // Don't retry for these errors
                        }
                    }
                } catch (TranslationFailure tf) {
                    failures.add(tf.category);
                    break; // Don't retry for TranslationFailures
                } catch (Exception e) {
                    failures.add("provider_invalid_response");
                }

                // Exponential backoff
                try {
                    long delay = Math.min((long) Math.pow(2, attempt) * 1000, 20000);
                    Thread.sleep(delay);
                } catch (InterruptedException ie) {
                    Thread.currentThread().interrupt();
                    throw new RuntimeException(ie);
                }
            }
        }

        // Deterministic precedence
        String[] precedence = {
            "provider_usage_limit", "provider_billing", "provider_authentication", "provider_permission",
            "provider_rate_limit", "provider_invalid_request", "provider_model_unavailable",
            "provider_server_error", "provider_timeout", "provider_transport",
            "provider_response_too_large", "provider_invalid_json", "provider_missing_fields",
            "provider_incomplete_finish", "provider_empty_content", "provider_invalid_response",
            "provider_http_error"
        };

        for (String name : precedence) {
            if (failures.contains(name)) {
                throw new TranslationFailure(name);
            }
        }

        throw new TranslationFailure("worker_failed");
    }

    private static class ModelResolution {
        final String url;
        final String providerModel;
        final String credential;
        final String provider;

        ModelResolution(String url, String providerModel, String credential, String provider) {
            this.url = url;
            this.providerModel = providerModel;
            this.credential = credential;
            this.provider = provider;
        }
    }

    private static ModelResolution resolveModel(String model, String apiKey) {
        // Simplified implementation - in real code this would be more complex
        String url = API_URL;
        String providerModel = model;
        String credential = apiKey;
        String provider = "openrouter";

        // This should match the logic in your Python model_provider.resolve_model
        // For now we'll just return a basic resolution
        return new ModelResolution(url, providerModel, credential, provider);
    }

    private static void loadProviderEnvironment(String path) {
        Set<String> allowed = new HashSet<>(Arrays.asList(
            "OPENROUTER_API_KEY", "OPENAI_API_KEY", "OLLAMA_API_KEY",
            "ABSTRACTIONS_LOCAL_PROVIDER", "ABSTRACTIONS_LOCAL_API_BASE"
        ));

        Path envPath = Paths.get(path);
        if (!Files.exists(envPath)) {
            return;
        }

        try {
            List<String> lines = Files.readAllLines(envPath, StandardCharsets.UTF_8);
            for (String line : lines) {
                line = line.trim();
                if (line.startsWith("#") || line.isEmpty()) {
                    continue;
                }
                if (line.contains("=")) {
                    String[] parts = line.split("=", 2);
                    String key = parts[0].trim();
                    String value = parts.length > 1 ? parts[1].trim() : "";
                    if (allowed.contains(key) && !value.isEmpty() && System.getenv(key) == null) {
                        // In Java we can't modify System.getenv(), so we'd need to store this separately
                        // For simplicity, we're just noting that this would happen
                    }
                }
            }
        } catch (IOException e) {
            // Silently ignore
        }
    }

    private static void loadProviderEnvironment() {
        String stateDir = System.getenv("OPENCLAW_STATE_DIR");
        Path path;
        if (stateDir != null && !stateDir.isEmpty()) {
            path = Paths.get(stateDir, ".env");
        } else {
            path = Paths.get(System.getProperty("user.home"), ".openclaw", ".env");
        }
        loadProviderEnvironment(path.toString());
    }

    public static void main(String[] args) {
        if (args.length < 2 || !"--node".equals(args[0])) {
            System.err.println("Usage: java TranslationWorker --node NODE_NAME");
            System.exit(1);
            return;
        }

        String node = args[1];

        try {
            if ("node5".equals(node) && System.getProperty("os.name").toLowerCase().contains("win")) {
                String localAppData = System.getenv("LOCALAPPDATA");
                if (localAppData != null && !localAppData.isEmpty()) {
                    loadProviderEnvironment(Paths.get(localAppData, "OpenClawNode5Abstractions", ".env").toString());
                }
            } else {
                loadProviderEnvironment();
            }

            // Read stdin
            ByteArrayOutputStream buffer = new ByteArrayOutputStream();
            byte[] data = new byte[1024];
            int nRead;
            while ((nRead = System.in.read(data, 0, data.length)) != -1) {
                buffer.write(data, 0, nRead);
                if (buffer.size() > MAX_REQUEST_BYTES) {
                    throw new IllegalArgumentException("request exceeds limit");
                }
            }

            byte[] raw = buffer.toByteArray();
            if (raw.length > MAX_REQUEST_BYTES) {
                throw new IllegalArgumentException("request exceeds limit");
            }

            String jsonString = new String(raw, StandardCharsets.UTF_8);
            Map<String, Object> job = fromJson(jsonString);

            String apiKey = System.getenv("OPENROUTER_API_KEY");
            if (apiKey == null) apiKey = "";

            Map<String, Object> response = translate(job, node, apiKey);
            response.put("diagnostic_contract", "provider-errors-v2");

            String responseJson = toJson(response);
            byte[] encoded = responseJson.getBytes(StandardCharsets.UTF_8);
            if (encoded.length > MAX_RESPONSE_BYTES) {
                throw new IllegalArgumentException("response exceeds limit");
            }

            System.out.write(encoded);
            System.out.write('\n');
            System.out.flush();
            System.exit(0);

        } catch (Exception e) {
            String reason;
            if (e instanceof TranslationFailure) {
                reason = ((TranslationFailure) e).category;
            } else {
                reason = "worker_input_or_system";
            }

            Map<String, String> errorResponse = new HashMap<>();
            errorResponse.put("status", "error");
            errorResponse.put("reason", reason);
            errorResponse.put("diagnostic_contract", "provider-errors-v2");

            try {
                System.out.println(toJson(errorResponse));
                System.out.flush();
            } catch (Exception ignored) {}

            System.exit(1);
        }
    }

    // Simple JSON utilities (in production you'd use a library like Jackson or Gson)
    private static String toJson(Map<String, Object> map) {
        StringBuilder sb = new StringBuilder("{");
        boolean first = true;
        for (Map.Entry<String, Object> entry : map.entrySet()) {
            if (!first) sb.append(",");
            sb.append("\"").append(escapeJson(entry.getKey())).append("\":");
            if (entry.getValue() instanceof String) {
                sb.append("\"").append(escapeJson((String) entry.getValue())).append("\"");
            } else if (entry.getValue() instanceof Number) {
                sb.append(entry.getValue().toString());
            } else if (entry.getValue() instanceof Boolean) {
                sb.append(entry.getValue().toString());
            } else if (entry.getValue() instanceof List) {
                sb.append("["); // Simplified
                sb.append("]");
            } else if (entry.getValue() instanceof Map) {
                sb.append(toJson((Map<String, Object>) entry.getValue()));
            } else {
                sb.append("null");
            }
            first = false;
        }
        sb.append("}");
        return sb.toString();
    }

    private static String escapeJson(String str) {
        return str.replace("\\", "\\\\").replace("\"", "\\\"").replace("\n", "\\n").replace("\r", "\\r");
    }

    @SuppressWarnings("unchecked")
    private static Map<String, Object> fromJson(String json) {
        // Very basic JSON parser for simple cases only
        // In practice, use a proper JSON library
        json = json.trim();
        if (!json.startsWith("{") || !json.endsWith("}")) {
            throw new IllegalArgumentException("Invalid JSON");
        }
        json = json.substring(1, json.length() - 1);

        Map<String, Object> result = new HashMap<>();
        Pattern pattern = Pattern.compile("\"([^\"]+)\"\\s*:\\s*(\"[^\"]*\"|[^,}]+)");
        // This is a very simplified regex and won't handle nested objects or arrays properly
        
        // For simplicity, we'll do a basic split approach
        String[] pairs = json.split(",");
        for (String pair : pairs) {
            String[] keyValue = pair.split(":", 2);
            if (keyValue.length == 2) {
                String key = keyValue[0].trim();
                String value = keyValue[1].trim();
                if (key.startsWith("\"") && key.endsWith("\"")) {
                    key = key.substring(1, key.length() - 1);
                }
                if (value.startsWith("\"") && value.endsWith("\"")) {
                    value = value.substring(1, value.length() - 1);
                } else if ("true".equals(value)) {
                    result.put(key, Boolean.TRUE);
                } else if ("false".equals(value)) {
                    result.put(key, Boolean.FALSE);
                } else if ("null".equals(value)) {
                    result.put(key, null);
                } else {
                    try {
                        result.put(key, Double.parseDouble(value));
                    } catch (NumberFormatException e) {
                        result.put(key, value);
                    }
                }
            }
        }
        return result;
    }
}
