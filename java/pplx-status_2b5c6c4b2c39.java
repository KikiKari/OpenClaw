// abstraction-provenance: {"artifact_sha256": "3319db59f18faec4d91a6273ede730ee9b5950ccdf6a35e4a2110e03754b507a", "source_sha256": "0d861748edb257fc44db6425a576fa977cd0d18c0ffb8eefa390f0b87a3116c8", "target_language": "java"}
// pplx-status.sh — portiert nach java
// Quelle: shell, OpenClaw@main:scripts/pplx-tools/pplx-status.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

import java.io.BufferedReader;
import java.io.FileReader;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.ArrayList;
import java.util.List;

public class PplxStatus {
    // Quick status of the codespace Perplexity daemon session.
    
    public static void main(String[] args) {
        String cfg = System.getenv("PERPLEXITY_CONFIG_DIR");
        if (cfg == null) {
            cfg = System.getProperty("user.home") + "/.perplexity-mcp";
        }
        
        String profile = System.getenv("PERPLEXITY_PROFILE");
        if (profile == null) {
            profile = "codespace";
        }
        
        String stat = cfg + "/profiles/" + profile + "/daemon-status.json";
        
        try {
            if (Files.exists(Paths.get(stat))) {
                prettyPrintJson(stat);
            } else {
                System.out.println("no daemon-status.json at " + stat);
            }
        } catch (Exception e) {
            System.err.println("Error reading status file: " + e.getMessage());
        }
        
        System.out.println("--- recent auth lines ---");
        
        try {
            List<String> authLines = getRecentAuthLines(cfg + "/daemon.log");
            for (String line : authLines) {
                System.out.println(line);
            }
        } catch (IOException e) {
            // Ignore errors when reading log file
        }
    }
    
    private static void prettyPrintJson(String filePath) throws IOException {
        StringBuilder content = new StringBuilder();
        try (BufferedReader reader = new BufferedReader(new FileReader(filePath))) {
            String line;
            while ((line = reader.readLine()) != null) {
                content.append(line).append("\n");
            }
        }
        // Simple JSON formatting - in practice you might want to use a proper JSON library
        System.out.println(formatJson(content.toString()));
    }
    
    private static String formatJson(String json) {
        // Very basic JSON formatting - just adds some indentation for common structures
        return json.replace("{", "{\n  ")
                   .replace("}", "\n}")
                   .replace("[", "[\n  ")
                   .replace("]", "\n]")
                   .replace(",", ",\n  ");
    }
    
    private static List<String> getRecentAuthLines(String logFile) throws IOException {
        List<String> result = new ArrayList<>();
        if (!Files.exists(Paths.get(logFile))) {
            return result;
        }
        
        List<String> allLines = new ArrayList<>();
        try (BufferedReader reader = Files.newBufferedReader(Paths.get(logFile))) {
            String line;
            while ((line = reader.readLine()) != null) {
                if (line.toLowerCase().contains("authenticated as user") ||
                    line.toLowerCase().contains("account tier") ||
                    line.toLowerCase().contains("injected") && line.toLowerCase().contains("cookies") ||
                    line.toLowerCase().contains("reinit requested") ||
                    line.toLowerCase().contains("not-logged-in")) {
                    allLines.add(line);
                }
            }
        }
        
        // Get last 6 lines
        int start = Math.max(0, allLines.size() - 6);
        for (int i = start; i < allLines.size(); i++) {
            result.add(allLines.get(i));
        }
        
        return result;
    }
}
