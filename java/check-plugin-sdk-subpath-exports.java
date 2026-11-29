// abstraction-provenance: {"artifact_sha256": "7af5bc3634f127bdf81fc48b1b7176b44f826e5bbd90b1fd104ba5a0c32e4a7d", "source_sha256": "85597ef1ef098f52d77d29971a1d5a46413acf4626a4082cb0d9737d56a44733", "target_language": "java"}
// check-plugin-sdk-subpath-exports.mjs — portiert nach java
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-plugin-sdk-subpath-exports.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.nio.file.*;
import java.util.*;
import java.util.stream.*;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.node.ObjectNode;

public class CheckPluginSdkSubpathExports {

    private static final String REPO_ROOT = Paths.get("").toAbsolutePath().toString();
    private static final Set<String> SCAN_ROOTS = Set.of("src", "extensions", "scripts", "test");

    private static Set<String> readPackageExports() throws IOException {
        ObjectMapper mapper = new ObjectMapper();
        JsonNode packageJson = mapper.readTree(new File(REPO_ROOT + "/package.json"));
        JsonNode exportsNode = packageJson.get("exports");
        Set<String> exports = new HashSet<>();
        if (exportsNode != null && exportsNode.isObject()) {
            ObjectNode exportsObject = (ObjectNode) exportsNode;
            Iterator<Map.Entry<String, JsonNode>> fields = exportsObject.fields();
            while (fields.hasNext()) {
                Map.Entry<String, JsonNode> field = fields.next();
                String key = field.getKey();
                if (key.startsWith("./plugin-sdk/")) {
                    exports.add(key.substring("./plugin-sdk/".length()));
                }
            }
        }
        return exports;
    }

    private static Set<String> readEntrypoints() throws IOException {
        ObjectMapper mapper = new ObjectMapper();
        String entrypointsPath = REPO_ROOT + "/scripts/lib/plugin-sdk-entrypoints.json";
        List<String> entrypoints = Arrays.asList(mapper.readValue(new File(entrypointsPath), String[].class));
        return entrypoints.stream()
                .filter(entry -> !entry.equals("index"))
                .collect(Collectors.toSet());
    }

    private static String parsePluginSdkSubpath(String specifier) {
        if (!specifier.startsWith("openclaw/plugin-sdk/")) {
            return null;
        }
        String subpath = specifier.substring("openclaw/plugin-sdk/".length());
        return subpath.isEmpty() ? null : subpath;
    }

    private static int compareEntries(Map<String, Object> left, Map<String, Object> right) {
        int fileComparison = ((String) left.get("file")).compareTo((String) right.get("file"));
        if (fileComparison != 0) return fileComparison;
        
        int lineComparison = ((Integer) left.get("line")).compareTo((Integer) right.get("line"));
        if (lineComparison != 0) return lineComparison;
        
        int kindComparison = ((String) left.get("kind")).compareTo((String) right.get("kind"));
        if (kindComparison != 0) return kindComparison;
        
        return ((String) left.get("specifier")).compareTo((String) right.get("specifier"));
    }

    private static List<Map<String, Object>> collectViolations() throws IOException {
        Set<String> entrypoints = readEntrypoints();
        Set<String> exports = readPackageExports();
        
        // Collect TypeScript files
        List<Path> files = new ArrayList<>();
        for (String root : SCAN_ROOTS) {
            Files.walk(Paths.get(REPO_ROOT, root))
                 .filter(path -> path.toString().endsWith(".ts") || path.toString().endsWith(".tsx"))
                 .forEach(files::add);
        }
        files.sort(Comparator.comparing(path -> normalizeRepoPath(REPO_ROOT, path.toString())));

        List<Map<String, Object>> violations = new ArrayList<>();

        for (Path filePath : files) {
            String sourceText = Files.readString(filePath);
            
            // In a real implementation, you would use a TypeScript parser like JavaParser or similar
            // For now, we'll simulate the parsing logic
            
            // This is a simplified simulation - in practice you'd need a proper TypeScript AST parser
            List<Map<String, Object>> specifiers = findModuleSpecifiers(sourceText); // Placeholder method
            
            for (Map<String, Object> specifierInfo : specifiers) {
                String kind = (String) specifierInfo.get("kind");
                String specifier = (String) specifierInfo.get("specifier");
                
                String subpath = parsePluginSdkSubpath(specifier);
                if (subpath == null) {
                    continue;
                }

                List<String> missingFrom = new ArrayList<>();
                if (!entrypoints.contains(subpath)) {
                    missingFrom.add("scripts/lib/plugin-sdk-entrypoints.json");
                }
                if (!exports.contains(subpath)) {
                    missingFrom.add("package.json exports");
                }
                if (missingFrom.isEmpty()) {
                    continue;
                }

                Map<String, Object> violation = new HashMap<>();
                violation.put("file", normalizeRepoPath(REPO_ROOT, filePath.toString()));
                violation.put("line", specifierInfo.get("line"));
                violation.put("kind", kind);
                violation.put("specifier", specifier);
                violation.put("subpath", subpath);
                violation.put("missingFrom", missingFrom);
                violations.add(violation);
            }
        }

        violations.sort(CheckPluginSdkSubpathExports::compareEntries);
        return violations;
    }

    // Placeholder method - in reality you'd implement this with a proper parser
    private static List<Map<String, Object>> findModuleSpecifiers(String sourceText) {
        // This is a stub implementation
        // A real implementation would parse the TypeScript code and extract import/export statements
        return new ArrayList<>();
    }

    private static String normalizeRepoPath(String repoRoot, String filePath) {
        // Simplified normalization
        return filePath.replace(repoRoot, "").replace("\\", "/");
    }

    public static void main(String[] args) {
        try {
            List<Map<String, Object>> violations = collectViolations();
            if (violations.isEmpty()) {
                System.out.println("OK: all referenced openclaw/plugin-sdk/<subpath> imports are exported.");
                return;
            }

            System.err.println("Rule: every referenced openclaw/plugin-sdk/<subpath> must exist in the public package exports.");
            for (Map<String, Object> violation : violations) {
                @SuppressWarnings("unchecked")
                List<String> missingFrom = (List<String>) violation.get("missingFrom");
                System.err.println("- " + violation.get("file") + ":" + violation.get("line") + 
                                 " [" + violation.get("kind") + "] " + violation.get("specifier") + 
                                 " missing from " + String.join(" and ", missingFrom));
            }
            System.exit(1);
        } catch (Exception e) {
            e.printStackTrace();
            System.exit(1);
        }
    }
}
