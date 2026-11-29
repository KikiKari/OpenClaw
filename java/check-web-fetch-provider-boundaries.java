// abstraction-provenance: {"artifact_sha256": "f32a418c024bc79b76e56ce9f1189b975f1a275f8c1ef44f70909285e25e0a43", "source_sha256": "985a6e74b1c93d7da6785e84948f538b4b674666c43573cc204c1a016a1871ba", "target_language": "java"}
// check-web-fetch-provider-boundaries.mjs — portiert nach java
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-web-fetch-provider-boundaries.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.nio.file.*;
import java.util.*;
import java.util.regex.Pattern;
import java.util.stream.Collectors;

public class CheckWebFetchProviderBoundaries {

    private static final Set<String> SCAN_EXTENSIONS = Set.of(".ts", ".js", ".mjs", ".cjs");
    private static final Set<String> IGNORED_DIR_NAMES = Set.of(
        ".artifacts", ".git", ".turbo", "build", "coverage", "dist", "extensions", "node_modules"
    );
    private static final Set<String> ALLOWED_FILES = Set.of(
        "src/agents/tools/web-fetch.test-harness.ts",
        "src/config/legacy-web-fetch.ts",
        "src/config/zod-schema.agent-runtime.ts",
        "src/secrets/target-registry-data.ts"
    );
    private static final List<Pattern> SUSPICIOUS_PATTERNS = List.of(
        Pattern.compile("fetchFirecrawlContent"),
        Pattern.compile("firecrawl-fetch-provider\\.js"),
        Pattern.compile("createFirecrawlWebFetchProvider"),
        Pattern.compile("providerId:\\s*\"firecrawl\""),
        Pattern.compile("provider:\\s*\"firecrawl\""),
        Pattern.compile("id:\\s*\"firecrawl\"")
    );

    private final String repoRoot;

    public CheckWebFetchProviderBoundaries(String repoRoot) {
        this.repoRoot = repoRoot;
    }

    public static class Violation {
        public final String file;
        public final int line;
        public final String reason;

        public Violation(String file, int line, String reason) {
            this.file = file;
            this.line = line;
            this.reason = reason;
        }
    }

    public List<Violation> collectWebFetchProviderBoundaryViolations() throws IOException {
        List<Violation> violations = new ArrayList<>();
        List<SourceFile> files = collectSourceFileContents(repoRoot, List.of("src"), SCAN_EXTENSIONS, IGNORED_DIR_NAMES);

        for (SourceFile sourceFile : files) {
            String relativeFile = sourceFile.relativeFile;
            String content = sourceFile.content;

            if (ALLOWED_FILES.contains(relativeFile) || relativeFile.contains(".test.")) {
                continue;
            }

            String[] lines = content.split("\\r?\\n");
            for (int i = 0; i < lines.length; i++) {
                String line = lines[i];
                if (!line.contains("firecrawl") && !line.contains("Firecrawl")) {
                    continue;
                }
                if (!SUSPICIOUS_PATTERNS.stream().anyMatch(pattern -> pattern.matcher(line).find())) {
                    continue;
                }
                violations.add(new Violation(relativeFile, i + 1, "core web-fetch runtime/tooling contains Firecrawl-specific fetch logic"));
            }
        }

        violations.sort((left, right) -> {
            int fileComparison = left.file.compareTo(right.file);
            return fileComparison != 0 ? fileComparison : Integer.compare(left.line, right.line);
        });

        return violations;
    }

    private static class SourceFile {
        final String relativeFile;
        final String content;

        SourceFile(String relativeFile, String content) {
            this.relativeFile = relativeFile;
            this.content = content;
        }
    }

    private List<SourceFile> collectSourceFileContents(String repoRoot, List<String> scanRoots, Set<String> scanExtensions, Set<String> ignoredDirNames) throws IOException {
        List<SourceFile> result = new ArrayList<>();
        for (String scanRoot : scanRoots) {
            Path rootPath = Paths.get(repoRoot, scanRoot);
            Files.walk(rootPath)
                .filter(Files::isRegularFile)
                .filter(path -> scanExtensions.contains(getFileExtension(path)))
                .filter(path -> !isInIgnoredDirectory(path, ignoredDirNames))
                .forEach(path -> {
                    try {
                        String content = Files.readString(path);
                        String relativeFile = rootPath.relativize(path).toString().replace('\\', '/');
                        result.add(new SourceFile(relativeFile, content));
                    } catch (IOException e) {
                        System.err.println("Error reading file: " + path + " - " + e.getMessage());
                    }
                });
        }
        return result;
    }

    private boolean isInIgnoredDirectory(Path path, Set<String> ignoredDirNames) {
        Path current = path.getParent();
        while (current != null) {
            if (ignoredDirNames.contains(current.getFileName().toString())) {
                return true;
            }
            current = current.getParent();
        }
        return false;
    }

    private String getFileExtension(Path path) {
        String fileName = path.toString();
        int dotIndex = fileName.lastIndexOf('.');
        return dotIndex >= 0 ? fileName.substring(dotIndex) : "";
    }

    public int main(String[] argv, PrintWriter stdout, PrintWriter stderr) throws IOException {
        boolean json = Arrays.asList(argv).contains("--json");
        List<Violation> violations = collectWebFetchProviderBoundaryViolations();

        if (json) {
            stdout.println(toJson(violations));
        } else if (!violations.isEmpty()) {
            for (Violation violation : violations) {
                stderr.println(violation.file + ":" + violation.line + " " + violation.reason);
            }
        }
        return violations.isEmpty() ? 0 : 1;
    }

    private String toJson(List<Violation> violations) {
        StringBuilder sb = new StringBuilder();
        sb.append("[\n");
        for (int i = 0; i < violations.size(); i++) {
            Violation v = violations.get(i);
            sb.append("  {\n");
            sb.append("    \"file\": \"").append(v.file).append("\",\n");
            sb.append("    \"line\": ").append(v.line).append(",\n");
            sb.append("    \"reason\": \"").append(v.reason).append("\"\n");
            sb.append("  }");
            if (i < violations.size() - 1) {
                sb.append(",");
            }
            sb.append("\n");
        }
        sb.append("]");
        return sb.toString();
    }

    public static void main(String[] args) throws IOException {
        String repoRoot = Paths.get("").toAbsolutePath().toString();
        CheckWebFetchProviderBoundaries checker = new CheckWebFetchProviderBoundaries(repoRoot);
        
        PrintWriter stdout = new PrintWriter(System.out, true);
        PrintWriter stderr = new PrintWriter(System.err, true);
        
        int exitCode = checker.main(args, stdout, stderr);
        stdout.close();
        stderr.close();
        
        if (exitCode != 0) {
            System.exit(exitCode);
        }
    }
}
