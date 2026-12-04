// abstraction-provenance: {"artifact_sha256": "a77b5abea2207ecb46efa23dd2a8317c20476273154af3991366c33ce76cacf4", "source_sha256": "cfda9f84a045ac058a2da970596e7427b3aff440e7c1d0ea709e021ef15ed725", "target_language": "java"}
// relocalize.go — portiert nach java
// Quelle: go, workspace@local:skills/github-clones/openclaw/scripts/docs-i18n/relocalize.go
// Erzeugt: 2026-12-04 durch ABSTRACTIONS_MANAGER.py

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;

public final class Relocalize {

    private Relocalize() {
    }

    static void postprocessLocalizedDocs(String docsRoot, String targetLang, List<String> localizedFiles) throws IOException {
        if (targetLang.isEmpty() || targetLang.equals("en") || localizedFiles.isEmpty()) {
            return;
        }

        RouteIndex routes = loadRouteIndex(docsRoot, targetLang);

        for (String path : localizedFiles) {
            String content = new String(Files.readAllBytes(Path.of(path)), StandardCharsets.UTF_8);

            String[] parts = splitFrontMatter(content);
            String frontMatter = parts[0];
            String body = parts[1];

            String rewrittenBody = routes.localizeBodyLinks(body);
            if (rewrittenBody.equals(body)) {
                continue;
            }

            String output = rewrittenBody;
            if (!frontMatter.isEmpty()) {
                output = "---\n" + frontMatter + "\n---\n\n" + rewrittenBody;
            }

            byte[] outputBytes = output.getBytes(StandardCharsets.UTF_8);
            Path target = Path.of(path);
            if (Files.exists(target)) {
                Files.write(target, outputBytes);
                Files.setPosixFilePermissions(target, PosixFilePermissions.fromString("rw-r--r--"));
            } else {
                Files.createFile(target, PosixFilePermissions.asFileAttribute(PosixFilePermissions.fromString("rw-r--r--")));
                Files.write(target, outputBytes);
            }
        }
    }

    private static RouteIndex loadRouteIndex(String docsRoot, String targetLang) throws IOException {
        return RouteIndex.load(docsRoot, targetLang);
    }

    private static String[] splitFrontMatter(String content) {
        String[] result = new String[2];
        result[0] = "";
        result[1] = content;

        String normalizedNewlineContent = content.replace("\r\n", "\n");
        if (!normalizedNewlineContent.startsWith("---\n")) {
            return result;
        }

        int currentIndex = "---\n".length();
        while (true) {
            int delimiterIndex = normalizedNewlineContent.indexOf("\n---", currentIndex);
            if (delimiterIndex < 0) {
                return result;
            }
            int afterDelimiter = delimiterIndex + "\n---".length();
            if (afterDelimiter < normalizedNewlineContent.length()
                    && normalizedNewlineContent.charAt(afterDelimiter) != '\n') {
                currentIndex = delimiterIndex + 1;
                continue;
            }
            int frontMatterStart = "---\n".length();
            int frontMatterEnd = delimiterIndex + 1;
            result[0] = normalizedNewlineContent.substring(frontMatterStart, frontMatterEnd);

            int bodyStart;
            if (afterDelimiter < normalizedNewlineContent.length()) {
                bodyStart = afterDelimiter + 1;
                while (bodyStart < normalizedNewlineContent.length()
                        && normalizedNewlineContent.charAt(bodyStart) == '\n') {
                    bodyStart++;
                }
                result[1] = normalizedNewlineContent.substring(bodyStart);
            } else {
                result[1] = "";
            }
            return result;
        }
    }
}
