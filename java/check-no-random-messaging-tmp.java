// abstraction-provenance: {"artifact_sha256": "b72f5cd869cd9ec3bc34926ddb7dd01ee1e8f793f2eecfa92683a9435dd88572", "source_sha256": "290dec5062f0c8675bc7304f9c93475a3e9667ed53e93894c5bc66f40e5ae5df", "target_language": "java"}
// check-no-random-messaging-tmp.mjs — portiert nach java
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-no-random-messaging-tmp.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.net.URI;
import java.nio.file.*;
import java.util.*;
import java.util.stream.Collectors;
import java.util.stream.Stream;

public class CheckNoRandomMessagingTmp {
    private static final Set<String> MESSAGING_TMPDIR_GUARD_SOURCE_ROOTS = new LinkedHashSet<>(Arrays.asList(
        "src/channels",
        "src/infra/outbound",
        "src/line",
        "src/media",
        "src/media-understanding",
        "extensions"
    ));

    private static final Set<String> ALLOWED_RELATIVE_PATHS = new HashSet<>(Collections.singletonList(
        bundledPluginFile("feishu", "src/dedup.ts")
    ));

    public static void main(String[] args) {
        try {
            runCallsiteGuard();
        } catch (Exception e) {
            System.err.println("Error running callsite guard: " + e.getMessage());
            e.printStackTrace();
        }
    }

    private static String bundledPluginFile(String plugin, String path) {
        // Placeholder implementation - adjust according to actual logic
        return "plugins/" + plugin + "/" + path;
    }

    private static void runCallsiteGuard() throws Exception {
        String currentFilePath = getCurrentFilePath();
        
        Map<String, List<Integer>> violations = new HashMap<>();
        
        for (String sourceRoot : MESSAGING_TMPDIR_GUARD_SOURCE_ROOTS) {
            Path rootPath = Paths.get(sourceRoot);
            if (Files.exists(rootPath)) {
                try (Stream<Path> paths = Files.walk(rootPath)) {
                    paths.filter(Files::isRegularFile)
                         .filter(path -> path.toString().endsWith(".ts"))
                         .forEach(path -> {
                             try {
                                 List<Integer> lines = findMessagingTmpdirCallLines(path);
                                 if (!lines.isEmpty()) {
                                     violations.put(rootPath.relativize(path).toString(), lines);
                                 }
                             } catch (Exception e) {
                                 System.err.println("Error processing file " + path + ": " + e.getMessage());
                             }
                         });
                }
            }
        }
        
        if (!violations.isEmpty()) {
            System.out.println("Found os.tmpdir()/tmpdir() usage in messaging/channel runtime sources:");
            violations.entrySet().stream()
                      .sorted(Map.Entry.comparingByKey())
                      .forEach(entry -> {
                          System.out.println("  " + entry.getKey() + ":" + 
                                           entry.getValue().stream()
                                                .map(Object::toString)
                                                .collect(Collectors.joining(",")));
                      });
            System.out.println("Use resolvePreferredOpenClawTmpDir() or plugin-sdk temp helpers instead of host tmp defaults.");
            System.exit(1);
        }
    }

    private static String getCurrentFilePath() {
        try {
            return Paths.get(CheckNoRandomMessagingTmp.class.getProtectionDomain()
                              .getCodeSource()
                              .getLocation()
                              .toURI())
                        .resolve(CheckNoRandomMessagingTmp.class.getSimpleName() + ".java")
                        .toString();
        } catch (Exception e) {
            return "unknown";
        }
    }

    private static List<Integer> findMessagingTmpdirCallLines(Path filePath) throws IOException {
        List<Integer> result = new ArrayList<>();
        List<String> lines = Files.readAllLines(filePath);
        
        for (int i = 0; i < lines.size(); i++) {
            String line = lines.get(i);
            // Simple pattern matching for tmpdir calls
            if (line.contains("tmpdir()") || 
                line.contains("os.tmpdir()") || 
                line.contains("node:os")) {
                result.add(i + 1); // Line numbers are 1-based
            }
        }
        
        return result;
    }
}
