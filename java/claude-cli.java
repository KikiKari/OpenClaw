// abstraction-provenance: {"artifact_sha256": "0cafd7b21a5bf8c0a176a660658f3f18a1221e4e2ed53e2a27235a17b775b555", "source_sha256": "a14498ce13cd2173723c59f53c62b8fee2daa9a666a53d60c43897e117dd9cf8", "target_language": "java"}
// claude-cli.js — portiert nach java
// Quelle: javascript, OpenClaw@gateway1:network/claude-cli.js
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

import java.io.BufferedReader;
import java.io.FileReader;
import java.io.IOException;
import java.io.InputStreamReader;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.List;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.apache.http.HttpEntity;
import org.apache.http.HttpResponse;
import org.apache.http.client.methods.HttpPost;
import org.apache.http.entity.StringEntity;
import org.apache.http.impl.client.CloseableHttpClient;
import org.apache.http.impl.client.HttpClients;
import org.apache.http.util.EntityUtils;

/**
 * claude-cli.java - Command-line interface for Claude AI agent
 * 
 * Usage:
 *   java claude-cli "Your question here"
 *   echo "Your question" | java claude-cli
 *   java claude-cli --file prompt.txt
 * 
 * Environment:
 *   ANTHROPIC_API_KEY - Required API key
 *   CLAUDE_MODEL      - Optional model (default: claude-fable-5)
 */
public class claudecli {
    private static final String MODEL = System.getenv("CLAUDE_MODEL") != null ? 
        System.getenv("CLAUDE_MODEL") : "claude-fable-5";
    
    public static void main(String[] args) {
        // Check API key
        String apiKey = System.getenv("ANTHROPIC_API_KEY");
        if (apiKey == null || apiKey.isEmpty()) {
            System.err.println("Error: ANTHROPIC_API_KEY environment variable is required");
            System.exit(1);
        }
        
        String prompt = "";
        
        // Parse arguments
        List<String> argsList = new ArrayList<>();
        for (String arg : args) {
            argsList.add(arg);
        }
        
        if (argsList.contains("--file") || argsList.contains("-f")) {
            int fileIndex = argsList.indexOf("--file") != -1 ? argsList.indexOf("--file") : 
                           argsList.indexOf("-f");
            if (fileIndex + 1 >= argsList.size()) {
                System.err.println("Error: No file specified");
                System.exit(1);
            }
            String filePath = argsList.get(fileIndex + 1);
            try {
                prompt = readFile(filePath);
            } catch (IOException e) {
                System.err.println("Error reading file: " + e.getMessage());
                System.exit(1);
            }
        } else if (args.length > 0) {
            StringBuilder sb = new StringBuilder();
            for (String arg : args) {
                if (sb.length() > 0) sb.append(" ");
                sb.append(arg);
            }
            prompt = sb.toString();
        } else {
            // Check if running with input piped
            if (System.console() == null) {
                try {
                    prompt = readFromStdin();
                } catch (IOException e) {
                    System.err.println("Error reading from stdin: " + e.getMessage());
                    System.exit(1);
                }
            }
        }
        
        if (prompt.trim().isEmpty()) {
            System.err.println("Error: No prompt provided");
            System.err.println("Usage: claude-cli \"your question\"");
            System.exit(1);
        }
        
        try {
            String response = callClaudeAPI(apiKey, prompt);
            System.out.println(response);
        } catch (Exception e) {
            System.err.println("Error: " + e.getMessage());
            System.exit(1);
        }
    }
    
    private static String readFile(String filePath) throws IOException {
        StringBuilder content = new StringBuilder();
        try (BufferedReader reader = new BufferedReader(new FileReader(filePath, StandardCharsets.UTF_8))) {
            String line;
            while ((line = reader.readLine()) != null) {
                content.append(line).append("\n");
            }
        }
        return content.toString();
    }
    
    private static String readFromStdin() throws IOException {
        StringBuilder content = new StringBuilder();
        BufferedReader reader = new BufferedReader(new InputStreamReader(System.in));
        String line;
        while ((line = reader.readLine()) != null) {
            content.append(line).append("\n");
        }
        return content.toString();
    }
    
    private static String callClaudeAPI(String apiKey, String prompt) throws IOException {
        CloseableHttpClient httpClient = HttpClients.createDefault();
        try {
            HttpPost request = new HttpPost("https://api.anthropic.com/v1/messages");
            request.setHeader("x-api-key", apiKey);
            request.setHeader("Content-Type", "application/json");
            request.setHeader("anthropic-version", "2023-06-01");
            
            String jsonPayload = String.format(
                "{\"model\":\"%s\",\"max_tokens\":4096,\"messages\":[{\"role\":\"user\",\"content\":\"%s\"}]}",
                MODEL,
                prompt.replace("\"", "\\\"").replace("\n", "\\n")
            );
            
            request.setEntity(new StringEntity(jsonPayload, StandardCharsets.UTF_8));
            
            HttpResponse response = httpClient.execute(request);
            HttpEntity entity = response.getEntity();
            
            if (entity != null) {
                String responseString = EntityUtils.toString(entity, StandardCharsets.UTF_8);
                
                // Parse JSON response to extract text content
                ObjectMapper mapper = new ObjectMapper();
                JsonNode rootNode = mapper.readTree(responseString);
                
                if (rootNode.has("content")) {
                    JsonNode contentArray = rootNode.get("content");
                    StringBuilder result = new StringBuilder();
                    
                    for (JsonNode contentItem : contentArray) {
                        if (contentItem.has("type") && "text".equals(contentItem.get("type").asText())) {
                            if (result.length() > 0) {
                                result.append("\n");
                            }
                            result.append(contentItem.get("text").asText());
                        }
                    }
                    
                    return result.toString();
                } else {
                    throw new IOException("Unexpected API response format");
                }
            } else {
                throw new IOException("Empty response from API");
            }
        } finally {
            httpClient.close();
        }
    }
}
