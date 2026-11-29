// abstraction-provenance: {"artifact_sha256": "21120b915cbd3bab630fbc555e3a5a1417fb5c3be8ccc55548524753560fce1c", "source_sha256": "cd11fc8bc644022a96b91220c00f3433ce344c6e40d56a88ad8cb353191e2171", "target_language": "java"}
// localized_links.go — portiert nach java
// Quelle: go, workspace@local:skills/github-clones/openclaw/scripts/docs-i18n/localized_links.go
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.nio.file.attribute.BasicFileAttributes;
import java.util.*;
import java.util.regex.*;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.annotation.JsonProperty;
import org.yaml.snakeyaml.Yaml;

class RouteIndex {
    String targetLang;
    Map<String, String> redirects = new HashMap<>();
    Set<String> sourceRoutes = new HashSet<>();
    Set<String> localizedRoutes = new HashSet<>();
    Set<String> localePrefixes = new HashSet<>();

    RouteIndex(String targetLang) {
        this.targetLang = targetLang != null ? targetLang.trim() : "";
    }

    static class DocsConfig {
        @JsonProperty("redirects")
        public List<DocsRedirect> redirects = new ArrayList<>();
    }

    static class DocsRedirect {
        @JsonProperty("source")
        public String source;
        @JsonProperty("destination")
        public String destination;
    }

    private static final Pattern LOCALE_DIR_RE = Pattern.compile("^[a-z]{2,3}(?:-[A-Za-z0-9]{2,8})?$");
    private static final Pattern FENCED_BACKTICK_CODE_BLOCK = Pattern.compile("(?ms)(^|\\n)[ \\t]*```[^\\n]*\\n.*?\\n[ \\t]*```[ \\t]*(?:\\n|$)");
    private static final Pattern FENCED_T_CODE_BLOCK = Pattern.compile("(?ms)(^|\\n)[ \\t]*~~~[^\\n]*\\n.*?\\n[ \\t]*~~~[ \\t]*(?:\\n|$)");
    private static final Pattern MARKDOWN_LINK_TARGET_RE = Pattern.compile("!?\\[[^\\]]*\\]\\(([^)]+)\\)");
    private static final Pattern HREF_DOUBLE_QUOTED_VALUE_RE = Pattern.compile("\\bhref\\s*=\\s*\"([^\"]*)\"");
    private static final Pattern HREF_SINGLE_QUOTED_VALUE_RE = Pattern.compile("\\bhref\\s*=\\s*'([^']*)'");
    private static final Pattern INLINE_CODE_RE = Pattern.compile("`[^`\\n]+`");

    public static RouteIndex loadRouteIndex(String docsRoot, String targetLang) throws IOException {
        RouteIndex index = new RouteIndex(targetLang);
        index.loadRedirects(Paths.get(docsRoot, "docs.json"));
        index.loadRoutes(docsRoot);
        return index;
    }

    private void loadRedirects(Path configPath) throws IOException {
        if (!Files.exists(configPath)) return;
        ObjectMapper mapper = new ObjectMapper();
        DocsConfig config = mapper.readValue(configPath.toFile(), DocsConfig.class);
        for (DocsRedirect item : config.redirects) {
            String source = normalizeRoute(item.source);
            String destination = normalizeRoute(item.destination);
            if (source.isEmpty() || destination.isEmpty()) continue;
            redirects.put(source, destination);
        }
    }

    private void loadRoutes(String docsRoot) throws IOException {
        Set<String> prefixes = discoverLocalePrefixes(docsRoot);
        if (!this.targetLang.isEmpty()) {
            prefixes.add(this.targetLang);
        }
        this.localePrefixes = prefixes;

        Path root = Paths.get(docsRoot);
        Files.walkFileTree(root, new SimpleFileVisitor<Path>() {
            @Override
            public FileVisitResult visitFile(Path path, BasicFileAttributes attrs) throws IOException {
                String fileName = path.toString();
                if (!isMarkdownFile(fileName)) return FileVisitResult.CONTINUE;

                Path relPathObj = root.relativize(path);
                String relPath = normalizeSlashes(relPathObj.toString());
                String firstSegment = firstPathSegment(relPath);

                String content = new String(Files.readAllBytes(path), StandardCharsets.UTF_8);
                List<String> permalinks = extractPermalinks(content);

                if (firstSegment.equals(targetLang)) {
                    String trimmedRel = relPath.substring(firstSegment.length());
                    if (trimmedRel.startsWith("/")) trimmedRel = trimmedRel.substring(1);
                    addRouteCandidates(localizedRoutes, trimmedRel, permalinks);
                } else if (isLocalePrefix(firstSegment)) {
                    // Skip
                } else {
                    addRouteCandidates(sourceRoutes, relPath, permalinks);
                }
                return FileVisitResult.CONTINUE;
            }
        });
    }

    private Set<String> discoverLocalePrefixes(String docsRoot) throws IOException {
        Set<String> locales = new HashSet<>();
        File dir = new File(docsRoot);
        File[] entries = dir.listFiles();
        if (entries != null) {
            for (File entry : entries) {
                if (entry.isDirectory() && LOCALE_DIR_RE.matcher(entry.getName()).matches()) {
                    locales.add(entry.getName());
                }
            }
        }
        return locales;
    }

    private boolean isMarkdownFile(String path) {
        return path.endsWith(".md") || path.endsWith(".mdx");
    }

    private String normalizeSlashes(String path) {
        return path.replace("\\", "/");
    }

    private String firstPathSegment(String relPath) {
        if (relPath.isEmpty()) return "";
        int idx = relPath.indexOf('/');
        return idx == -1 ? relPath : relPath.substring(0, idx);
    }

    private void addRouteCandidates(Set<String> routes, String relPath, List<String> permalinks) {
        String base = relPath;
        if (base.endsWith(".md")) base = base.substring(0, base.length() - 3);
        else if (base.endsWith(".mdx")) base = base.substring(0, base.length() - 4);

        if (!base.equals(relPath)) {
            addRoute(routes, normalizeRoute(base));
            if (base.equals("index")) {
                addRoute(routes, "/");
            } else if (base.endsWith("/index")) {
                addRoute(routes, normalizeRoute(base.substring(0, base.length() - 5)));
            }
        }

        for (String permalink : permalinks) {
            addRoute(routes, normalizeRoute(permalink));
        }
    }

    private void addRoute(Set<String> routes, String route) {
        if (!route.isEmpty()) routes.add(route);
    }

    private List<String> extractPermalinks(String content) {
        String[] parts = splitFrontMatter(content);
        String frontMatter = parts[0];
        if (frontMatter.trim().isEmpty()) return Collections.emptyList();

        Yaml yaml = new Yaml();
        Map<String, Object> data = yaml.load(frontMatter);
        if (data == null || !data.containsKey("permalink")) return Collections.emptyList();

        Object permalinkObj = data.get("permalink");
        if (!(permalinkObj instanceof String)) return Collections.emptyList();

        String permalink = ((String) permalinkObj).trim();
        if (permalink.isEmpty()) return Collections.emptyList();

        return Collections.singletonList(permalink);
    }

    private String[] splitFrontMatter(String content) {
        if (content.startsWith("---")) {
            int endIdx = content.indexOf("---", 3);
            if (endIdx != -1) {
                return new String[]{content.substring(3, endIdx), content.substring(endIdx + 3)};
            }
        }
        return new String[]{content, ""};
    }

    private String normalizeRoute(String path) {
        String trimmed = path.trim();
        if (trimmed.isEmpty()) return "";
        String stripped = trimmed.startsWith("/") ? trimmed.substring(1) : trimmed;
        if (stripped.isEmpty()) return "/";
        return "/" + stripped;
    }

    public String localizeBodyLinks(String body) {
        if (targetLang.isEmpty() || targetLang.equalsIgnoreCase("en")) return body;

        PlaceholderState state = new PlaceholderState();
        List<String> placeholders = new ArrayList<>();
        Map<String, String> mapping = new HashMap<>();

        String masked = maskMatches(body, FENCED_BACKTICK_CODE_BLOCK, state, placeholders, mapping);
        masked = maskMatches(masked, FENCED_T_CODE_BLOCK, state, placeholders, mapping);
        masked = maskMatches(masked, INLINE_CODE_RE, state, placeholders, mapping);

        masked = rewriteMarkdownLinkTargets(masked, this);
        masked = rewriteHrefTargets(masked, this);

        return unmaskMarkdown(masked, placeholders, mapping);
    }

    private String rewriteMarkdownLinkTargets(String text, RouteIndex ri) {
        Matcher m = MARKDOWN_LINK_TARGET_RE.matcher(text);
        StringBuilder sb = new StringBuilder();
        int lastEnd = 0;
        while (m.find()) {
            sb.append(text, lastEnd, m.start(2));
            if (text.charAt(m.start()) == '!') {
                sb.append(m.group(1));
            } else {
                sb.append(ri.localizeURL(m.group(1)));
            }
            lastEnd = m.end();
        }
        sb.append(text.substring(lastEnd));
        return sb.toString();
    }

    private String rewriteHrefTargets(String text, RouteIndex ri) {
        text = rewriteCapturedTargets(text, HREF_DOUBLE_QUOTED_VALUE_RE, 1, ri);
        text = rewriteCapturedTargets(text, HREF_SINGLE_QUOTED_VALUE_RE, 1, ri);
        return text;
    }

    private String rewriteCapturedTargets(String text, Pattern re, int groupIndex, RouteIndex ri) {
        Matcher m = re.matcher(text);
        StringBuilder sb = new StringBuilder();
        int lastEnd = 0;
        while (m.find()) {
            sb.append(text, lastEnd, m.start(groupIndex));
            sb.append(ri.localizeURL(m.group(groupIndex)));
            lastEnd = m.end();
        }
        sb.append(text.substring(lastEnd));
        return sb.toString();
    }

    public String localizeURL(String raw) {
        String trimmed = raw.trim();
        if (trimmed.isEmpty()) return raw;
        if (trimmed.startsWith("#") || trimmed.startsWith("//")) return raw;
        if (hasURLScheme(trimmed)) return raw;

        String[] parts = splitURLSuffix(trimmed);
        String pathPart = parts[0];
        String suffix = parts[1];

        if (!pathPart.startsWith("/")) return raw;

        String normalized = normalizeRoute(pathPart);
        if (routeHasLocalePrefix(normalized)) return raw;

        Optional<String> canonical = resolveRoute(normalized);
        if (canonical.isEmpty()) return raw;
        if (!localizedRoutes.contains(canonical.get())) return raw;

        return prefixLocaleRoute(targetLang, canonical.get()) + suffix;
    }

    private boolean hasURLScheme(String raw) {
        return raw.startsWith("http://") || raw.startsWith("https://") ||
               raw.startsWith("mailto:") || raw.startsWith("tel:") ||
               raw.startsWith("data:") || raw.startsWith("javascript:");
    }

    private String[] splitURLSuffix(String raw) {
        int idx = -1;
        for (int i = 0; i < raw.length(); i++) {
            char c = raw.charAt(i);
            if (c == '?' || c == '#') {
                idx = i;
                break;
            }
        }
        if (idx == -1) return new String[]{raw, ""};
        return new String[]{raw.substring(0, idx), raw.substring(idx)};
    }

    private String prefixLocaleRoute(String lang, String route) {
        if (route.equals("/")) return "/" + lang;
        return "/" + lang + route;
    }

    private boolean routeHasLocalePrefix(String route) {
        if (route.equals("/")) return false;
        String firstSegment = route.startsWith("/") ? route.substring(1) : route;
        int idx = firstSegment.indexOf('/');
        if (idx == -1) firstSegment = firstSegment;
        else firstSegment = firstSegment.substring(0, idx);
        return isLocalePrefix(firstSegment);
    }

    private boolean isLocalePrefix(String segment) {
        return !segment.isEmpty() && localePrefixes.contains(segment);
    }

    private Optional<String> resolveRoute(String route) {
        String current = normalizeRoute(route);
        if (current.isEmpty()) return Optional.empty();

        Set<String> seen = new HashSet<>();
        seen.add(current);

        while (redirects.containsKey(current)) {
            current = redirects.get(current);
            if (seen.contains(current)) return Optional.empty();
            seen.add(current);
        }

        if (current.equals("/")) {
            return localizedRoutes.contains("/") ? Optional.of("/") : Optional.empty();
        }
        if (sourceRoutes.contains(current) || localizedRoutes.contains(current)) {
            return Optional.of(current);
        }
        return Optional.empty();
    }

    private String maskMatches(String text, Pattern pattern, PlaceholderState state, List<String> placeholders, Map<String, String> mapping) {
        Matcher m = pattern.matcher(text);
        StringBuilder sb = new StringBuilder();
        int lastEnd = 0;
        while (m.find()) {
            sb.append(text, lastEnd, m.start());
            String placeholder = "___" + (state.next++);
            placeholders.add(placeholder);
            mapping.put(placeholder, m.group(0));
            sb.append(placeholder);
            lastEnd = m.end();
        }
        sb.append(text.substring(lastEnd));
        return sb.toString();
    }

    private String unmaskMarkdown(String masked, List<String> placeholders, Map<String, String> mapping) {
        String result = masked;
        for (String p : placeholders) {
            if (mapping.containsKey(p)) {
                result = result.replace(p, mapping.get(p));
            }
        }
        return result;
    }

    private static class PlaceholderState {
        int next = 0;
    }

    public static void main(String[] args) throws Exception {
        // Example usage
        RouteIndex ri = RouteIndex.loadRouteIndex(".", "fr");
        String result = ri.localizeBodyLinks("Check [this link](/about) or [this](/contact)");
        System.out.println(result);
    }
}
