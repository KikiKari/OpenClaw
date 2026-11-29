// abstraction-provenance: {"artifact_sha256": "55a5f664e7f9527737fe88d227ca35d0da48548b2f39706f7fef6d44ac05d08f", "source_sha256": "d9b4e806d025bc9d96c1d35eaaa712797b2788ab6927208d35b4aae6eb4ee453", "target_language": "java"}
// check-plugin-extension-import-boundary.mjs — portiert nach java
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-plugin-extension-import-boundary.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.nio.file.*;
import java.util.*;
import java.util.concurrent.*;
import java.util.function.*;
import java.util.regex.*;
import java.util.stream.*;

public class CheckPluginExtensionImportBoundary {
    private static final String REPO_ROOT = Paths.get("").toAbsolutePath().toString();
    private static final List<String> SCAN_ROOTS = Arrays.asList("src/plugins");
    private static final String BASELINE_PATH = Paths.get("test", "fixtures", "plugin-extension-import-boundary-inventory.json").toString();
    
    private static CompletableFuture<List<Map<String, Object>>> cachedInventoryPromise = null;
    private static CompletableFuture<List<Map<String, Object>>> cachedExpectedInventoryPromise = null;
    
    private static final Set<String> BUNDLED_WEB_SEARCH_PROVIDERS = new HashSet<>(Arrays.asList(
        "brave", "firecrawl", "gemini", "grok", "kimi", "perplexity"
    ));
    
    private static final Set<String> BUNDLED_WEB_SEARCH_PLUGIN_IDS = new HashSet<>(Arrays.asList(
        "brave", "firecrawl", "google", "moonshot", "perplexity", "xai"
    ));
    
    public static int compareEntries(Map<String, Object> left, Map<String, Object> right) {
        int fileComparison = ((String) left.get("file")).compareTo((String) right.get("file"));
        if (fileComparison != 0) return fileComparison;
        
        int lineComparison = ((Integer) left.get("line")).compareTo((Integer) right.get("line"));
        if (lineComparison != 0) return lineComparison;
        
        int kindComparison = ((String) left.get("kind")).compareTo((String) right.get("kind"));
        if (kindComparison != 0) return kindComparison;
        
        return ((String) left.get("specifier")).compareTo((String) right.get("specifier"));
    }
    
    public static String classifyResolvedExtensionReason(String kind, String resolvedPath) {
        String verb = "import";
        if ("export".equals(kind)) {
            verb = "re-exports";
        } else if ("dynamic-import".equals(kind)) {
            verb = "dynamically imports";
        } else {
            verb = "imports";
        }
        
        if (Pattern.matches("^extensions/[^/]+/src/", resolvedPath)) {
            return verb + " extension implementation from src/plugins";
        }
        if (Pattern.matches("^extensions/[^/]+/index\\.[^/]+$", resolvedPath)) {
            return verb + " extension entrypoint from src/plugins";
        }
        return verb + " extension-owned file from src/plugins";
    }
    
    public static void pushEntry(List<Map<String, Object>> entries, Map<String, Object> entry) {
        entries.add(entry);
    }
    
    public static List<Map<String, Object>> scanImportBoundaryViolations(Object sourceFile, String filePath) {
        List<Map<String, Object>> entries = new ArrayList<>();
        String relativeFile = normalizeRepoPath(REPO_ROOT, filePath);
        
        // This would require a TypeScript parser library for Java
        // For now, we'll return an empty list as placeholder
        return entries;
    }
    
    public static List<Map<String, Object>> scanWebSearchRegistrySmells(Object sourceFile, String filePath) {
        String relativeFile = normalizeRepoPath(REPO_ROOT, filePath);
        if (!"src/plugins/web-search-providers.ts".equals(relativeFile)) {
            return new ArrayList<>();
        }
        
        List<Map<String, Object>> entries = new ArrayList<>();
        // This would require reading the actual file content
        // Placeholder implementation
        return entries;
    }
    
    public static boolean shouldSkipFile(String filePath) {
        String relativeFile = normalizeRepoPath(REPO_ROOT, filePath);
        return "src/plugins/bundled-web-search-registry.ts".equals(relativeFile) ||
               relativeFile.startsWith("src/plugins/contracts/") ||
               Pattern.matches("^src/plugins/runtime/runtime-[^/]+-contract\\.[cm]?[jt]s$", relativeFile);
    }
    
    public static CompletableFuture<List<Map<String, Object>>> collectPluginExtensionImportBoundaryInventory() {
        if (cachedInventoryPromise != null) {
            return cachedInventoryPromise;
        }
        
        cachedInventoryPromise = CompletableFuture.supplyAsync(() -> {
            try {
                List<String> files = collectTypeScriptFilesFromRoots(SCAN_ROOTS)
                    .stream()
                    .filter(filePath -> !shouldSkipFile(filePath))
                    .sorted((left, right) -> normalizeRepoPath(REPO_ROOT, left).compareTo(normalizeRepoPath(REPO_ROOT, right)))
                    .collect(Collectors.toList());
                
                return collectTypeScriptInventory(files);
            } catch (Exception e) {
                throw new RuntimeException(e);
            }
        });
        
        cachedInventoryPromise.exceptionally(throwable -> {
            cachedInventoryPromise = null;
            return null;
        });
        
        return cachedInventoryPromise;
    }
    
    public static CompletableFuture<List<Map<String, Object>>> readExpectedInventory() {
        if (cachedExpectedInventoryPromise != null) {
            return cachedExpectedInventoryPromise;
        }
        
        cachedExpectedInventoryPromise = CompletableFuture.supplyAsync(() -> {
            try {
                String contents = new String(Files.readAllBytes(Paths.get(BASELINE_PATH)));
                // Would need JSON parsing library like Jackson or Gson
                return parseJson(contents);
            } catch (IOException e) {
                throw new RuntimeException(e);
            }
        });
        
        cachedExpectedInventoryPromise.exceptionally(throwable -> {
            cachedExpectedInventoryPromise = null;
            return null;
        });
        
        return cachedExpectedInventoryPromise;
    }
    
    public static Map<String, List<Map<String, Object>>> diffInventory(List<Map<String, Object>> expected, List<Map<String, Object>> actual) {
        // Implementation would mirror the JavaScript version
        return new HashMap<>();
    }
    
    public static String formatInventoryHuman(List<Map<String, Object>> inventory) {
        if (inventory.isEmpty()) {
            return "Rule: src/plugins/** must not import bundled plugin files\nNo plugin import boundary violations found.";
        }
        
        List<String> lines = new ArrayList<>();
        lines.add("Rule: src/plugins/** must not import bundled plugin files");
        lines.add("Plugin extension import boundary inventory:");
        
        String activeFile = "";
        for (Map<String, Object> entry : inventory) {
            if (!entry.get("file").equals(activeFile)) {
                activeFile = (String) entry.get("file");
                lines.add(activeFile);
            }
            lines.add("  - line " + entry.get("line") + " [" + entry.get("kind") + "] " + entry.get("reason"));
            lines.add("    specifier: " + entry.get("specifier"));
            lines.add("    resolved: " + entry.get("resolvedPath"));
        }
        return String.join("\n", lines);
    }
    
    public static String formatEntry(Map<String, Object> entry) {
        return entry.get("file") + ":" + entry.get("line") + " [" + entry.get("kind") + "] " + 
               entry.get("reason") + " (" + entry.get("specifier") + " -> " + entry.get("resolvedPath") + ")";
    }
    
    public static CompletableFuture<Integer> runPluginExtensionImportBoundaryCheck(String[] argv, Object io) {
        return CompletableFuture.supplyAsync(() -> {
            try {
                return runBaselineInventoryCheck(
                    collectPluginExtensionImportBoundaryInventory(),
                    readExpectedInventory(),
                    CheckPluginExtensionImportBoundary::diffInventory,
                    CheckPluginExtensionImportBoundary::formatInventoryHuman,
                    CheckPluginExtensionImportBoundary::formatEntry
                );
            } catch (Exception e) {
                throw new RuntimeException(e);
            }
        });
    }
    
    // Helper methods that would need proper implementations
    private static String normalizeRepoPath(String repoRoot, String filePath) {
        // Implementation needed
        return filePath.replace(repoRoot, "").replace("\\", "/").replaceAll("^/+", "");
    }
    
    private static List<String> collectTypeScriptFilesFromRoots(List<String> roots) {
        // Implementation needed
        return new ArrayList<>();
    }
    
    private static List<Map<String, Object>> collectTypeScriptInventory(List<String> files) {
        // Implementation needed
        return new ArrayList<>();
    }
    
    private static List<Map<String, Object>> parseJson(String contents) {
        // Would need JSON parsing library
        return new ArrayList<>();
    }
    
    private static int runBaselineInventoryCheck(
            CompletableFuture<List<Map<String, Object>>> actualFuture,
            CompletableFuture<List<Map<String, Object>>> expectedFuture,
            Function<List<Map<String, Object>>, Map<String, List<Map<String, Object>>>> diffFunction,
            Function<List<Map<String, Object>>, String> formatHumanFunction,
            Function<Map<String, Object>, String> formatEntryFunction) {
        // Implementation needed
        return 0;
    }
    
    public static void main(String[] args) {
        try {
            int exitCode = runPluginExtensionImportBoundaryCheck(args, null).get();
            if (exitCode != 0) {
                System.exit(exitCode);
            }
        } catch (Exception e) {
            e.printStackTrace();
            System.exit(1);
        }
    }
}
