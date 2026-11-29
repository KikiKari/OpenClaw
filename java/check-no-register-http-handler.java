// abstraction-provenance: {"artifact_sha256": "84dda50ecdefaabe85a955bb10cf8396155bcba3ea375e0136ba0e75ff82174a", "source_sha256": "a01dcf18c06d5aeb081cedf0088a13b316c08622615e4de86febe2deaee2596d", "target_language": "java"}
// check-no-register-http-handler.mjs — portiert nach java
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-no-register-http-handler.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.nio.file.*;
import java.util.*;
import java.util.concurrent.*;
import java.net.URI;
import java.net.URISyntaxException;

public class CheckNoRegisterHttpHandler {

    private static final List<String> SOURCE_ROOTS = Arrays.asList("src", "extensions");

    public static void main(String[] args) {
        try {
            new CheckNoRegisterHttpHandler().run();
        } catch (Exception e) {
            System.err.println("Error: " + e.getMessage());
            System.exit(1);
        }
    }

    private void run() throws Exception {
        // Simulating the callsite guard functionality
        CallsiteGuard.guard(
            CheckNoRegisterHttpHandler.class,
            SOURCE_ROOTS,
            this::findDeprecatedRegisterHttpHandlerLines,
            "Found deprecated plugin API call registerHttpHandler(...):",
            "Use registerHttpRoute({ path, auth, match, handler }) and registerPluginHttpRoute for dynamic webhook paths."
        );
    }

    public List<Integer> findDeprecatedRegisterHttpHandlerLines(String content, String fileName) {
        List<Integer> lines = new ArrayList<>();
        
        // Simple parsing to find registerHttpHandler calls
        String[] linesContent = content.split("\n");
        for (int i = 0; i < linesContent.length; i++) {
            String line = linesContent[i];
            // Looking for pattern: .registerHttpHandler(
            if (line.contains(".registerHttpHandler(") && 
                line.trim().startsWith(".") || 
                line.matches(".*\\.registerHttpHandler\\s*\\(.*")) {
                lines.add(i + 1); // Line numbers are 1-based
            }
        }
        
        return lines;
    }

    // Helper class to simulate callsite guard functionality
    static class CallsiteGuard {
        static void guard(
                Class<?> clazz,
                List<String> sourceRoots,
                LineFinder lineFinder,
                String header,
                String footer) throws Exception {
            
            System.out.println(header);
            boolean foundIssues = false;
            
            for (String root : sourceRoots) {
                File rootDir = new File(root);
                if (rootDir.exists() && rootDir.isDirectory()) {
                    List<File> files = findFiles(rootDir, ".js");
                    for (File file : files) {
                        List<Integer> lines = lineFinder.findLines(file);
                        if (!lines.isEmpty()) {
                            foundIssues = true;
                            System.out.println(file.getPath() + ":");
                            for (Integer line : lines) {
                                System.out.println("  line " + line);
                            }
                        }
                    }
                }
            }
            
            if (foundIssues) {
                System.out.println();
                System.out.println(footer);
                System.exit(1);
            }
        }
        
        private static List<File> findFiles(File dir, String extension) {
            List<File> files = new ArrayList<>();
            File[] entries = dir.listFiles();
            if (entries != null) {
                for (File entry : entries) {
                    if (entry.isDirectory()) {
                        files.addAll(findFiles(entry, extension));
                    } else if (entry.getName().endsWith(extension)) {
                        files.add(entry);
                    }
                }
            }
            return files;
        }
    }
    
    @FunctionalInterface
    interface LineFinder {
        List<Integer> findLines(File file) throws Exception;
    }
}
