// abstraction-provenance: {"artifact_sha256": "aa69b31e290d64933eb361f360ae4d69bb9f9a284a335c80bcf7c4b54e996721", "source_sha256": "601a359ab9844f73b89e1e955e7b86d167e2f656a69150775789ece8be93b965", "target_language": "java"}
// tiktok-get-stream.js — portiert nach java
// Quelle: javascript, workspace@local:skills/tiktok-live/scripts/tiktok-get-stream.js
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

import com.microsoft.playwright.Browser;
import com.microsoft.playwright.BrowserContext;
import com.microsoft.playwright.BrowserType;
import com.microsoft.playwright.ElementHandle;
import com.microsoft.playwright.Page;
import com.microsoft.playwright.Playwright;
import com.microsoft.playwright.Request;
import com.microsoft.playwright.options.WaitUntilState;

import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.time.Instant;
import java.time.ZoneOffset;
import java.time.format.DateTimeFormatter;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.TimeUnit;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

public class TikTokGetStream {
    private static final DateTimeFormatter ISO_MILLIS =
            DateTimeFormatter.ofPattern("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'").withZone(ZoneOffset.UTC);
    private static final int MAX_BUFFER = 1024 * 1024;
    private static final String USER_AGENT =
            "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36";

    public static void main(String[] args) {
        if (args.length == 0 || args[0].isEmpty()) {
            System.err.println("Usage: node tiktok-get-stream.js <username>");
            System.exit(1);
        }

        String username = args[0].replaceFirst("^@+", "");
        if (username.isEmpty()) {
            System.err.println("Username must not be empty");
            System.exit(1);
        }

        rejectBusyNode();

        try {
            System.exit(getStreamUrl(username) ? 0 : 1);
        } catch (Exception error) {
            System.err.println(jsonStringify(errorObject(error), 0));
            System.exit(1);
        }
    }

    private static void rejectBusyNode() {
        String rawLimit = System.getenv("TIKTOK_MAX_LOAD_PER_CPU");
        double limit;
        try {
            limit = rawLimit == null ? Double.NaN : Double.parseDouble(rawLimit.trim());
        } catch (NumberFormatException ex) {
            limit = Double.NaN;
        }

        if (!Double.isFinite(limit) || limit <= 0) {
            return;
        }

        int cpuCount = Math.max(1, Runtime.getRuntime().availableProcessors());
        double load = java.lang.management.ManagementFactory.getOperatingSystemMXBean().getSystemLoadAverage();
        double normalizedLoad = load / cpuCount;
        if (normalizedLoad > limit) {
            System.err.printf("NODE_BUSY normalizedLoad=%.2f limit=%.2f%n", normalizedLoad, limit);
            System.exit(75);
        }
    }

    private static boolean verifyLiveStatus(String username) {
        Path checkerPath = Path.of(System.getProperty("user.dir"), "tiktok-check-profile.js");

        try {
            Process process = new ProcessBuilder("node", checkerPath.toString(), username).start();
            CompletableFuture<byte[]> stdoutFuture = readAsync(process.getInputStream());
            CompletableFuture<byte[]> stderrFuture = readAsync(process.getErrorStream());

            boolean completed = process.waitFor(60, TimeUnit.SECONDS);
            if (!completed) {
                process.destroyForcibly();
                process.waitFor();
            }

            String stdout = new String(stdoutFuture.join(), StandardCharsets.UTF_8);
            String stderr = new String(stderrFuture.join(), StandardCharsets.UTF_8);

            if (completed && process.exitValue() == 0) {
                return isLiveJson(stdout);
            }

            String output = !stdout.isEmpty() ? stdout : stderr;
            return isLiveJson(output);
        } catch (Exception ignored) {
            return false;
        }
    }

    private static CompletableFuture<byte[]> readAsync(InputStream input) {
        return CompletableFuture.supplyAsync(() -> {
            try (InputStream in = input; ByteArrayOutputStream out = new ByteArrayOutputStream()) {
                byte[] buffer = new byte[8192];
                int count;
                while ((count = in.read(buffer)) != -1) {
                    out.write(buffer, 0, count);
                    if (out.size() > MAX_BUFFER) {
                        throw new IllegalStateException("Output exceeded maxBuffer");
                    }
                }
                return out.toByteArray();
            } catch (Exception ex) {
                return new byte[0];
            }
        });
    }

    private static boolean isLiveJson(String text) {
        Matcher matcher = Pattern.compile("\"isLive\"\\s*:\\s*true").matcher(text);
        return matcher.find();
    }

    private static boolean getStreamUrl(String username) throws Exception {
        if (!verifyLiveStatus(username)) {
            Map<String, Object> error = new LinkedHashMap<>();
            error.put("username", username);
            error.put("isLive", false);
            error.put("error", "User is not currently live.");
            error.put("timestamp", timestamp());
            System.err.println(jsonStringify(error, 0));
            return false;
        }

        Path snapChromium = Path.of("/snap/bin/chromium");
        Browser browser;

        try (Playwright playwright = Playwright.create()) {
            BrowserType.LaunchOptions launchOptions = new BrowserType.LaunchOptions().setHeadless(true);
            if (Files.exists(snapChromium)) {
                launchOptions.setExecutablePath(snapChromium);
            }

            browser = playwright.chromium().launch(launchOptions);
            try {
                BrowserContext context = browser.newContext(
                        new Browser.NewContextOptions().setUserAgent(USER_AGENT));
                Page page = context.newPage();
                List<Map<String, Object>> flvUrls = new ArrayList<>();

                // Monitor network traffic for FLV streams.
                page.onRequest((Request request) -> {
                    String url = request.url();
                    if (url.contains(".flv") || url.contains("pull-flv")) {
                        Map<String, Object> item = new LinkedHashMap<>();
                        item.put("url", url);
                        item.put("type", request.resourceType());
                        item.put("timestamp", timestamp());
                        flvUrls.add(item);
                    }
                });

                try {
                    // Navigate to live page.
                    page.navigate("https://www.tiktok.com/@" + username + "/live",
                            new Page.NavigateOptions()
                                    .setWaitUntil(WaitUntilState.LOAD)
                                    .setTimeout(60000));

                    // Wait for potential DSGVO/consent dialogs.
                    page.waitForTimeout(3000);

                    // Accept cookies if present.
                    ElementHandle acceptButton = page.querySelector("button[data-e2e=\"cookie-banner-accept\"]");
                    if (acceptButton != null) {
                        acceptButton.click();
                        page.waitForTimeout(1000);
                    }

                    // Wait for stream to load (5-10 seconds typically).
                    page.waitForTimeout(8000);
                    // Additional wait to allow network requests for FLV URLs to be captured.
                    page.waitForTimeout(10000);

                    // Try to trigger video play if needed.
                    ElementHandle video = page.querySelector("video");
                    if (video != null) {
                        try {
                            video.evaluate("v => v.play()");
                        } catch (Exception ignored) {
                            // Ignore playback failures.
                        }
                        page.waitForTimeout(3000);
                    }

                    // Supplement requests with the matching LIVE room's advertised media variants.
                    try {
                        Object result = page.evaluate(metadataScript(), username);
                        if (result instanceof List<?>) {
                            for (Object value : (List<?>) result) {
                                if (value instanceof String) {
                                    Map<String, Object> item = new LinkedHashMap<>();
                                    item.put("url", value);
                                    item.put("type", "metadata");
                                    item.put("timestamp", timestamp());
                                    flvUrls.add(item);
                                }
                            }
                        }
                    } catch (Exception ignored) {
                        // Network capture remains available if metadata is absent.
                    }

                    browser.close();

                    if (!flvUrls.isEmpty()) {
                        Map<String, Map<String, Object>> uniqueByUrl = new LinkedHashMap<>();
                        for (Map<String, Object> item : flvUrls) {
                            uniqueByUrl.put((String) item.get("url"), item);
                        }
                        List<Map<String, Object>> uniqueUrls = new ArrayList<>(uniqueByUrl.values());
                        uniqueUrls.sort(Comparator.comparingInt(
                                item -> -quality((String) item.get("url"))));

                        Map<String, Object> output = new LinkedHashMap<>();
                        output.put("username", username);
                        output.put("isLive", true);
                        output.put("streamCount", uniqueUrls.size());
                        output.put("streams", uniqueUrls);
                        output.put("vlcCommand", "vlc \"" + uniqueUrls.get(0).get("url") + "\"");
                        output.put("timestamp", timestamp());
                        System.out.println(jsonStringify(output, 2));
                        return true;
                    }

                    Map<String, Object> error = new LinkedHashMap<>();
                    error.put("username", username);
                    error.put("isLive", false);
                    error.put("error", "No stream URLs found - user may not be live");
                    error.put("timestamp", timestamp());
                    System.err.println(jsonStringify(error, 0));
                    return false;
                } catch (Exception error) {
                    browser.close();
                    System.err.println(jsonStringify(errorObject(error), 0));
                    return false;
                }
            } finally {
                // The browser is closed in the request-processing path.
            }
        }
    }

    private static String metadataScript() {
        return "(expected) => {" +
                " const node = document.querySelector('#SIGI_STATE');" +
                " const info = node && JSON.parse(node.textContent)?.LiveRoom?.liveRoomUserInfo;" +
                " if (String(info?.user?.uniqueId || '').toLowerCase() !== expected.toLowerCase() || Number(info?.liveRoom?.status) !== 2) return [];" +
                " const urls = new Set(); let visited = 0;" +
                " const domains = ['tiktokcdn.com', 'tiktokcdn-eu.com', 'tiktokcdn-us.com', 'tiktokcdn-in.com', 'ttlivecdn.com'];" +
                " function visit(value, depth) {" +
                "   if (depth > 20 || ++visited > 50000 || urls.size >= 100) return;" +
                "   if (typeof value === 'string') {" +
                "     if (value.length < 524288 && /^[{[]/.test(value)) { try { visit(JSON.parse(value), depth + 1); } catch (_) {} }" +
                "     try {" +
                "       const u = new URL(value), host = u.hostname.toLowerCase(), exp = Number(u.searchParams.get('expire'));" +
                "       if (u.protocol === 'https:' && !u.username && !u.password && domains.some(d => host === d || host.endsWith('.' + d)) && /\\.(flv|m3u8)(?:$|\\?)/i.test(u.pathname + u.search) && (!exp || exp * 1000 > Date.now())) urls.add(u.href);" +
                "     } catch (_) {}" +
                "   } else if (value && typeof value === 'object') for (const item of Object.values(value)) visit(item, depth + 1);" +
                " }" +
                " visit(info.liveRoom, 0); return [...urls];" +
                "}";
    }

    private static int quality(String url) {
        String[][] suffixRanks = {
                {"_origin.", "600"},
                {"_uhd_60.", "550"},
                {"_uhd.", "540"},
                {"_hd_60.", "500"},
                {"_hd.", "450"},
                {"_sd.", "350"},
                {"_ld.", "250"}
        };
        for (String[] entry : suffixRanks) {
            if (url.contains(entry[0])) {
                return Integer.parseInt(entry[1]);
            }
        }

        Matcher matcher = Pattern.compile("(\\d+)p").matcher(url);
        if (matcher.find()) {
            try {
                return Integer.parseInt(matcher.group(1));
            } catch (NumberFormatException ignored) {
                return 0;
            }
        }
        return 0;
    }

    private static Map<String, Object> errorObject(Exception error) {
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("error", true);
        result.put("message", error.getMessage() == null ? error.toString() : error.getMessage());
        result.put("timestamp", timestamp());
        return result;
    }

    private static String timestamp() {
        return ISO_MILLIS.format(Instant.now());
    }

    private static String jsonStringify(Object value, int indent) {
        StringBuilder builder = new StringBuilder();
        appendJson(builder, value, indent, 0);
        return builder.toString();
    }

    private static void appendJson(StringBuilder builder, Object value, int indent, int depth) {
        if (value == null) {
            builder.append("null");
        } else if (value instanceof String) {
            appendQuoted(builder, (String) value);
        } else if (value instanceof Boolean || value instanceof Number) {
            builder.append(value);
        } else if (value instanceof Map<?, ?>) {
            Map<?, ?> map = (Map<?, ?>) value;
            builder.append('{');
            if (!map.isEmpty()) {
                boolean first = true;
                for (Map.Entry<?, ?> entry : map.entrySet()) {
                    if (!first) {
                        builder.append(',');
                    }
                    appendNewlineIndent(builder, indent, depth + 1);
                    appendQuoted(builder, String.valueOf(entry.getKey()));
                    builder.append(indent > 0 ? ": " : ":");
                    appendJson(builder, entry.getValue(), indent, depth + 1);
                    first = false;
                }
                appendNewlineIndent(builder, indent, depth);
            }
            builder.append('}');
        } else if (value instanceof Iterable<?>) {
            builder.append('[');
            boolean first = true;
            for (Object item : (Iterable<?>) value) {
                if (!first) {
                    builder.append(',');
                }
                appendNewlineIndent(builder, indent, depth + 1);
                appendJson(builder, item, indent, depth + 1);
                first = false;
            }
            if (!first) {
                appendNewlineIndent(builder, indent, depth);
            }
            builder.append(']');
        } else {
            appendQuoted(builder, String.valueOf(value));
        }
    }

    private static void appendNewlineIndent(StringBuilder builder, int indent, int depth) {
        if (indent > 0) {
            builder.append('\n');
            builder.append(" ".repeat(indent * depth));
        }
    }

    private static void appendQuoted(StringBuilder builder, String value) {
        builder.append('"');
        for (int i = 0; i < value.length(); i++) {
            char c = value.charAt(i);
            switch (c) {
                case '"':
                    builder.append("\\\"");
                    break;
                case '\\':
                    builder.append("\\\\");
                    break;
                case '\b':
                    builder.append("\\b");
                    break;
                case '\f':
                    builder.append("\\f");
                    break;
                case '\n':
                    builder.append("\\n");
                    break;
                case '\r':
                    builder.append("\\r");
                    break;
                case '\t':
                    builder.append("\\t");
                    break;
                default:
                    if (c < 0x20) {
                        builder.append(String.format("\\u%04x", (int) c));
                    } else {
                        builder.append(c);
                    }
            }
        }
        builder.append('"');
    }
}
