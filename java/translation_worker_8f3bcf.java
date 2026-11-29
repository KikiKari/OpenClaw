// abstraction-provenance: {"artifact_sha256": "c10ac8dd007a52d4fd5d9d162f5c5419d19cd09d867b2f0b722c3a83bf9014c0", "source_sha256": "8f3bcfeb907857210afe8682d8b39371aa2b135cef0d4ae2ff8cc04bbf3eef79", "target_language": "java"}
// translation_worker.py — portiert nach java
// Quelle: python, workspace@local:abstraction-manager/development/translation_worker.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.net.*;
import java.nio.charset.StandardCharsets;
import java.util.*;
import java.util.concurrent.TimeUnit;
import javax.net.ssl.HttpsURLConnection;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.node.ObjectNode;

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
    
    private static final ObjectMapper objectMapper = new ObjectMapper();
    
    public static Map<String, Object> translate(Map<String, Object> job, String node, String apiKey) throws Exception {
        return translate(job, node, apiKey, MODEL_TIMEOUT);
    }
    
    public static Map<String, Object> translate(Map<String, Object> job, String node, String apiKey, int modelTimeout) throws Exception {
        // Validate job structure
        if (job == null || !isValidJob(job)) {
            throw new IllegalArgumentException("invalid job");
        }
        
        if (!job.get("selected_node").equals(node)) {
            throw new IllegalArgumentException("job does not match configured node");
        }
        
        if (apiKey == null || apiKey.trim().isEmpty()) {
            throw new IllegalArgumentException("OPENROUTER_API_KEY is missing");
        }
        
        String hint = (String) job.getOrDefault("markup_hint", "");
        if (hint == null) {
            throw new IllegalArgumentException("invalid markup hint");
        }
        
        String sourceName = (String) job.get("source_name");
        String sourceLanguage = (String) job.get("source_language");
        String targetDescription = (String) job.get("target_description");
        String sourceText = (String) job.get("source_text");
        String systemPrompt = (String) job.get("system_prompt");
        
        String prompt = String.format(
            "Portiere die folgende Datei %s von %s nach %s.\n", 
            sourceName, sourceLanguage, targetDescription
        );
        
        if (!hint.isEmpty()) {
            prompt += hint + "\n";
        }
        prompt += String.format("\n----- Beginn %s -----\n%s\n----- Ende %s -----", 
                               sourceName, sourceText, sourceName);
        
        // Handle model settings
        List<String> models;
        int attempts;
        int timeoutSeconds;
        
        Map<String, Object> settings = (Map<String, Object>) job.get("model_settings");
        if (settings == null) {
            String override = System.getenv("ABSTRACTIONS_MODELL");
            models = (override != null && !override.trim().isEmpty()) ? 
                     Arrays.asList(override) : Arrays.asList(MODELS);
            attempts = ATTEMPTS;
            timeoutSeconds = modelTimeout;
        } else {
            if (!(settings instanceof Map)) {
                throw new IllegalArgumentException("invalid model settings");
            }
            
            Object modelsObj = settings.get("models");
            Object attemptsObj = settings.get("attempts");
            Object timeoutObj = settings.get("timeout_seconds");
            
            if (!(modelsObj instanceof List) || ((List<?>) modelsObj).isEmpty() || ((List<?>) modelsObj).size() > 10 ||
                ((List<?>) modelsObj).stream().anyMatch(m -> !(m instanceof String) || ((String) m).trim().isEmpty()) ||
                !(attemptsObj instanceof Integer) || (int) attemptsObj < 1 || (int) attemptsObj > 3 ||
                !(timeoutObj instanceof Integer) || (int) timeoutObj < 1 || (int) timeoutObj > MODEL_TIMEOUT) {
                throw new IllegalArgumentException("invalid model settings");
            }
            
            models = (List<String>) modelsObj;
            attempts = (Integer) attemptsObj;
            timeoutSeconds = (Integer) timeoutObj;
        }
        
        // Try each model
        for (String model : models) {
            for (int attempt = 1; attempt <= attempts; attempt++) {
                try {
                    Map<String, Object> payload = new HashMap<>();
                    payload.put("model", model);
                    
                    List<Map<String, String>> messages = new ArrayList<>();
                    messages.add(Map.of("role", "system", "content", systemPrompt));
                    messages.add(Map.of("role", "user", "content", prompt));
                    payload.put("messages", messages);
                    payload.put("temperature", 0.1);
                    payload.put("max_tokens", 8000);
                    
                    String jsonPayload = objectMapper.writeValueAsString(payload);
                    byte[] postData = jsonPayload.getBytes(StandardCharsets.UTF_8);
                    
                    URL url = new URL(API_URL);
                    HttpsURLConnection conn = (HttpsURLConnection) url.openConnection();
                    conn.setRequestMethod("POST");
                    conn.setRequestProperty("Authorization", "Bearer " + apiKey.trim());
                    conn.setRequestProperty("Content-Type", "application/json");
                    conn.setRequestProperty("HTTP-Referer", "https://github.com/KikiKari/Projects");
                    conn.setRequestProperty("X-Title", "Abstractions Manager");
                    conn.setDoOutput(true);
                    conn.setConnectTimeout(timeoutSeconds * 1000);
                    conn.setReadTimeout(timeoutSeconds * 1000);
                    
                    try (OutputStream os = conn.getOutputStream()) {
                        os.write(postData);
                    }
                    
                    int responseCode = conn.getResponseCode();
                    if (responseCode >= 200 && responseCode < 300) {
                        StringBuilder responseBuilder = new StringBuilder();
                        try (BufferedReader reader = new BufferedReader(
                                new InputStreamReader(conn.getInputStream(), StandardCharsets.UTF_8))) {
                            String line;
                            while ((line = reader.readLine()) != null) {
                                responseBuilder.append(line);
                                if (responseBuilder.length() > MAX_RESPONSE_BYTES) {
                                    throw new RuntimeException("model response exceeds limit");
                                }
                            }
                        }
                        
                        JsonNode rootNode = objectMapper.readTree(responseBuilder.toString());
                        JsonNode choices = rootNode.get("choices");
                        if (choices != null && choices.isArray() && choices.size() > 0) {
                            JsonNode choice = choices.get(0);
                            JsonNode message = choice.get("message");
                            String finishReason = choice.get("finish_reason").asText();
                            
                            if ("stop".equals(finishReason) && message != null) {
                                String code = message.get("content").asText();
                                if (code != null && !code.trim().isEmpty()) {
                                    Map<String, Object> result = new HashMap<>();
                                    result.put("id", job.get("id"));
                                    result.put("source_name", job.get("source_name"));
                                    result.put("target_description", job.get("target_description"));
                                    result.put("status", "ok");
                                    result.put("code", code);
                                    return result;
                                }
                            }
                        }
                        throw new RuntimeException("model response incomplete");
                    } else if (responseCode == 400 || responseCode == 401 || 
                              responseCode == 402 || responseCode == 404) {
                        break; // Don't retry for these HTTP errors
                    }
                } catch (Exception e) {
                    if (attempt == attempts) {
                        // If this is the last attempt, rethrow
                        throw e;
                    }
                    // Sleep before retrying
                    try {
                        Thread.sleep(Math.min((long)Math.pow(2, attempt) * 1000, 20000));
                    } catch (InterruptedException ie) {
                        Thread.currentThread().interrupt();
                        throw new RuntimeException(ie);
                    }
                }
            }
        }
        
        throw new RuntimeException("no model returned a complete response");
    }
    
    private static boolean isValidJob(Map<String, Object> job) {
        String[] identityFields = {"id", "source_name", "target_description"};
        String[] inputFields = {"source_language", "source_text", "system_prompt", "selected_node"};
        
        for (String field : identityFields) {
            Object value = job.get(field);
            if (!(value instanceof String) || ((String) value).trim().isEmpty()) {
                return false;
            }
        }
        
        for (String field : inputFields) {
            Object value = job.get(field);
            if (!(value instanceof String) || ((String) value).trim().isEmpty()) {
                return false;
            }
        }
        
        return true;
    }
    
    public static void main(String[] args) {
        if (args.length != 2 || !"--node".equals(args[0])) {
            System.err.println("Usage: java TranslationWorker --node <node-name>");
            System.exit(1);
            return;
        }
        
        String node = args[1];
        String apiKey = System.getenv("OPENROUTER_API_KEY");
        if (apiKey == null) {
            apiKey = "";
        }
        
        try {
            // Read from stdin
            ByteArrayOutputStream buffer = new ByteArrayOutputStream();
            byte[] data = new byte[8192];
            int nRead;
            int totalRead = 0;
            
            while ((nRead = System.in.read(data, 0, Math.min(data.length, MAX_REQUEST_BYTES - totalRead))) != -1) {
                buffer.write(data, 0, nRead);
                totalRead += nRead;
                if (totalRead > MAX_REQUEST_BYTES) {
                    throw new RuntimeException("request exceeds limit");
                }
            }
            
            byte[] raw = buffer.toByteArray();
            if (raw.length > MAX_REQUEST_BYTES) {
                throw new RuntimeException("request exceeds limit");
            }
            
            Map<String, Object> job = objectMapper.readValue(new String(raw, StandardCharsets.UTF_8), Map.class);
            Map<String, Object> response = translate(job, node, apiKey);
            
            String jsonResponse = objectMapper.writeValueAsString(response);
            byte[] encoded = jsonResponse.getBytes(StandardCharsets.UTF_8);
            
            if (encoded.length > MAX_RESPONSE_BYTES) {
                throw new RuntimeException("response exceeds limit");
            }
            
            System.out.write(encoded);
            System.out.write('\n');
            System.out.flush();
            System.exit(0);
        } catch (Exception e) {
            System.err.println("translation worker failed");
            System.exit(1);
        }
    }
}
