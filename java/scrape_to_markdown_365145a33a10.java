// abstraction-provenance: {"artifact_sha256": "4f387ac36d90d0c7e864aae230a934f25d4b72af3e20f9036faf29785b8aed85", "source_sha256": "f76d25200d74ebc530580d7a7afb24c88ee8981f06c4d1734500f4cc830c4fe9", "target_language": "java"}
// scrape_to_markdown.py — portiert nach java
// Quelle: python, OpenClaw@gateway1:skills/web-markdown-scraper/scripts/scrape_to_markdown.py
// auch in: OpenClaw@gateway2:skills/web-markdown-scraper/scripts/scrape_to_markdown.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.net.URI;
import java.net.URISyntaxException;
import java.net.URL;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.time.Duration;
import java.util.*;
import java.util.concurrent.ConcurrentHashMap;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import java.util.stream.Collectors;

import org.jsoup.Jsoup;
import org.jsoup.nodes.Document;
import org.jsoup.nodes.Element;
import org.jsoup.select.Elements;
import org.commonmark.node.Node;
import org.commonmark.parser.Parser;
import org.commonmark.renderer.html.HtmlRenderer;

public class ScrapeToMarkdown {
    private static final Pattern TITLE_PATTERN = Pattern.compile("<title[^>]*>(.*?)</title>", Pattern.CASE_INSENSITIVE | Pattern.DOTALL);
    private static final Pattern TAG_PATTERN = Pattern.compile("<[^>]+>");
    private static final Pattern WHITESPACE_PATTERN = Pattern.compile("\\s+");
    private static final Pattern NON_WORD_PATTERN = Pattern.compile("[^\\w\\s-]");
    private static final Pattern MULTIPLE_NEWLINES = Pattern.compile("\n{3,}");

    private static final List<String> MAIN_SELECTORS = Arrays.asList(
        "article",
        "main",
        "[role='main']",
        ".post-content",
        ".entry-content",
        ".article-content",
        "body"
    );

    private static final HttpClient HTTP_CLIENT = HttpClient.newBuilder()
        .connectTimeout(Duration.ofSeconds(30))
        .build();

    public static String toStr(Object value) {
        if (value == null) {
            return "";
        }
        if (value instanceof byte[]) {
            return new String((byte[]) value, StandardCharsets.UTF_8);
        }
        return value.toString();
    }

    public static String slugify(String text, int maxLen) {
        if (text == null) {
            return "page";
        }
        text = NON_WORD_PATTERN.matcher(text).replaceAll("").trim().toLowerCase();
        text = text.replaceAll("[-\\s]+", "-");
        text = text.substring(0, Math.min(text.length(), maxLen)).replaceAll("^-+", "").replaceAll("-+$", "");
        return text.isEmpty() ? "page" : text;
    }

    public static String extractHtml(Object obj) {
        if (obj == null) {
            return "";
        }
        String[] attrs = {"html", "raw_html", "content", "markup", "body", "inner_html"};
        for (String attr : attrs) {
            try {
                java.lang.reflect.Method method = obj.getClass().getMethod(attr);
                Object value = method.invoke(obj);
                String text = toStr(value);
                if (text.contains("<") && text.contains(">")) {
                    return text;
                }
            } catch (Exception e) {
                // ignore and try next
            }
            try {
                java.lang.reflect.Field field = obj.getClass().getField(attr);
                Object value = field.get(obj);
                String text = toStr(value);
                if (text.contains("<") && text.contains(">")) {
                    return text;
                }
            } catch (Exception e) {
                // ignore
            }
        }
        String text = toStr(obj);
        return text.contains("<") && text.contains(">") ? text : "";
    }

    public static String extractTitle(String html) {
        if (html == null) return "";
        Matcher m = TITLE_PATTERN.matcher(html);
        if (!m.find()) {
            return "";
        }
        String title = m.group(1);
        title = TAG_PATTERN.matcher(title).replaceAll(" ");
        title = WHITESPACE_PATTERN.matcher(title).replaceAll(" ").trim();
        return title;
    }

    public static class FetchResult {
        public final Object page;
        public final String backend;

        public FetchResult(Object page, String backend) {
            this.page = page;
            this.backend = backend;
        }
    }

    public static FetchResult fetchPage(String url, boolean js, String waitSelector, int timeout, String automatchDomain) throws Exception {
        // Since we cannot use PlayWright in Java easily, we use HttpClient for non-JS
        // For JS=true, we would need a headless browser, but we'll simulate with a warning
        if (js) {
            throw new UnsupportedOperationException("JavaScript rendering (PlayWright) not supported in Java version");
        }

        HttpRequest request = HttpRequest.newBuilder()
            .uri(new URI(url))
            .timeout(Duration.ofSeconds(timeout))
            .GET()
            .build();

        HttpResponse<String> response = HTTP_CLIENT.send(request, HttpResponse.BodyHandlers.ofString());
        return new FetchResult(response, "java.net.http.HttpClient.send");
    }

    public static class HtmlSelectorResult {
        public final String html;
        public final String selector;

        public HtmlSelectorResult(String html, String selector) {
            this.html = html;
            this.selector = selector;
        }
    }

    public static HtmlSelectorResult pickMainHtml(Object page, String preferredSelector) {
        List<String> selectors = new ArrayList<>();
        if (preferredSelector != null && !preferredSelector.isEmpty()) {
            selectors.add(preferredSelector);
        }
        selectors.addAll(MAIN_SELECTORS);

        String rawHtml = extractHtml(page);
        if (rawHtml.isEmpty()) {
            return new HtmlSelectorResult("", null);
        }

        Document doc = Jsoup.parse(rawHtml);
        for (String selector : selectors) {
            Elements elements = doc.select(selector);
            if (!elements.isEmpty()) {
                String html = elements.first().html();
                if (html.length() >= 120) {
                    return new HtmlSelectorResult(html, selector);
                }
            }
        }

        return new HtmlSelectorResult(rawHtml, null);
    }

    public static String htmlToMarkdown(String html, boolean preserveLinks, int bodyWidth) {
        // Since we don't have html2text in Java, we use a simple conversion
        // This is a very basic implementation. For production, use a library like flexmark or commonmark-java with custom renderer
        // But note: we need HTML to Markdown, so we use Jsoup to clean and then do minimal conversion

        if (html == null || html.isEmpty()) {
            return "";
        }

        Document doc = Jsoup.parse(html);
        doc.select("script, style").remove();

        // Convert some HTML to Markdown-like
        // This is a simplified version
        String text = doc.body().text("");
        StringBuilder md = new StringBuilder();
        convertElementToMarkdown(doc.body(), md, preserveLinks);
        String result = md.toString();
        result = MULTIPLE_NEWLINES.matcher(result).replaceAll("\n\n").trim();
        return result;
    }

    private static void convertElementToMarkdown(Element element, StringBuilder md, boolean preserveLinks) {
        for (Element child : element.children()) {
            String tagName = child.tagName().toLowerCase();
            switch (tagName) {
                case "p":
                    convertElementToMarkdown(child, md, preserveLinks);
                    md.append("\n\n");
                    break;
                case "br":
                    md.append("\n");
                    break;
                case "strong":
                case "b":
                    md.append("**");
                    convertElementToMarkdown(child, md, preserveLinks);
                    md.append("**");
                    break;
                case "em":
                case "i":
                    md.append("*");
                    convertElementToMarkdown(child, md, preserveLinks);
                    md.append("*");
                    break;
                case "a":
                    if (preserveLinks) {
                        String href = child.attr("href");
                        String text = child.text();
                        md.append("[").append(text).append("](").append(href).append(")");
                    } else {
                        convertElementToMarkdown(child, md, preserveLinks);
                    }
                    break;
                case "h1":
                    md.append("# ").append(child.text()).append("\n\n");
                    break;
                case "h2":
                    md.append("## ").append(child.text()).append("\n\n");
                    break;
                case "h3":
                    md.append("### ").append(child.text()).append("\n\n");
                    break;
                case "h4":
                    md.append("#### ").append(child.text()).append("\n\n");
                    break;
                case "h5":
                    md.append("##### ").append(child.text()).append("\n\n");
                    break;
                case "h6":
                    md.append("###### ").append(child.text()).append("\n\n");
                    break;
                case "ul":
                    for (Element li : child.select("> li")) {
                        md.append("* ");
                        convertElementToMarkdown(li, md, preserveLinks);
                        md.append("\n");
                    }
                    md.append("\n");
                    break;
                case "ol":
                    int num = 1;
                    for (Element li : child.select("> li")) {
                        md.append(num).append(". ");
                        convertElementToMarkdown(li, md, preserveLinks);
                        md.append("\n");
                        num++;
                    }
                    md.append("\n");
                    break;
                case "pre":
                    md.append("```\n").append(child.text()).append("\n```\n\n");
                    break;
                case "code":
                    md.append("`").append(child.text()).append("`");
                    break;
                default:
                    convertElementToMarkdown(child, md, preserveLinks);
                    break;
            }
        }
        // For text nodes
        String ownText = element.ownText();
        if (!ownText.isEmpty()) {
            md.append(ownText);
        }
    }

    public static List<String> loadUrls(List<String> urlArgs, String urlFile) throws IOException {
        List<String> urls = new ArrayList<>(urlArgs);
        if (urlFile != null && !urlFile.isEmpty()) {
            Path path = Paths.get(urlFile);
            if (Files.exists(path)) {
                List<String> lines = Files.readAllLines(path, StandardCharsets.UTF_8);
                for (String line : lines) {
                    line = line.trim();
                    if (!line.isEmpty() && !line.startsWith("#")) {
                        urls.add(line);
                    }
                }
            }
        }
        // Remove duplicates
        return urls.stream().distinct().collect(Collectors.toList());
    }

    public static boolean validateUrl(String url) {
        try {
            URI uri = new URI(url);
            String scheme = uri.getScheme();
            String host = uri.getHost();
            return (scheme != null && (scheme.equals("http") || scheme.equals("https"))) && host != null;
        } catch (URISyntaxException e) {
            return false;
        }
    }

    public static void main(String[] args) {
        ArgParser parser = new ArgParser();
        try {
            parser.parse(args);
        } catch (Exception e) {
            System.err.println("{\"ok\": false, \"error\": \"Argument parsing failed: " + e.getMessage() + "\"}");
            System.exit(1);
        }

        List<String> urls = new ArrayList<>();
        try {
            urls = loadUrls(parser.url, parser.urlFile);
        } catch (IOException e) {
            System.err.println("{\"ok\": false, \"error\": \"Failed to read URL file: " + e.getMessage() + "\"}");
            System.exit(1);
        }

        if (urls.isEmpty()) {
            System.out.println("{\"ok\": false, \"error\": \"No URLs provided\"}");
            System.exit(1);
        }

        for (String u : urls) {
            if (!validateUrl(u)) {
                System.out.println("{\"ok\": false, \"error\": \"Invalid URL: " + u + "\"}");
                System.exit(1);
            }
        }

        Path outDir = Paths.get(parser.outputDir);
        try {
            Files.createDirectories(outDir);
        } catch (IOException e) {
            System.err.println("{\"ok\": false, \"error\": \"Failed to create output directory: " + e.getMessage() + "\"}");
            System.exit(1);
        }

        List<Map<String, Object>> results = new ArrayList<>();

        for (String url : urls) {
            Map<String, Object> item = new HashMap<>();
            item.put("url", url);
            item.put("ok", false);
            item.put("title", "");
            item.put("status", null);
            item.put("selector_used", null);
            item.put("backend", null);
            item.put("markdown", "");
            item.put("preview", "");
            item.put("output_markdown_file", null);
            item.put("error", null);

            try {
                FetchResult fetchResult = fetchPage(url, parser.js, parser.waitSelector, parser.timeout, parser.automatchDomain);
                HtmlSelectorResult htmlResult = pickMainHtml(fetchResult.page, parser.selector);
                if (htmlResult.html.isEmpty()) {
                    throw new RuntimeException("No HTML content extracted from page");
                }

                String title = extractTitle(htmlResult.html);
                if (title.isEmpty()) {
                    try {
                        URL u = new URL(url);
                        title = u.getHost();
                    } catch (Exception e) {
                        title = "unknown";
                    }
                }

                String markdown = htmlToMarkdown(htmlResult.html, parser.preserveLinks, parser.bodyWidth);

                String filename = slugify(url, 80) + "-" + slugify(title, 80) + ".md";
                Path mdPath = outDir.resolve(filename);
                Files.write(mdPath, markdown.getBytes(StandardCharsets.UTF_8));

                Object status = null;
                if (fetchResult.page instanceof HttpResponse) {
                    status = ((HttpResponse<?>) fetchResult.page).statusCode();
                }

                item.put("ok", true);
                item.put("title", title);
                item.put("status", status);
                item.put("selector_used", htmlResult.selector);
                item.put("backend", fetchResult.backend);
                item.put("markdown", markdown);
                item.put("preview", markdown.length() > 1200 ? markdown.substring(0, 1200) : markdown);
                item.put("output_markdown_file", mdPath.toString());

            } catch (Exception e) {
                item.put("error", e.getMessage());
            }

            results.add(item);
        }

        boolean ok = results.stream().anyMatch(item -> (Boolean) item.get("ok"));
        int successCount = (int) results.stream().filter(item -> (Boolean) item.get("ok")).count();
        int failureCount = results.size() - successCount;

        Map<String, Object> payload = new HashMap<>();
        payload.put("ok", ok);
        payload.put("count", results.size());
        payload.put("success_count", successCount);
        payload.put("failure_count", failureCount);
        payload.put("output_index_file", outDir.resolve("index.json").toString());
        payload.put("results", results);

        Path indexPath = outDir.resolve("index.json");
        try {
            String json = toJsonString(payload, 2);
            Files.write(indexPath, json.getBytes(StandardCharsets.UTF_8));
            System.out.println(toJsonString(payload, 0));
        } catch (IOException e) {
            System.err.println("{\"ok\": false, \"error\": \"Failed to write index.json: " + e.getMessage() + "\"}");
            System.exit(1);
        }
    }

    // Simple argument parser
    static class ArgParser {
        List<String> url = new ArrayList<>();
        String urlFile = "";
        String selector = "";
        boolean js = false;
        String waitSelector = "";
        boolean preserveLinks = false;
        int bodyWidth = 0;
        int timeout = 30;
        String outputDir = "outputs";
        String automatchDomain = "";

        void parse(String[] args) {
            for (int i = 0; i < args.length; i++) {
                switch (args[i]) {
                    case "--url":
                        if (i + 1 < args.length) {
                            url.add(args[++i]);
                        } else {
                            throw new IllegalArgumentException("Missing value for --url");
                        }
                        break;
                    case "--url-file":
                        if (i + 1 < args.length) {
                            urlFile = args[++i];
                        } else {
                            throw new IllegalArgumentException("Missing value for --url-file");
                        }
                        break;
                    case "--selector":
                        if (i + 1 < args.length) {
                            selector = args[++i];
                        } else {
                            throw new IllegalArgumentException("Missing value for --selector");
                        }
                        break;
                    case "--js":
                        js = true;
                        break;
                    case "--wait-selector":
                        if (i + 1 < args.length) {
                            waitSelector = args[++i];
                        } else {
                            throw new IllegalArgumentException("Missing value for --wait-selector");
                        }
                        break;
                    case "--preserve-links":
                        preserveLinks = true;
                        break;
                    case "--body-width":
                        if (i + 1 < args.length) {
                            bodyWidth = Integer.parseInt(args[++i]);
                        } else {
                            throw new IllegalArgumentException("Missing value for --body-width");
                        }
                        break;
                    case "--timeout":
                        if (i + 1 < args.length) {
                            timeout = Integer.parseInt(args[++i]);
                        } else {
                            throw new IllegalArgumentException("Missing value for --timeout");
                        }
                        break;
                    case "--output-dir":
                        if (i + 1 < args.length) {
                            outputDir = args[++i];
                        } else {
                            throw new IllegalArgumentException("Missing value for --output-dir");
                        }
                        break;
                    case "--automatch-domain":
                        if (i + 1 < args.length) {
                            automatchDomain = args[++i];
                        } else {
                            throw new IllegalArgumentException("Missing value for --automatch-domain");
                        }
                        break;
                    default:
                        throw new IllegalArgumentException("Unknown argument: " + args[i]);
                }
            }
        }
    }

    // Simple JSON serializer for maps (only for this use case)
    public static String toJsonString(Object obj, int indent) {
        StringBuilder sb = new StringBuilder();
        toJsonString(obj, sb, indent, 0);
        return sb.toString();
    }

    private static void toJsonString(Object obj, StringBuilder sb, int indent, int level) {
        if (obj == null) {
            sb.append("null");
            return;
        }
        if (obj instanceof String) {
            sb.append("\"").append(escapeJson((String) obj)).append("\"");
            return;
        }
        if (obj instanceof Number || obj instanceof Boolean) {
            sb.append(obj.toString());
            return;
        }
        if (obj instanceof Map) {
            Map<?, ?> map = (Map<?, ?>) obj;
            sb.append("{");
            if (indent > 0) sb.append("\n");
            int i = 0;
            for (Map.Entry<?, ?> entry : map.entrySet()) {
                if (i > 0) {
                    sb.append(",");
                    if (indent > 0) sb.append("\n");
                }
                if (indent > 0) {
                    sb.append(" ".repeat((level + 1) * indent));
                }
                sb.append("\"").append(entry.getKey()).append("\": ");
                toJsonString(entry.getValue(), sb, indent, level + 1);
                i++;
            }
            if (indent > 0) {
                sb.append("\n").append(" ".repeat(level * indent));
            }
            sb.append("}");
            return;
        }
        if (obj instanceof List) {
            List<?> list = (List<?>) obj;
            sb.append("[");
            if (indent > 0) sb.append("\n");
            for (int i = 0; i < list.size(); i++) {
                if (i > 0) {
                    sb.append(",");
                    if (indent > 0) sb.append("\n");
                }
                if (indent > 0) {
                    sb.append(" ".repeat((level + 1) * indent));
                }
                toJsonString(list.get(i), sb, indent, level + 1);
            }
            if (indent > 0) {
                sb.append("\n").append(" ".repeat(level * indent));
            }
            sb.append("]");
            return;
        }
        // Fallback
        sb.append("\"").append(obj.toString()).append("\"");
    }

    private static String escapeJson(String s) {
        return s.replace("\\", "\\\\")
               .replace("\"", "\\\"")
               .replace("\b", "\\b")
               .replace("\f", "\\f")
               .replace("\n", "\\n")
               .replace("\r", "\\r")
               .replace("\t", "\\t");
    }
}
