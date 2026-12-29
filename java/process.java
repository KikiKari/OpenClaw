// abstraction-provenance: {"artifact_sha256": "9a62a7a84bbc9a536260fc18bdc3f09428ec95aad1ece94b2fe5a11213fb52b9", "source_sha256": "d00d873eeab51d166892e3bc7f2dd08b6f535b2c11988d1bb7bc0c123b76e82d", "target_language": "java"}
// process.go — portiert nach java
// Quelle: go, workspace@local:skills/github-clones/openclaw/scripts/docs-i18n/process.go
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.nio.file.*;
import java.time.Instant;
import java.time.ZoneOffset;
import java.time.format.DateTimeFormatter;
import java.util.*;
import java.util.stream.Collectors;

public class Process {

    // Helper class for YAML-like frontmatter handling (simplified)
    static class YamlHelper {
        public static String marshal(Map<String, Object> data) throws IOException {
            StringBuilder sb = new StringBuilder();
            marshalMap(data, sb, 0);
            return sb.toString();
        }

        private static void marshalMap(Map<String, Object> data, StringBuilder sb, int indent) {
            for (Map.Entry<String, Object> entry : data.entrySet()) {
                String key = entry.getKey();
                Object value = entry.getValue();
                if (value instanceof Map) {
                    sb.append(indentStr(indent)).append(key).append(":\n");
                    marshalMap((Map<String, Object>) value, sb, indent + 2);
                } else if (value instanceof List) {
                    sb.append(indentStr(indent)).append(key).append(":\n");
                    for (Object item : (List<?>) value) {
                        if (item instanceof String) {
                            sb.append(indentStr(indent + 2)).append("- ").append(escapeYamlString((String) item)).append("\n");
                        } else {
                            sb.append(indentStr(indent + 2)).append("- ").append(item).append("\n");
                        }
                    }
                } else if (value instanceof String) {
                    sb.append(indentStr(indent)).append(key).append(": ").append(escapeYamlString((String) value)).append("\n");
                } else {
                    sb.append(indentStr(indent)).append(key).append(": ").append(value).append("\n");
                }
            }
        }

        private static String indentStr(int indent) {
            return " ".repeat(indent);
        }

        private static String escapeYamlString(String s) {
            if (s == null) return "";
            if (s.isEmpty()) return "\"\"";
            if (s.contains("\n") || s.contains(":") || s.contains("#") || s.startsWith("- ") || s.startsWith(" ")) {
                return "\"" + s.replace("\"", "\"\"") + "\"";
            }
            return s;
        }
    }

    // Interfaces and types
    interface DocsTranslator {
        String translate(Context ctx, String text, String srcLang, String tgtLang) throws Exception;
    }

    static class Context {
        private final Map<String, Object> attributes = new HashMap<>();
        public void put(String key, Object value) { attributes.put(key, value); }
        public Object get(String key) { return attributes.get(key); }
    }

    static class TranslationMemory {
        private final Map<String, TMEntry> cache = new HashMap<>();

        public boolean get(String cacheKey, TMEntry[] result) {
            TMEntry entry = cache.get(cacheKey);
            if (entry != null) {
                result[0] = entry;
                return true;
            }
            return false;
        }

        public void put(TMEntry entry) {
            cache.put(entry.cacheKey, entry);
        }
    }

    static class TMEntry {
        String cacheKey;
        String segmentID;
        String sourcePath;
        String textHash;
        String text;
        String translated;
        String provider;
        String model;
        String srcLang;
        String tgtLang;
        String updatedAt;

        public TMEntry() {}
    }

    // Helper functions
    private static String[] resolveDocsPath(String docsRoot, String filePath) throws IOException {
        Path absPath = Paths.get(docsRoot, filePath).toAbsolutePath().normalize();
        String relPath = docsRoot + File.separator + filePath;
        // Normalize relative path
        relPath = relPath.replace(File.separatorChar, '/');
        if (relPath.startsWith("/")) relPath = relPath.substring(1);
        return new String[]{absPath.toString(), relPath};
    }

    private static String[] splitFrontMatter(String content) {
        if (!content.startsWith("---")) {
            return new String[]{"", content};
        }
        String[] lines = content.split("\n", -1);
        if (lines.length < 2) {
            return new String[]{"", content};
        }
        int endIndex = -1;
        for (int i = 1; i < lines.length; i++) {
            if (lines[i].trim().equals("---")) {
                endIndex = i;
                break;
            }
        }
        if (endIndex == -1) {
            return new String[]{"", content};
        }
        String front = String.join("\n", Arrays.copyOfRange(lines, 1, endIndex));
        String body = String.join("\n", Arrays.copyOfRange(lines, endIndex + 1, lines.length));
        if (body.startsWith("\n")) {
            body = body.substring(1);
        }
        return new String[]{front, body};
    }

    private static String encodeFrontMatter(Map<String, Object> frontData, String relPath, byte[] source) throws IOException {
        if (frontData == null) {
            frontData = new HashMap<>();
        }
        Map<String, Object> i18nData = new LinkedHashMap<>();
        i18nData.put("source_path", relPath);
        i18nData.put("source_hash", hashBytes(source));
        i18nData.put("provider", docsPiProvider());
        i18nData.put("model", docsPiModel());
        i18nData.put("workflow", workflowVersion());
        i18nData.put("generated_at", Instant.now().atZone(ZoneOffset.UTC).format(DateTimeFormatter.ISO_INSTANT));
        frontData.put("x-i18n", i18nData);

        String yaml = YamlHelper.marshal(frontData);
        return "---\n" + yaml + "---\n\n";
    }

    private static boolean docsI18nVerboseLogs() {
        String value = System.getenv("OPENCLAW_DOCS_I18N_VERBOSE_LOGS");
        if (value == null) value = "";
        value = value.trim();
        if (value.isEmpty()) return false;
        switch (value.toLowerCase()) {
            case "1", "true", "yes", "on", "debug", "verbose":
                return true;
            default:
                return false;
        }
    }

    private static String translateSnippet(Context ctx, DocsTranslator translator, TranslationMemory tm,
                                           String segmentID, String textValue, String srcLang, String tgtLang) throws Exception {
        if (textValue == null || textValue.trim().isEmpty()) {
            return textValue;
        }
        String namespace = cacheNamespace();
        String textHash = hashText(textValue);
        String ck = cacheKey(namespace, srcLang, tgtLang, segmentID, textHash);
        TMEntry[] result = new TMEntry[1];
        if (tm.get(ck, result)) {
            return result[0].translated;
        }
        String translated = translator.translate(ctx, textValue, srcLang, tgtLang);
        boolean shouldCache = true;
        Exception validationErr = validateFrontmatterScalarTranslation(textValue, translated);
        if (validationErr != null) {
            if (docsI18nVerboseLogs()) {
                System.out.println("docs-i18n: frontmatter fallback " + segmentID + " reason=" + validationErr.getMessage());
            }
            translated = textValue;
            shouldCache = false;
        }
        TMEntry entry = new TMEntry();
        entry.cacheKey = ck;
        entry.segmentID = segmentID;
        entry.sourcePath = segmentID;
        entry.textHash = textHash;
        entry.text = textValue;
        entry.translated = translated;
        entry.provider = docsPiProvider();
        entry.model = docsPiModel();
        entry.srcLang = srcLang;
        entry.tgtLang = tgtLang;
        entry.updatedAt = Instant.now().atZone(ZoneOffset.UTC).format(DateTimeFormatter.ISO_INSTANT);
        if (shouldCache) {
            tm.put(entry);
        }
        return translated;
    }

    private static Exception validateFrontmatterScalarTranslation(String source, String translated) {
        String trimmed = translated == null ? "" : translated.trim();
        if (trimmed.isEmpty()) {
            return new Exception("empty translation");
        }
        String lower = trimmed.toLowerCase();
        if (lower.contains("<frontmatter>") || lower.contains("</frontmatter>") ||
            lower.contains("<body>") || lower.contains("</body>")) {
            return new Exception("tagged document wrapper detected");
        }
        if (trimmed.contains("[[[FM_")) {
            return new Exception("frontmatter marker leaked into scalar translation");
        }
        if (trimmed.contains("\n---\n") || trimmed.startsWith("---\n")) {
            return new Exception("yaml document boundary detected");
        }
        if (!source.contains("\n") && (long) trimmed.split("\n").length >= 3) {
            return new Exception("unexpected multiline expansion");
        }
        int sourceLen = source == null ? 0 : source.trim().length();
        int translatedLen = trimmed.length();
        if (sourceLen > 0) {
            int limit = sourceLen * 8 + 256;
            if (limit < 512) limit = 512;
            if (translatedLen > limit) {
                return new Exception("unexpected size expansion source=" + sourceLen + " translated=" + translatedLen);
            }
        }
        String[] keys = {"title:", "summary:", "read_when:"};
        for (String key : keys) {
            if (lower.contains("\n" + key) || lower.startsWith(key)) {
                return new Exception("frontmatter key leaked into scalar translation");
            }
        }
        return null;
    }

    // Placeholder methods
    private static String cacheNamespace() {
        return "default";
    }

    private static String cacheKey(String namespace, String srcLang, String tgtLang, String segmentID, String textHash) {
        return namespace + ":" + srcLang + ":" + tgtLang + ":" + segmentID + ":" + textHash;
    }

    private static String hashText(String text) {
        return Integer.toHexString(text.hashCode());
    }

    private static String hashBytes(byte[] bytes) {
        return Integer.toHexString(Arrays.hashCode(bytes));
    }

    private static String docsPiProvider() {
        return "docs-pi";
    }

    private static String docsPiModel() {
        return "default-model";
    }

    private static String workflowVersion() {
        return "1.0";
    }

    // Main method
    public static boolean processFile(Context ctx, DocsTranslator translator, TranslationMemory tm,
                                      String docsRoot, String filePath, String srcLang, String tgtLang) throws Exception {
        String[] resolved = resolveDocsPath(docsRoot, filePath);
        String absPath = resolved[0];
        String relPath = resolved[1];

        byte[] contentBytes = Files.readAllBytes(Paths.get(absPath));
        String content = new String(contentBytes, "UTF-8");

        String[] parts = splitFrontMatter(content);
        String frontMatter = parts[0];
        String body = parts[1];

        Map<String, Object> frontData = new HashMap<>();
        if (!frontMatter.isEmpty()) {
            try {
                frontData = parseYaml(frontMatter);
            } catch (Exception e) {
                throw new Exception("frontmatter parse failed for " + relPath + ": " + e.getMessage(), e);
            }
        }

        translateFrontMatter(ctx, translator, tm, frontData, relPath, srcLang, tgtLang);

        body = translateHTMLBlocks(ctx, translator, body, srcLang, tgtLang);

        List<Segment> segments = extractSegments(body, relPath);

        String namespace = cacheNamespace();
        for (Segment seg : segments) {
            seg.cacheKey = cacheKey(namespace, srcLang, tgtLang, seg.segmentID, seg.textHash);
            TMEntry[] result = new TMEntry[1];
            if (tm.get(seg.cacheKey, result)) {
                seg.translated = result[0].translated;
            } else {
                String translated = translator.translate(ctx, seg.text, srcLang, tgtLang);
                seg.translated = translated;
                TMEntry entry = new TMEntry();
                entry.cacheKey = seg.cacheKey;
                entry.segmentID = seg.segmentID;
                entry.sourcePath = relPath;
                entry.textHash = seg.textHash;
                entry.text = seg.text;
                entry.translated = translated;
                entry.provider = docsPiProvider();
                entry.model = docsPiModel();
                entry.srcLang = srcLang;
                entry.tgtLang = tgtLang;
                entry.updatedAt = Instant.now().atZone(ZoneOffset.UTC).format(DateTimeFormatter.ISO_INSTANT);
                tm.put(entry);
            }
        }

        String translatedBody = applyTranslations(body, segments);
        String updatedFront = encodeFrontMatter(frontData, relPath, contentBytes);

        String outputPath = docsRoot + File.separator + tgtLang + File.separator + relPath;
        Files.createDirectories(Paths.get(outputPath).getParent());
        Files.write(Paths.get(outputPath), (updatedFront + translatedBody).getBytes("UTF-8"));

        return false;
    }

    // Helper methods for translation
    private static String translateHTMLBlocks(Context ctx, DocsTranslator translator, String body, String srcLang, String tgtLang) throws Exception {
        // Placeholder: in real implementation, extract and translate HTML blocks
        return body;
    }

    private static List<Segment> extractSegments(String body, String relPath) {
        // Placeholder: extract segments from body
        List<Segment> segments = new ArrayList<>();
        // Example: split by paragraph or custom logic
        String[] lines = body.split("\n");
        for (int i = 0; i < lines.length; i++) {
            String line = lines[i];
            if (!line.trim().isEmpty()) {
                Segment seg = new Segment();
                seg.segmentID = relPath + ":body:" + i;
                seg.textHash = hashText(line);
                seg.text = line;
                seg.translated = "";
                segments.add(seg);
            }
        }
        return segments;
    }

    private static String applyTranslations(String body, List<Segment> segments) {
        // Placeholder: apply translations back to body
        return body;
    }

    // Helper class for segments
    static class Segment {
        String segmentID;
        String textHash;
        String text;
        String cacheKey;
        String translated;
    }

    // Simple YAML parser (very limited, only for frontmatter)
    private static Map<String, Object> parseYaml(String yaml) throws Exception {
        Map<String, Object> result = new LinkedHashMap<>();
        String[] lines = yaml.split("\n", -1);
        int i = 0;
        while (i < lines.length) {
            String line = lines[i];
            if (line.trim().isEmpty()) {
                i++;
                continue;
            }
            int indent = line.length() - line.stripLeading().length();
            String trimmed = line.trim();
            if (trimmed.startsWith("- ")) {
                // List handling (simplified)
                String key = findKeyForList(result, indent);
                if (key == null) {
                    throw new Exception("Unexpected list item at line: " + line);
                }
                List<Object> list = (List<Object>) result.get(key);
                if (list == null) {
                    list = new ArrayList<>();
                    result.put(key, list);
                }
                list.add(trimmed.substring(2));
                i++;
                continue;
            }
            if (trimmed.contains(":")) {
                String[] parts = trimmed.split(":", 2);
                String key = parts[0].trim();
                String value = parts[1].trim();
                if (value.isEmpty()) {
                    // Nested map or list
                    Map<String, Object> nested = new LinkedHashMap<>();
                    result.put(key, nested);
                    i++;
                    // Read nested content
                    while (i < lines.length) {
                        String nextLine = lines[i];
                        int nextIndent = nextLine.length() - nextLine.stripLeading().length();
                        if (nextIndent <= indent && !nextLine.trim().isEmpty()) {
                            break;
                        }
                        String nextTrimmed = nextLine.trim();
                        if (nextTrimmed.startsWith("- ")) {
                            List<Object> list = new ArrayList<>();
                            nested.put(key, list);
                            list.add(nextTrimmed.substring(2));
                            i++;
                            while (i < lines.length) {
                                String nextNextLine = lines[i];
                                int nextNextIndent = nextNextLine.length() - nextNextLine.stripLeading().length();
                                if (nextNextIndent <= indent + 2 && !nextNextLine.trim().isEmpty()) {
                                    break;
                                }
                                String nextNextTrimmed = nextNextLine.trim();
                                if (nextNextTrimmed.startsWith("- ")) {
                                    list.add(nextNextTrimmed.substring(2));
                                } else {
                                    break;
                                }
                                i++;
                            }
                            break;
                        } else if (nextTrimmed.contains(":")) {
                            String[] nextParts = nextTrimmed.split(":", 2);
                            String nextKey = nextParts[0].trim();
                            String nextValue = nextParts[1].trim();
                            if (nextValue.isEmpty()) {
                                Map<String, Object> subNested = new LinkedHashMap<>();
                                nested.put(nextKey, subNested);
                                i++;
                                while (i < lines.length) {
                                    String subLine = lines[i];
                                    int subIndent = subLine.length() - subLine.stripLeading().length();
                                    if (subIndent <= indent + 2 && !subLine.trim().isEmpty()) {
                                        break;
                                    }
                                    String subTrimmed = subLine.trim();
                                    if (subTrimmed.contains(":")) {
                                        String[] subParts = subTrimmed.split(":", 2);
                                        subNested.put(subParts[0].trim(), subParts[1].trim());
                                    }
                                    i++;
                                }
                                continue;
                            } else {
                                nested.put(nextKey, nextValue);
                            }
                        }
                        i++;
                    }
                } else {
                    result.put(key, value);
                }
            }
            i++;
        }
        return result;
    }

    private static String findKeyForList(Map<String, Object> result, int indent) {
        // Find the last key at lower indent level
        for (Map.Entry<String, Object> entry : result.entrySet()) {
            // This is a simplified heuristic; real YAML parsing is more complex
            return entry.getKey();
        }
        return null;
    }
}
