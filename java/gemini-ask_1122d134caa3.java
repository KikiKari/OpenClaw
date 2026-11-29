// abstraction-provenance: {"artifact_sha256": "45397223769cfcaea72b76cee1fe37e2d96b8ec9d805b39896d7d98ed1ef61b1", "source_sha256": "9411ee01f75190a7b3bf9f276fc6bb624d2c943629885c1ddfc9f71a0039070e", "target_language": "java"}
// gemini-ask.js — portiert nach java
// Quelle: javascript, OpenClaw@gateway1:scripts/gemini-ask.js
// auch in: OpenClaw@gateway2:scripts/gemini-ask.js
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.nio.file.*;
import java.util.*;
import java.net.http.*;
import java.net.URI;
import com.google.gson.*;

public class GeminiAsk {
    
    private static final String DEFAULT_MODEL = System.getenv().getOrDefault("GEMINI_MODEL", "gemini-pro");
    private static final HttpClient client = HttpClient.newHttpClient();
    private static final Gson gson = new Gson();
    
    public static void main(String[] args) {
        try {
            mainImpl(args);
        } catch (Exception e) {
            System.err.println("Error: " + e.getMessage());
            System.exit(1);
        }
    }
    
    private static void mainImpl(String[] args) throws Exception {
        // Check API key
        String apiKey = System.getenv("GEMINI_API_KEY");
        if (apiKey == null || apiKey.isEmpty()) {
            System.err.println("Error: GEMINI_API_KEY environment variable is required");
            System.exit(1);
        }
        
        // Parse arguments
        List<String> argList = new ArrayList<>(Arrays.asList(args));
        String prompt = "";
        String modelName = DEFAULT_MODEL;
        String systemPrompt = "";
        
        // Check for --model flag
        int modelIndex = findFlagIndex(argList, "--model", "-m");
        if (modelIndex != -1 && modelIndex + 1 < argList.size()) {
            modelName = argList.get(modelIndex + 1);
            argList.remove(modelIndex);
            argList.remove(modelIndex);
        }
        
        // Check for --system flag
        int systemIndex = findFlagIndex(argList, "--system", "-s");
        if (systemIndex != -1 && systemIndex + 1 < argList.size()) {
            systemPrompt = argList.get(systemIndex + 1);
            argList.remove(systemIndex);
            argList.remove(systemIndex);
        }
        
        // Check for --file flag
        int fileIndex = findFlagIndex(argList, "--file", "-f");
        if (fileIndex != -1) {
            if (fileIndex + 1 >= argList.size()) {
                System.err.println("Error: No file specified");
                System.exit(1);
            }
            String filePath = argList.get(fileIndex + 1);
            prompt = Files.readString(Paths.get(filePath));
            argList.remove(fileIndex);
            argList.remove(fileIndex);
        } else if (!argList.isEmpty()) {
            prompt = String.join(" ", argList);
        } else {
            // Read from stdin
            if (System.console() == null) {
                StringBuilder sb = new StringBuilder();
                BufferedReader reader = new BufferedReader(new InputStreamReader(System.in));
                String line;
                while ((line = reader.readLine()) != null) {
                    sb.append(line).append("\n");
                }
                prompt = sb.toString();
            }
        }
        
        if (prompt.trim().isEmpty()) {
            System.err.println("Error: No prompt provided");
            System.err.println("Usage: gemini-ask \"your question\"");
            System.err.println("       gemini-ask --model gemini-pro \"your question\"");
            System.err.println("       echo \"your question\" | gemini-ask");
            System.exit(1);
        }
        
        try {
            String response = generateContent(apiKey, modelName, prompt, systemPrompt);
            System.out.println(response);
        } catch (Exception e) {
            System.err.println("Error: " + e.getMessage());
            if (e.getMessage().contains("API key")) {
                System.err.println("Make sure GEMINI_API_KEY is set correctly");
            }
            System.exit(1);
        }
    }
    
    private static int findFlagIndex(List<String> args, String... flags) {
        for (String flag : flags) {
            int index = args.indexOf(flag);
            if (index != -1) {
                return index;
            }
        }
        return -1;
    }
    
    private static String generateContent(String apiKey, String modelName, String prompt, String systemPrompt) throws Exception {
        String url = "https://generativelanguage.googleapis.com/v1beta/models/" + modelName + ":generateContent?key=" + apiKey;
        
        JsonObject requestBody = new JsonObject();
        JsonObject generationConfig = new JsonObject();
        generationConfig.addProperty("maxOutputTokens", 8192);
        generationConfig.addProperty("temperature", 0.7);
        generationConfig.addProperty("topP", 0.95);
        requestBody.add("generationConfig", generationConfig);
        
        JsonArray contents = new JsonArray();
        
        if (!systemPrompt.isEmpty()) {
            JsonObject systemMessage = new JsonObject();
            systemMessage.addProperty("role", "user");
            JsonObject systemPart = new JsonObject();
            systemPart.addProperty("text", systemPrompt);
            systemMessage.add("parts", new JsonArray().append(systemPart));
            contents.add(systemMessage);
            
            JsonObject modelAck = new JsonObject();
            modelAck.addProperty("role", "model");
            JsonObject ackPart = new JsonObject();
            ackPart.addProperty("text", "Understood. I will follow that instruction.");
            modelAck.add("parts", new JsonArray().append(ackPart));
            contents.add(modelAck);
        }
        
        JsonObject userMessage = new JsonObject();
        userMessage.addProperty("role", "user");
        JsonObject userPart = new JsonObject();
        userPart.addProperty("text", prompt);
        userMessage.add("parts", new JsonArray().append(userPart));
        contents.add(userMessage);
        
        requestBody.add("contents", contents);
        
        HttpRequest request = HttpRequest.newBuilder()
                .uri(URI.create(url))
                .header("Content-Type", "application/json")
                .POST(HttpRequest.BodyPublishers.ofString(gson.toJson(requestBody)))
                .build();
                
        HttpResponse<String> response = client.send(request, HttpResponse.BodyHandlers.ofString());
        
        if (response.statusCode() != 200) {
            throw new RuntimeException("HTTP " + response.statusCode() + ": " + response.body());
        }
        
        JsonObject responseObject = gson.fromJson(response.body(), JsonObject.class);
        JsonArray candidates = responseObject.getAsJsonArray("candidates");
        JsonObject content = candidates.get(0).getAsJsonObject().getAsJsonObject("content");
        JsonArray parts = content.getAsJsonArray("parts");
        return parts.get(0).getAsJsonObject().get("text").getAsString();
    }
}
