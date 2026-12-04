// abstraction-provenance: {"artifact_sha256": "5e3e64ae1674db3c1253e99eab74bbd51b4139630f56053489616c0e1ddbde21", "source_sha256": "699e55f009a641b1e2d4731339209c67edf668d4eb64fbac2f747528954b8ca9", "target_language": "java"}
// plugin-sdk-entries.mjs — portiert nach java
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/lib/plugin-sdk-entries.mjs
// Erzeugt: 2026-12-04 durch ABSTRACTIONS_MANAGER.py

import com.fasterxml.jackson.databind.ObjectMapper;
import java.io.File;
import java.io.IOException;
import java.util.*;
import java.util.stream.Collectors;

public class PluginSdkEntries {
    private static final List<String> pluginSdkEntrypoints;
    private static final List<String> pluginSdkSubpaths;

    static {
        ObjectMapper mapper = new ObjectMapper();
        try {
            List<String> entryList = Arrays.asList(mapper.readValue(
                new File("plugin-sdk-entrypoints.json"), String[].class));
            pluginSdkEntrypoints = new ArrayList<>(entryList);
            pluginSdkSubpaths = entryList.stream()
                .filter(entry -> !"index".equals(entry))
                .collect(Collectors.toList());
        } catch (IOException e) {
            throw new RuntimeException("Failed to load plugin-sdk-entrypoints.json", e);
        }
    }

    public static Map<String, String> buildPluginSdkEntrySources() {
        return pluginSdkEntrypoints.stream()
            .collect(Collectors.toMap(
                entry -> entry,
                entry -> "src/plugin-sdk/" + entry + ".ts"
            ));
    }

    public static List<String> buildPluginSdkSpecifiers() {
        return pluginSdkEntrypoints.stream()
            .map(entry -> "index".equals(entry) ? "openclaw/plugin-sdk" : "openclaw/plugin-sdk/" + entry)
            .collect(Collectors.toList());
    }

    public static Map<String, Map<String, String>> buildPluginSdkPackageExports() {
        return pluginSdkEntrypoints.stream()
            .collect(Collectors.toMap(
                entry -> "index".equals(entry) ? "./plugin-sdk" : "./plugin-sdk/" + entry,
                entry -> {
                    Map<String, String> exports = new HashMap<>();
                    exports.put("types", "./dist/plugin-sdk/" + entry + ".d.ts");
                    exports.put("default", "./dist/plugin-sdk/" + entry + ".js");
                    return exports;
                }
            ));
    }

    public static List<String> listPluginSdkDistArtifacts() {
        return pluginSdkEntrypoints.stream()
            .flatMap(entry -> Stream.of(
                "dist/plugin-sdk/" + entry + ".js",
                "dist/plugin-sdk/" + entry + ".d.ts"
            ))
            .collect(Collectors.toList());
    }
}
