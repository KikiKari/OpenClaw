// abstraction-provenance: {"artifact_sha256": "45a8afbedc4687a49c0a9726b8c85aaa1f02172b1ef99952a0823e265c1938f2", "source_sha256": "36769f4d9068a7dcc3e9eadc13797e636b9ff8e95177f59ed474f4c15952f4db", "target_language": "java"}
// check-sdk-package-extension-import-boundary.mjs — portiert nach java
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-sdk-package-extension-import-boundary.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.nio.file.*;
import java.util.*;
import java.util.stream.*;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.ConcurrentHashMap;
import java.net.URI;
import java.net.URISyntaxException;

public class CheckSdkPackageExtensionImportBoundary {

    private static final String BUNDLED_PLUGIN_PATH_PREFIX = "bundled-plugin-path-prefix"; // Replace with actual value
    private static final Path REPO_ROOT;
    private static final List<Path> SCAN_ROOTS;
    private static CompletableFuture<List<InventoryEntry>> cachedInventoryPromise = null;
    private static final Map<String, Object> ts = new HashMap<>(); // Placeholder for TypeScript AST utilities

    static {
        try {
            REPO_ROOT = Paths.get(CheckSdkPackageExtensionImportBoundary.class.getProtectionDomain()
                    .getCodeSource().getLocation().toURI()).getParent().getParent();
            SCAN_ROOTS = Arrays.asList(
                REPO_ROOT.resolve("src/plugin-sdk"),
                REPO_ROOT.resolve("packages")
            );
        } catch (URISyntaxException e) {
            throw new RuntimeException(e);
        }
    }

    public static class InventoryEntry implements Comparable<InventoryEntry> {
        public final String file;
        public final int line;
        public final String kind;
        public final String specifier;
        public final String resolvedPath;
        public final String reason;

        public InventoryEntry(String file, int line, String kind, String specifier, String resolvedPath, String reason) {
            this.file = file;
            this.line = line;
            this.kind = kind;
            this.specifier = specifier;
            this.resolvedPath = resolvedPath;
            this.reason = reason;
        }

        @Override
        public int compareTo(InventoryEntry other) {
            int cmp = this.file.compareTo(other.file);
            if (cmp != 0) return cmp;
            cmp = Integer.compare(this.line, other.line);
            if (cmp != 0) return cmp;
            cmp = this.kind.compareTo(other.kind);
            if (cmp != 0) return cmp;
            cmp = this.specifier.compareTo(other.specifier);
            if (cmp != 0) return cmp;
            return this.reason.compareTo(other.reason);
        }

        @Override
        public boolean equals(Object o) {
            if (this == o) return true;
            if (!(o instanceof InventoryEntry)) return false;
            InventoryEntry that = (InventoryEntry) o;
            return line == that.line &&
                   Objects.equals(file, that.file) &&
                   Objects.equals(kind, that.kind) &&
                   Objects.equals(specifier, that.specifier) &&
                   Objects.equals(resolvedPath, that.resolvedPath) &&
                   Objects.equals(reason, that.reason);
        }

        @Override
        public int hashCode() {
            return Objects.hash(file, line, kind, specifier, resolvedPath, reason);
        }
    }

    private static String classifyResolvedExtensionReason(String kind) {
        String verb;
        switch (kind) {
            case "export":
                verb = "re-exports";
                break;
            case "dynamic-import":
                verb = "dynamically imports";
                break;
            default:
                verb = "imports";
                break;
        }
        return verb + " bundled plugin file from sdk/package boundary";
    }

    private static boolean shouldSkipFile(String filePath) {
        String relativeFile = normalizeRepoPath(REPO_ROOT.toString(), filePath);
        return relativeFile.startsWith("packages/plugin-sdk/dist/");
    }

    private static boolean shouldParseSource(String source) {
        return source.contains(BUNDLED_PLUGIN_PATH_PREFIX);
    }

    private static List<InventoryEntry> scanImportBoundaryViolations(Object sourceFile, String filePath) {
        List<InventoryEntry> entries = new ArrayList<>();
        String relativeFile = normalizeRepoPath(REPO_ROOT.toString(), filePath);

        // This would require a proper TypeScript parser implementation in Java
        // For now, we'll simulate the behavior
        List<Map<String, Object>> specifiers = visitModuleSpecifiers(sourceFile); // Placeholder method
        
        for (Map<String, Object> specifierInfo : specifiers) {
            String kind = (String) specifierInfo.get("kind");
            String specifier = (String) specifierInfo.get("specifier");
            Object specifierNode = specifierInfo.get("specifierNode");

            String resolvedPath = resolveRepoSpecifier(REPO_ROOT.toString(), specifier, filePath);
            if (resolvedPath == null || !resolvedPath.startsWith(BUNDLED_PLUGIN_PATH_PREFIX)) {
                continue;
            }
            
            int line = toLine(sourceFile, specifierNode); // Placeholder method
            
            entries.add(new InventoryEntry(
                relativeFile,
                line,
                kind,
                specifier,
                resolvedPath,
                classifyResolvedExtensionReason(kind)
            ));
        }

        return entries;
    }

    public static CompletableFuture<List<InventoryEntry>> collectSdkPackageExtensionImportBoundaryInventory() {
        if (cachedInventoryPromise != null) {
            return cachedInventoryPromise;
        }

        cachedInventoryPromise = CompletableFuture.supplyAsync(() -> {
            try {
                List<String> files = collectTypeScriptFilesFromRoots(SCAN_ROOTS)
                    .stream()
                    .filter(filePath -> !shouldSkipFile(filePath))
                    .sorted(Comparator.comparing(filePath -> normalizeRepoPath(REPO_ROOT.toString(), filePath)))
                    .collect(Collectors.toList());

                return collectTypeScriptInventory(files, CheckSdkPackageExtensionImportBoundary::scanImportBoundaryViolations, CheckSdkPackageExtensionImportBoundary::shouldParseSource);
            } catch (Exception e) {
                throw new RuntimeException(e);
            }
        });

        return cachedInventoryPromise.handle((result, throwable) -> {
            if (throwable != null) {
                cachedInventoryPromise = null;
                throw new RuntimeException(throwable);
            }
            return result;
        });
    }

    private static String formatInventoryHuman(List<InventoryEntry> inventory) {
        if (inventory.isEmpty()) {
            return "Rule: src/plugin-sdk/** and packages/** must not import bundled plugin files\nNo sdk/package import boundary violations found.";
        }

        List<String> lines = new ArrayList<>();
        lines.add("Rule: src/plugin-sdk/** and packages/** must not import bundled plugin files");
        lines.add("SDK/package extension import boundary inventory:");

        String activeFile = "";
        for (InventoryEntry entry : inventory) {
            if (!entry.file.equals(activeFile)) {
                activeFile = entry.file;
                lines.add(activeFile);
            }
            lines.add("  - line " + entry.line + " [" + entry.kind + "] " + entry.reason);
            lines.add("    specifier: " + entry.specifier);
            lines.add("    resolved: " + entry.resolvedPath);
        }
        return String.join("\n", lines);
    }

    public static int main(String[] argv, PrintStream stdout, PrintStream stderr) throws Exception {
        boolean json = Arrays.asList(argv).contains("--json");
        List<InventoryEntry> inventory = collectSdkPackageExtensionImportBoundaryInventory().get();

        if (json) {
            stdout.println(objectMapper.writeValueAsString(inventory));
        } else {
            stdout.println(formatInventoryHuman(inventory));
            stdout.println(inventory.isEmpty() ? "Boundary is clean." : "Boundary has violations.");
        }

        return inventory.isEmpty() ? 0 : 1;
    }

    public static void main(String[] args) throws Exception {
        System.exit(main(args, System.out, System.err));
    }

    // Helper methods that need to be implemented based on actual requirements
    
    private static String normalizeRepoPath(String repoRoot, String filePath) {
        // Implementation needed
        return filePath.replace(repoRoot, "").replace("\\", "/");
    }

    private static String resolveRepoSpecifier(String repoRoot, String specifier, String filePath) {
        // Implementation needed
        if (specifier.startsWith("./") || specifier.startsWith("../")) {
            try {
                Path basePath = Paths.get(filePath).getParent();
                Path resolved = basePath.resolve(specifier).normalize();
                return resolved.toString();
            } catch (Exception e) {
                return null;
            }
        }
        return specifier;
    }

    private static List<String> collectTypeScriptFilesFromRoots(List<Path> roots) {
        List<String> result = new ArrayList<>();
        for (Path root : roots) {
            try {
                Files.walk(root)
                    .filter(Files::isRegularFile)
                    .filter(path -> path.toString().endsWith(".ts") || path.toString().endsWith(".tsx"))
                    .forEach(path -> result.add(path.toString()));
            } catch (IOException e) {
                // Log error or handle appropriately
            }
        }
        return result;
    }

    private static List<InventoryEntry> collectTypeScriptInventory(List<String> files, 
            java.util.function.BiFunction<Object, String, List<InventoryEntry>> collectEntries,
            java.util.function.Predicate<String> shouldParseSource) throws IOException {
        
        List<InventoryEntry> allEntries = new ArrayList<>();
        
        for (String filePath : files) {
            String source = new String(Files.readAllBytes(Paths.get(filePath)));
            if (shouldParseSource.test(source)) {
                // Parse source file to get AST (requires external library like Rhino or custom parser)
                Object sourceFile = parseSourceFile(source); // Placeholder
                List<InventoryEntry> entries = collectEntries.apply(sourceFile, filePath);
                allEntries.addAll(entries);
            }
        }
        
        Collections.sort(allEntries);
        return allEntries;
    }

    // Placeholder methods - these would need real implementations
    private static Object parseSourceFile(String source) {
        // Return parsed AST object
        return new Object();
    }

    private static List<Map<String, Object>> visitModuleSpecifiers(Object sourceFile) {
        // Return list of specifier information
        return new ArrayList<>();
    }

    private static int toLine(Object sourceFile, Object specifierNode) {
        // Return line number of specifier
        return 0;
    }
}
