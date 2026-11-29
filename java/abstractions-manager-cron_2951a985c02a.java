// abstraction-provenance: {"artifact_sha256": "162d68628f49b9f3cef43348a37a7fd92d2bc48634e88afe77417fcb9ce756c9", "source_sha256": "1b01ca0f5943b16d3905faf557953600ee54f15ecf1dc18c1461585eba94d376", "target_language": "java"}
// abstractions-manager-cron.sh — portiert nach java
// Quelle: shell, OpenClaw@gateway1:scripts/abstractions-manager-cron.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

import java.io.BufferedReader;
import java.io.File;
import java.io.IOException;
import java.io.InputStreamReader;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.Arrays;
import java.util.Map;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.locks.ReentrantLock;

public class AbstractionsManagerCron {
    
    private static final ReentrantLock fileLock = new ReentrantLock();
    
    public static void main(String[] args) {
        try {
            // Set PATH environment variable
            Map<String, String> env = System.getenv();
            String newPath = "/home/openclaw/.local/bin:/usr/local/bin:/usr/bin:/bin";
            if (env.containsKey("PATH")) {
                newPath = newPath + ":" + env.get("PATH");
            }
            // Note: In Java, we cannot directly modify System.getenv(), 
            // but we can pass it to ProcessBuilder
            
            // Load environment variables from .env file
            loadEnvFile("/home/openclaw/.openclaw/.env");
            
            // Check required OPENROUTER_API_KEY
            String openRouterApiKey = System.getenv("OPENROUTER_API_KEY");
            if (openRouterApiKey == null || openRouterApiKey.isEmpty()) {
                System.err.println("OPENROUTER_API_KEY fehlt");
                System.exit(1);
            }
            
            // Set GITHUB_TOKEN with fallback chain
            String githubToken = System.getenv("GITHUB_TOKEN");
            if (githubToken == null || githubToken.isEmpty()) {
                githubToken = System.getenv("GH_TOKEN");
                if (githubToken == null || githubToken.isEmpty()) {
                    githubToken = System.getenv("GH_ACCESS_TOKEN");
                }
            }
            
            // Try to acquire lock
            if (!fileLock.tryLock()) {
                System.err.println("Could not acquire lock");
                System.exit(1);
            }
            
            try {
                // Execute python script
                executePythonScript(args);
            } finally {
                fileLock.unlock();
            }
            
        } catch (Exception e) {
            System.err.println("Error: " + e.getMessage());
            System.exit(1);
        }
    }
    
    private static void loadEnvFile(String envFilePath) throws IOException {
        Path path = Paths.get(envFilePath);
        if (Files.exists(path)) {
            Files.lines(path).forEach(line -> {
                if (!line.trim().isEmpty() && !line.startsWith("#")) {
                    String[] parts = line.split("=", 2);
                    if (parts.length == 2) {
                        System.setProperty(parts[0].trim(), parts[1].trim());
                        // Also set in environment for ProcessBuilder
                    }
                }
            });
        }
    }
    
    private static void executePythonScript(String[] args) throws IOException, InterruptedException {
        // Build command
        String[] command = new String[3 + args.length];
        command[0] = "/usr/bin/python3";
        command[1] = "/home/openclaw/.openclaw/workspace/skills/script-abstractions-manager/scripts/ABSTRACTIONS_MANAGER.py";
        System.arraycopy(args, 0, command, 2, args.length);
        
        // Create process builder
        ProcessBuilder pb = new ProcessBuilder(command);
        
        // Set environment variables
        Map<String, String> env = pb.environment();
        env.put("PATH", "/home/openclaw/.local/bin:/usr/local/bin:/usr/bin:/bin");
        
        String githubToken = System.getenv("GITHUB_TOKEN");
        if (githubToken != null && !githubToken.isEmpty()) {
            env.put("GITHUB_TOKEN", githubToken);
        }
        
        // Redirect IO
        pb.inheritIO();
        
        // Start process
        Process process = pb.start();
        
        // Wait for completion
        int exitCode = process.waitFor();
        if (exitCode != 0) {
            System.exit(exitCode);
        }
    }
}
