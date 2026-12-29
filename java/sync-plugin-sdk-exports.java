// abstraction-provenance: {"artifact_sha256": "41a9afa6175436ec53b05532ddeba8ad8044d489fc423a0e8f451fbc1dcce243", "source_sha256": "44c9196ec2dbaf8ef45323397e44f66d128313ddae44f9dfc8bba7439fe6e844", "target_language": "java"}
// sync-plugin-sdk-exports.mjs — portiert nach java
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/sync-plugin-sdk-exports.mjs
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.HashMap;
import java.util.Map;
import org.json.JSONObject;

public class SyncPluginSdkExports {

    public static void main(String[] args) {
        boolean checkOnly = false;
        for (String arg : args) {
            if ("--check".equals(arg)) {
                checkOnly = true;
                break;
            }
        }

        Path currentWorkingDirectory = Paths.get(".").toAbsolutePath().normalize();
        Path packageJsonPath = currentWorkingDirectory.resolve("package.json");

        JSONObject packageJson;
        try {
            String content = new String(Files.readAllBytes(packageJsonPath));
            packageJson = new JSONObject(content);
        } catch (IOException e) {
            System.err.println("Error reading package.json: " + e.getMessage());
            System.exit(1);
            return;
        }

        JSONObject currentExports = packageJson.optJSONObject("exports");
        if (currentExports == null) {
            currentExports = new JSONObject();
        }

        // Simulating buildPluginSdkPackageExports()
        // In a real Java port, this would involve calling a Java equivalent of the JS function.
        // For this translation, we assume it returns a map of the expected exports.
        Map<String, Object> syncedPluginSdkExports = buildPluginSdkPackageExports();

        Map<String, Object> nextExports = new HashMap<>();
        boolean insertedPluginSdkExports = false;

        for (String key : currentExports.keySet()) {
            String keyStr = key;
            Object value = currentExports.get(key);

            if (keyStr.startsWith("./plugin-sdk")) {
                if (!insertedPluginSdkExports) {
                    nextExports.putAll(syncedPluginSdkExports);
                    insertedPluginSdkExports = true;
                }
                continue;
            }
            nextExports.put(keyStr, value);
            if (".".equals(keyStr) && !insertedPluginSdkExports) {
                nextExports.putAll(syncedPluginSdkExports);
                insertedPluginSdkExports = true;
            }
        }

        if (!insertedPluginSdkExports) {
            nextExports.putAll(syncedPluginSdkExports);
        }

        // Convert nextExports map to a JSONObject for comparison and writing
        JSONObject nextExportsJson = new JSONObject(nextExports);
        JSONObject currentExportsJson = new JSONObject(currentExports);

        if (checkOnly) {
            String currentExportsJsonString = currentExportsJson.toString(2);
            String nextExportsJsonString = nextExportsJson.toString(2);

            if (!currentExportsJsonString.equals(nextExportsJsonString)) {
                System.err.println("plugin-sdk exports out of sync. Run `java SyncPluginSdkExports --check`.");
                System.exit(1);
            }
            System.out.println("plugin-sdk exports synced.");
            System.exit(0);
        }

        // Update package.json
        packageJson.put("exports", nextExportsJson);

        try {
            // Writing with pretty printing (indentation of 2)
            String updatedContent = packageJson.toString(2) + "\n";
            Files.write(packageJsonPath, updatedContent.getBytes());
        } catch (IOException e) {
            System.err.println("Error writing to package.json: " + e.getMessage());
            System.exit(1);
        }
    }

    /**
     * Simulates the functionality of buildPluginSdkPackageExports() from ./lib/plugin-sdk-entries.mjs.
     * In a real scenario, this would contain the actual logic to generate the SDK exports.
     * For this translation, we return a placeholder map.
     * @return A map representing the generated plugin SDK exports.
     */
    private static Map<String, Object> buildPluginSdkPackageExports() {
        Map<String, Object> exports = new HashMap<>();
        // Placeholder implementation: Replace with actual logic
        exports.put("./plugin-sdk/index", "some_sdk_value");
        exports.put("./plugin-sdk/types", "some_types_value");
        return exports;
    }
}
