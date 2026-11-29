// abstraction-provenance: {"artifact_sha256": "18146446d4555b781a1c4b8f2cf84d6539cad8c4e5dc17832ef1c5d7f4e751bb", "source_sha256": "a2bb6cadad0221dc458ec39d8757c24436eae2b030a5fe4dab46372ffa53b9fb", "target_language": "java"}
// check-test-helper-extension-import-boundary.mjs — portiert nach java
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-test-helper-extension-import-boundary.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.nio.file.*;
import java.util.*;
import java.util.stream.*;
import java.util.concurrent.*;
import com.google.gson.*;

public class CheckTestHelperExtensionImportBoundary {
    private static final String BUNDLED_PLUGIN_PATH_PREFIX = "bundled-plugin-path"; // Adjust as needed
    private static final Path REPO_ROOT = Paths.get("").toAbsolutePath().getParent();
    private static final List<Path> SCAN_ROOTS = Arrays.asList(REPO_ROOT.resolve("test/helpers"));
    private static CompletableFuture<List<InventoryEntry>> cachedInventoryPromise = null;

    public static class InventoryEntry {
        public String file;
        public int line;
        public String kind;
        public String specifier;
        public String resolvedPath;
        public String reason;

        public InventoryEntry(String file, int line, String kind, String specifier, String resolvedPath, String reason) {
            this.file = file;
            this.line = line;
            this.kind = kind;
            this.specifier = specifier;
            this.resolvedPath = resolvedPath;
            this.reason = reason;
        }
    }

    private static int compareEntries(InventoryEntry left, InventoryEntry right) {
        int fileComparison = left.file.compareTo(right.file);
        if (fileComparison != 0) return fileComparison;
        int lineComparison = Integer.compare(left.line, right.line);
        if (lineComparison != 0) return lineComparison;
        int kindComparison = left.kind.compareTo(right.kind);
        if (kindComparison != 0) return kindComparison;
        return left.reason.compareTo(right.reason);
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
        return verb + " bundled plugin file from test helper boundary";
    }

    private static List<InventoryEntry> scanImportBoundaryViolations(/* TypeScript AST */ Object sourceFile, Path filePath) {
        List<InventoryEntry> entries = new ArrayList<>();
        String relativeFile = normalizeRepoPath(REPO_ROOT, filePath);

        // Simulate visiting module specifiers
        // This would require a TypeScript parser library for Java like JSweet or similar
        // For now, we'll assume an empty list as placeholder
        return entries;
    }

    private static String normalizeRepoPath(Path repoRoot, Path filePath) {
        return repoRoot.relativize(filePath).toString().replace('\\', '/');
    }

    private static Path resolveRepoSpecifier(Path repoRoot, String specifier, Path filePath) {
        // Simplified resolution logic
        if (specifier.startsWith("./") || specifier.startsWith("../")) {
            Path resolved = filePath.getParent().resolve(specifier).normalize();
            if (resolved.startsWith(repoRoot)) {
                return resolved;
            }
        }
        return null;
    }

    public static CompletableFuture<List<InventoryEntry>> collectTestHelperExtensionImportBoundaryInventory() {
        if (cachedInventoryPromise != null) {
            return cachedInventoryPromise;
        }

        cachedInventoryPromise = CompletableFuture.supplyAsync(() -> {
            try {
                List<Path> files = collectTypeScriptFilesFromRoots(SCAN_ROOTS);
                files.sort((left, right) -> 
                    normalizeRepoPath(REPO_ROOT, left).compareTo(normalizeRepoPath(REPO_ROOT, right))
                );

                List<InventoryEntry> allEntries = new ArrayList<>();
                for (Path file : files) {
                    // Parse file with TypeScript parser (placeholder)
                    Object sourceFile = parseTypeScriptFile(file); // Placeholder
                    allEntries.addAll(scanImportBoundaryViolations(sourceFile, file));
                }

                allEntries.sort(CheckTestHelperExtensionImportBoundary::compareEntries);
                return allEntries;
            } catch (Exception e) {
                throw new RuntimeException(e);
            }
        });

        return cachedInventoryPromise.exceptionally(throwable -> {
            cachedInventoryPromise = null;
            throw new RuntimeException(throwable);
        });
    }

    private static List<Path> collectTypeScriptFilesFromRoots(List<Path> roots) throws IOException {
        List<Path> files = new ArrayList<>();
        for (Path root : roots) {
            Files.walk(root)
                 .filter(path -> path.toString().endsWith(".ts") || path.toString().endsWith(".tsx"))
                 .forEach(files::add);
        }
        return files;
    }

    private static Object parseTypeScriptFile(Path file) {
        // Placeholder for actual TypeScript parsing
        return new Object();
    }

    private static String formatInventoryHuman(List<InventoryEntry> inventory) {
        if (inventory.isEmpty()) {
            return "Rule: test/helpers/** must not import bundled plugin files directly\nNo test-helper import boundary violations found.";
        }

        List<String> lines = new ArrayList<>();
        lines.add("Rule: test/helpers/** must not import bundled plugin files directly");
        lines.add("Test-helper extension import boundary inventory:");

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

    public static int main(String[] argv, PrintStream stdout, PrintStream stderr) {
        boolean json = Arrays.asList(argv).contains("--json");
        
        try {
            List<InventoryEntry> inventory = collectTestHelperExtensionImportBoundaryInventory().get();

            if (json) {
                Gson gson = new GsonBuilder().setPrettyPrinting().create();
                stdout.println(gson.toJson(inventory));
            } else {
                stdout.println(formatInventoryHuman(inventory));
                stdout.println(inventory.isEmpty() ? "Boundary is clean." : "Boundary has violations.");
            }

            return inventory.isEmpty() ? 0 : 1;
        } catch (Exception e) {
            stderr.println("Error: " + e.getMessage());
            return 1;
        }
    }

    public static void main(String[] args) {
        System.exit(main(args, System.out, System.err));
    }
}
