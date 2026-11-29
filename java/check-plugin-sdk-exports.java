// abstraction-provenance: {"artifact_sha256": "e599d7d5a9e5157672e8d424bcc2dcadb9c1600b355945b1d53f6068faa346cb", "source_sha256": "0c549653d85cf2b19a726227a8686244710c20aeda9967f5647915667bbe0712", "target_language": "java"}
// check-plugin-sdk-exports.mjs — portiert nach java
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-plugin-sdk-exports.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

import java.io.BufferedReader;
import java.io.File;
import java.io.FileReader;
import java.io.IOException;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Set;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * Verifies that the root plugin-sdk runtime surface is present in the compiled
 * dist output.
 *
 * Run after `pnpm build` to catch missing root exports or leaked repo-only type
 * aliases before release.
 */
public class CheckPluginSdkExports {

    public static void main(String[] args) {
        try {
            new CheckPluginSdkExports().run();
        } catch (Exception e) {
            System.err.println("ERROR: " + e.getMessage());
            System.exit(1);
        }
    }

    private void run() throws IOException {
        String projectRoot = Paths.get("").toAbsolutePath().toString();
        File distFile = Paths.get(projectRoot, "dist", "plugin-sdk", "index.js").toFile();

        if (!distFile.exists()) {
            throw new RuntimeException("dist/plugin-sdk/index.js not found. Run `pnpm build` first.");
        }

        String content = readFile(distFile);

        // Extract the final export statement from the compiled output.
        // tsdown/rolldown emits a single `export { ... }` at the end of the file.
        Pattern exportPattern = Pattern.compile("export\\s*\\{([^}]+)\\}\\s*;?\\s*$");
        Matcher matcher = exportPattern.matcher(content);
        
        if (!matcher.find()) {
            throw new RuntimeException("Could not find export statement in dist/plugin-sdk/index.js");
        }

        String[] exportedNamesArray = matcher.group(1).split(",");
        Set<String> exportSet = new HashSet<>();
        
        for (String s : exportedNamesArray) {
            // Handle `foo as bar` aliases — the exported name is the `bar` part
            String[] parts = s.trim().split("\\s+as\\s+");
            String name = parts[parts.length - 1].trim();
            if (!name.isEmpty()) {
                exportSet.add(name);
            }
        }

        List<String> requiredRuntimeShimEntries = new ArrayList<>();
        requiredRuntimeShimEntries.add("compat.js");
        requiredRuntimeShimEntries.add("root-alias.cjs");

        // The root plugin-sdk entry intentionally stays tiny. Keep this list aligned
        // with src/plugin-sdk/index.ts runtime exports.
        List<String> requiredExports = new ArrayList<>();
        requiredExports.add("emptyPluginConfigSchema");
        requiredExports.add("onDiagnosticEvent");
        requiredExports.add("registerContextEngine");
        requiredExports.add("delegateCompactionToRuntime");

        int missing = 0;
        
        for (String name : requiredExports) {
            if (!exportSet.contains(name)) {
                System.err.println("MISSING EXPORT: " + name);
                missing += 1;
            }
        }

        for (String entry : getPluginSdkSubpaths()) {
            File jsPath = Paths.get(projectRoot, "dist", "plugin-sdk", entry + ".js").toFile();
            File dtsPath = Paths.get(projectRoot, "dist", "plugin-sdk", entry + ".d.ts").toFile();
            
            if (!jsPath.exists()) {
                System.err.println("MISSING SUBPATH JS: dist/plugin-sdk/" + entry + ".js");
                missing += 1;
            }
            
            if (!dtsPath.exists()) {
                System.err.println("MISSING SUBPATH DTS: dist/plugin-sdk/" + entry + ".d.ts");
                missing += 1;
            }
        }

        for (String entry : requiredRuntimeShimEntries) {
            File shimPath = Paths.get(projectRoot, "dist", "plugin-sdk", entry).toFile();
            if (!shimPath.exists()) {
                System.err.println("MISSING RUNTIME SHIM: dist/plugin-sdk/" + entry);
                missing += 1;
            }
        }

        if (missing > 0) {
            System.err.println("\nERROR: " + missing + " required plugin-sdk artifact(s) missing (named exports or subpath files).");
            System.err.println("This will break published plugin-sdk artifacts.");
            System.err.println("Check src/plugin-sdk/index.ts, generated d.ts rewrites, subpath entries, and rebuild.");
            System.exit(1);
        }

        System.out.println("OK: All " + requiredExports.size() + " required plugin-sdk exports verified.");
    }

    private String readFile(File file) throws IOException {
        StringBuilder content = new StringBuilder();
        try (BufferedReader reader = new BufferedReader(new FileReader(file))) {
            String line;
            while ((line = reader.readLine()) != null) {
                content.append(line).append("\n");
            }
        }
        return content.toString();
    }

    // This should match the pluginSdkSubpaths from lib/plugin-sdk-entries.mjs
    private List<String> getPluginSdkSubpaths() {
        List<String> subpaths = new ArrayList<>();
        subpaths.add("context-engine");
        subpaths.add("diagnostic");
        subpaths.add("lifecycle");
        subpaths.add("manifest");
        subpaths.add("module");
        subpaths.add("runtime");
        subpaths.add("types");
        subpaths.add("util");
        return subpaths;
    }
}
