// abstraction-provenance: {"artifact_sha256": "266635f0c2f2ffd03f02f50bab8a39de8c6b756e289a5dd1d79be52c370f8941", "source_sha256": "b77d7ac77e305afea60b0aa9579426471649732bc9d7cb3bce3f14575d0d0bb6", "target_language": "java"}
// check-no-raw-window-open.mjs — portiert nach java
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-no-raw-window-open.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

import java.io.BufferedReader;
import java.io.IOException;
import java.nio.file.*;
import java.util.*;
import java.util.stream.Collectors;
import java.util.stream.Stream;

public class CheckNoRawWindowOpen {

    private static final String REPO_ROOT = resolveRepoRoot();
    private static final String UI_SOURCE_DIR = Paths.get(REPO_ROOT, "ui", "src", "ui").toString();
    private static final Set<String> ALLOWED_CALLSITES = new HashSet<>(
        Arrays.asList(Paths.get(UI_SOURCE_DIR, "open-external-url.ts").toString())
    );

    public static void main(String[] args) {
        try {
            runCheck();
        } catch (Exception e) {
            System.err.println("Error running check: " + e.getMessage());
            System.exit(1);
        }
    }

    private static void runCheck() throws IOException {
        List<Path> files = collectTypeScriptFiles(UI_SOURCE_DIR);
        List<String> violations = new ArrayList<>();

        for (Path filePath : files) {
            if (ALLOWED_CALLSITES.contains(filePath.toString())) {
                continue;
            }

            String content = Files.readString(filePath);
            List<Integer> lines = findRawWindowOpenLines(content);
            
            for (Integer line : lines) {
                String relPath = relativizePath(REPO_ROOT, filePath.toString());
                violations.add(relPath + ":" + line);
            }
        }

        if (violations.isEmpty()) {
            return;
        }

        System.err.println("Found raw window.open usage outside safe helper:");
        for (String violation : violations) {
            System.err.println("- " + violation);
        }
        System.err.println("Use openExternalUrlSafe(...) from ui/src/ui/open-external-url.ts instead.");
        System.exit(1);
    }

    private static List<Path> collectTypeScriptFiles(String directory) throws IOException {
        List<Path> result = new ArrayList<>();
        try (Stream<Path> walk = Files.walk(Paths.get(directory))) {
            result = walk
                .filter(Files::isRegularFile)
                .filter(path -> path.toString().endsWith(".ts"))
                .filter(path -> !path.toString().endsWith(".d.ts"))
                .collect(Collectors.toList());
        }
        return result;
    }

    private static List<Integer> findRawWindowOpenLines(String content) {
        List<Integer> lines = new ArrayList<>();
        String[] linesArray = content.split("\n");
        
        for (int i = 0; i < linesArray.length; i++) {
            String line = linesArray[i];
            // Simple pattern matching for window.open or globalThis.open calls
            if ((line.contains("window.open(") || line.contains("globalThis.open(")) 
                && !line.contains("openExternalUrlSafe")) {
                lines.add(i + 1); // Line numbers are 1-based
            }
        }
        
        return lines;
    }

    private static String resolveRepoRoot() {
        // This would typically be determined by walking up the directory tree
        // For now we'll assume it's two levels up from the class location
        try {
            Path currentPath = Paths.get(".").toAbsolutePath().normalize();
            return currentPath.toString();
        } catch (Exception e) {
            return System.getProperty("user.dir");
        }
    }

    private static String relativizePath(String base, String target) {
        try {
            Path basePath = Paths.get(base).toAbsolutePath().normalize();
            Path targetPath = Paths.get(target).toAbsolutePath().normalize();
            return basePath.relativize(targetPath).toString().replace("\\", "/");
        } catch (Exception e) {
            return target;
        }
    }
}
