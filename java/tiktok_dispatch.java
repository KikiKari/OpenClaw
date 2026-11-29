// abstraction-provenance: {"artifact_sha256": "2c5ff038cb1da936dbb0815340733faa1b74eaaaa983523f7dff1b9d8e70a393", "source_sha256": "45aea0585b505f4595b62dea70da07f9651b9a258792f87151bc4daad2591185", "target_language": "java"}
// tiktok_dispatch.py — portiert nach java
// Quelle: python, workspace@local:tiktok-monitor/tiktok_dispatch.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.net.*;
import java.nio.file.*;
import java.util.*;
import java.util.concurrent.*;
import java.util.regex.*;

public class TikTokDispatch {
    private static final int EXIT_OFFLINE = 1;
    private static final int EXIT_TECHNICAL = 2;
    private static final int EXIT_USAGE = 64;
    private static final int EXIT_OVERLOADED = 75;
    private static final Pattern HANDLE_RE = Pattern.compile("^[A-Za-z0-9._]{1,24}$");
    private static final Pattern URL_RE = Pattern.compile("https?://[^\\s\"'<>]+");
    private static final int MAX_CAPTURE = 1024 * 1024;
    private static final int DEFAULT_MAX_ACTIVE = 1;
    private static final int OFFLINE_RECHECK_DELAY_SECONDS = 8;
    private static final String STREAM_USER_AGENT =
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) " +
        "AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Safari/537.36";

    private static final Path ROOT = Paths.get("").toAbsolutePath().getParent();
    private static final Path MONITOR = ROOT.resolve("tiktok-monitor").resolve("tt-live.sh");
    private static final Path PW_ENHANCED = ROOT.resolve("skills").resolve("tiktok-live-mon");
    private static final Path PW_BASIC = ROOT.resolve("skills").resolve("tiktok-live").resolve("scripts");

    private static final Map<String, String> QUALITY_LABELS = new HashMap<>();
    private static final List<String> QUALITY_ORDER = Arrays.asList(
        "origin", "uhd_60", "hd_60", "hd", "sd", "ld"
    );

    static {
        QUALITY_LABELS.put("origin", "Original");
        QUALITY_LABELS.put("uhd_60", "1080p60");
        QUALITY_LABELS.put("hd_60", "720p60");
        QUALITY_LABELS.put("hd", "720p");
        QUALITY_LABELS.put("sd", "540p");
        QUALITY_LABELS.put("ld", "360p");
        QUALITY_LABELS.put("ao", "Audio");
    }

    public static class Result {
        public String status;
        public String method;
        public int exitCode;
        public String url;
        public Map<String, Object> info;
        public List<Map<String, Object>> qualities;
        public String roomId;
        public Map<String, Object> sourceData;

        public Result(String status, String method, int exitCode) {
            this.status = status;
            this.method = method;
            this.exitCode = exitCode;
        }

        public Result(String status, String method, int exitCode, String url) {
            this(status, method, exitCode);
            this.url = url;
        }

        public Result(String status, String method, int exitCode, String url,
                      Map<String, Object> info, List<Map<String, Object>> qualities, String roomId) {
            this(status, method, exitCode, url);
            this.info = info;
            this.qualities = qualities;
            this.roomId = roomId;
        }
    }

    private static int maxActiveDispatchers() {
        String raw = System.getenv().getOrDefault("TIKTOK_DISPATCH_MAX_ACTIVE", 
                                                  String.valueOf(DEFAULT_MAX_ACTIVE));
        try {
            return Math.max(1, Math.min(Integer.parseInt(raw), 32));
        } catch (NumberFormatException e) {
            return DEFAULT_MAX_ACTIVE;
        }
    }

    private static FileChannel acquireDispatchSlot() throws IOException {
        String lockDir = System.getenv().getOrDefault("TIKTOK_DISPATCH_LOCK_DIR", "/tmp");
        Files.createDirectories(Paths.get(lockDir));
        
        for (int slot = 0; slot < maxActiveDispatchers(); slot++) {
            Path lockPath = Paths.get(lockDir, 
                String.format("openclaw-tiktok-dispatch-%d-%d.lock", 
                             ProcessHandle.current().uid(), slot));
            RandomAccessFile lockFile = new RandomAccessFile(lockPath.toFile(), "rw");
            FileChannel channel = lockFile.getChannel();
            
            try {
                channel.tryLock();
                return channel;
            } catch (IOException e) {
                channel.close();
                lockFile.close();
            }
        }
        return null;
    }

    private static Map<String, Object> payloadFor(Result result) {
        Map<String, Object> payload = new HashMap<>();
        payload.put("status", result.status);
        payload.put("query_session", System.getenv().get("TIKTOK_QUERY_SESSION_ID"));
        payload.put("execution", System.getenv().getOrDefault("TIKTOK_EXECUTION_CONTEXT", "auto"));
        payload.put("node", System.getenv().get("TIKTOK_NODE_ID"));
        payload.put("method", result.method);
        payload.put("exit_code", result.exitCode);
        
        if (result.url != null) {
            payload.put("url", result.url);
        }
        if (result.info != null) {
            payload.put("info", result.info);
        }
        if (result.qualities != null) {
            payload.put("qualities", result.qualities);
        }
        if (result.roomId != null) {
            payload.put("room_id", result.roomId);
        }
        return payload;
    }

    private static String normalizeHandle(String raw) throws IllegalArgumentException {
        String value = raw.trim().replaceAll("^@", "").toLowerCase();
        if (!HANDLE_RE.matcher(value).matches()) {
            throw new IllegalArgumentException(
                "invalid TikTok handle; expected 1-24 letters, digits, dots, or underscores");
        }
        return value;
    }

    private static class CommandResult {
        Integer exitCode;
        String stdout;
        String stderr;

        CommandResult(Integer exitCode, String stdout, String stderr) {
            this.exitCode = exitCode;
            this.stdout = stdout;
            this.stderr = stderr;
        }
    }

    private static CommandResult runBounded(List<String> command, int timeout) {
        try {
            ProcessBuilder pb = new ProcessBuilder(command);
            Process process = pb.start();
            
            StringBuilder stdout = new StringBuilder();
            StringBuilder stderr = new StringBuilder();
            
            ExecutorService executor = Executors.newFixedThreadPool(2);
            Future<Void> outFuture = executor.submit(() -> {
                try (BufferedReader reader = new BufferedReader(
                        new InputStreamReader(process.getInputStream()))) {
                    String line;
                    while ((line = reader.readLine()) != null && stdout.length() < MAX_CAPTURE) {
                        stdout.append(line).append("\n");
                    }
                }
                return null;
            });
            
            Future<Void> errFuture = executor.submit(() -> {
                try (BufferedReader reader = new BufferedReader(
                        new InputStreamReader(process.getErrorStream()))) {
                    String line;
                    while ((line = reader.readLine()) != null && stderr.length() < MAX_CAPTURE) {
                        stderr.append(line).append("\n");
                    }
                }
                return null;
            });
            
            boolean finished = process.waitFor(timeout, TimeUnit.SECONDS);
            if (!finished) {
                process.destroyForcibly();
                process.waitFor(3, TimeUnit.SECONDS);
                return new CommandResult(null, stdout.toString(), 
                    "timeout after " + timeout + "s; " + stderr.toString());
            }
            
            outFuture.get(1, TimeUnit.SECONDS);
            errFuture.get(1, TimeUnit.SECONDS);
            
            return new CommandResult(process.exitValue(), stdout.toString(), stderr.toString());
        } catch (Exception e) {
            return new CommandResult(null, "", e.getMessage());
        }
    }

    private static Map<String, Object> jsonObject(String... texts) {
        List<String> candidates = new ArrayList<>();
        for (String text : texts) {
            candidates.add(text);
            String[] lines = text.split("\n");
            Collections.reverse(Arrays.asList(lines));
            candidates.addAll(Arrays.asList(lines));
        }
        
        for (String candidate : candidates) {
            candidate = candidate.trim();
            if (!candidate.startsWith("{")) {
                continue;
            }
            try {
                // Note: In real implementation, you'd use a JSON library like Jackson or Gson
                // This is a simplified placeholder
                return parseJson(candidate);
            } catch (Exception e) {
                continue;
            }
        }
        return null;
    }

    private static String findUrl(String stdout, Map<String, Object> data) {
        if (data != null) {
            for (String key : Arrays.asList("url", "streamUrl", "stream_url")) {
                Object value = data.get(key);
                if (value instanceof String && URL_RE.matcher((String) value).matches()) {
                    return (String) value;
                }
            }
            Object streams = data.get("streams");
            if (streams instanceof List) {
                for (Object stream : (List<?>) streams) {
                    if (stream instanceof Map) {
                        Object value = ((Map<?, ?>) stream).get("url");
                        if (value instanceof String && URL_RE.matcher((String) value).matches()) {
                            return (String) value;
                        }
                    }
                }
            }
        }
        
        String[] lines = stdout.split("\n");
        for (int i = lines.length - 1; i >= 0; i--) {
            String value = lines[i].trim();
            if (URL_RE.matcher(value).matches()) {
                return value;
            }
        }
        return null;
    }

    private static boolean streamUrlIsPlayable(String url, int timeout) {
        try {
            URLConnection connection = new URL(url).openConnection();
            connection.setRequestProperty("User-Agent", STREAM_USER_AGENT);
            connection.setRequestProperty("Accept", 
                "application/vnd.apple.mpegurl,application/x-mpegURL,*/*");
            connection.setRequestProperty("Referer", "https://www.tiktok.com/");
            connection.setRequestProperty("Range", "bytes=0-4095");
            
            if (connection instanceof HttpURLConnection) {
                ((HttpURLConnection) connection).setRequestMethod("GET");
                ((HttpURLConnection) connection).setConnectTimeout(Math.max(1, Math.min(timeout, 15)) * 1000);
                
                try (InputStream is = connection.getInputStream()) {
                    byte[] sample = new byte[4096];
                    int bytesRead = is.read(sample);
                    int statusCode = ((HttpURLConnection) connection).getResponseCode();
                    
                    if (statusCode != 200 && statusCode != 206 || bytesRead <= 0) {
                        return false;
                    }
                    return !url.toLowerCase().contains(".m3u8") || 
                           new String(sample, 0, bytesRead).contains("#EXTM3U");
                }
            }
        } catch (Exception e) {
            return false;
        }
        return false;
    }

    private static boolean restrictionText(String... texts) {
        String combined = String.join(" ", texts).toLowerCase();
        String[] markers = {
            "restricted", "age-restricted", "altersbeschränkt", "mature content",
            "login erforderlich", "stream became restricted"
        };
        for (String marker : markers) {
            if (combined.contains(marker)) {
                return true;
            }
        }
        return false;
    }

    private static boolean dependencyText(String... texts) {
        String combined = String.join(" ", texts).toLowerCase();
        String[] markers = {
            "cannot find module", "not installed", "command not found",
            "no such file", "executable doesn't exist"
        };
        for (String marker : markers) {
            if (combined.contains(marker)) {
                return true;
            }
        }
        return false;
    }

    private static boolean offlineText(String... texts) {
        String combined = String.join(" ", texts).toLowerCase();
        String[] markers = {
            "not currently live", "is not live", "user is offline", "\"islive\":false"
        };
        for (String marker : markers) {
            if (combined.contains(marker)) {
                return true;
            }
        }
        return false;
    }

    private static String resolvedQualityFromUrl(String url) {
        for (String key : QUALITY_ORDER) {
            if (url.contains("_" + key + ".")) {
                return key;
            }
        }
        if (url.contains("_uhd.") || url.contains("_full_hd")) {
            return "uhd_60";
        }
        return "unknown";
    }

    private static List<Map<String, Object>> qualitiesFromStreams(Object streams) {
        Map<String, Map<String, Object>> merged = new LinkedHashMap<>();
        Set<String> seen = new HashSet<>();
        
        if (streams instanceof List) {
            for (Object streamObj : (List<?>) streams) {
                if (!(streamObj instanceof Map)) {
                    continue;
                }
                Map<?, ?> stream = (Map<?, ?>) streamObj;
                Object urlObj = stream.get("url");
                if (!(urlObj instanceof String) || ((String) urlObj).isEmpty()) {
                    continue;
                }
                String url = (String) urlObj;
                String base = url.split("\\?", 2)[0];
                if (seen.contains(base)) {
                    continue;
                }
                seen.add(base);
                
                String key = (String) stream.getOrDefault("resolvedQuality", 
                                                         resolvedQualityFromUrl(url));
                String container = (String) stream.getOrDefault("container", 
                    url.contains(".m3u8") ? "hls" : "flv");
                
                Map<String, Object> entry = merged.computeIfAbsent(key, k -> {
                    Map<String, Object> newEntry = new HashMap<>();
                    newEntry.put("key", key);
                    newEntry.put("label", QUALITY_LABELS.getOrDefault(key, key));
                    newEntry.put("height", 0);
                    newEntry.put("hls", null);
                    newEntry.put("flv", null);
                    newEntry.put("source", "playwright");
                    return newEntry;
                });
                
                if (("hls".equals(container) || "flv".equals(container)) && 
                    entry.get(container) == null) {
                    entry.put(container, url);
                }
            }
        }
        
        List<Map<String, Object>> result = new ArrayList<>(merged.values());
        result.sort((a, b) -> {
            String keyA = (String) a.get("key");
            String keyB = (String) b.get("key");
            
            if ("ao".equals(keyA)) return -1;
            if ("ao".equals(keyB)) return 1;
            
            int indexA = QUALITY_ORDER.indexOf(keyA);
            int indexB = QUALITY_ORDER.indexOf(keyB);
            
            if (indexA != -1 && indexB != -1) return Integer.compare(indexA, indexB);
            if (indexA != -1) return -1;
            if (indexB != -1) return 1;
            
            return keyA.compareTo(keyB);
        });
        
        return result;
    }

    private static List<Map<String, Object>> mergeQualities(List<Map<String, Object>> primary, 
                                                           List<Map<String, Object>> secondary) {
        Map<String, Map<String, Object>> byKey = new LinkedHashMap<>();
        
        List<Map<String, Object>> allEntries = new ArrayList<>();
        if (primary != null) allEntries.addAll(primary);
        if (secondary != null) allEntries.addAll(secondary);
        
        for (Map<String, Object> entry : allEntries) {
            if (!(entry.get("key") instanceof String)) {
                continue;
            }
            String key = (String) entry.get("key");
            
            if (!byKey.containsKey(key)) {
                byKey.put(key, new HashMap<>(entry));
            } else {
                Map<String, Object> existing = byKey.get(key);
                for (String container : Arrays.asList("hls", "flv")) {
                    if (existing.get(container) == null && entry.get(container) != null) {
                        existing.put(container, entry.get(container));
                    }
                }
            }
        }
        
        return new ArrayList<>(byKey.values());
    }

    private static Result pythonFirst(String operation, String handle, int timeout) {
        List<String> command = new ArrayList<>(Arrays.asList("bash", MONITOR.toString(), operation, handle));
        if ("url".equals(operation)) {
            command.addAll(Arrays.asList("--verbose", "--json"));
        }
        
        CommandResult cmdResult = runBounded(command, timeout);
        Map<String, Object> data = jsonObject(cmdResult.stdout, cmdResult.stderr);
        String url = findUrl(cmdResult.stdout, data);
        String source = "python_api";
        
        if (cmdResult.stderr != null) {
            Pattern pattern = Pattern.compile("# source:\\s*([A-Za-z0-9_-]+)");
            Matcher matcher = pattern.matcher(cmdResult.stderr);
            if (matcher.find()) {
                source = "python_" + matcher.group(1).replace("-", "_");
            }
        }
        
        if (data != null && data.get("source") instanceof String) {
            source = "python_" + ((String) data.get("source")).replace("-", "_");
        }
        
        if ("url".equals(operation) && cmdResult.exitCode != null && cmdResult.exitCode == 0 && url != null) {
            Object infoObj = data != null ? data.get("info") : null;
            Object qualitiesObj = data != null ? data.get("qualities") : null;
            Object roomIdObj = data != null ? data.get("room_id") : null;
            
            Map<String, Object> info = (infoObj instanceof Map) ? (Map<String, Object>) infoObj : null;
            List<Map<String, Object>> qualities = (qualitiesObj instanceof List) ? 
                (List<Map<String, Object>>) qualitiesObj : null;
            String roomId = (roomIdObj != null) ? roomIdObj.toString() : null;
            
            return new Result("live", source, 0, url, info, qualities, roomId);
        }
        
        if ("check".equals(operation) && data != null) {
            Object liveObj = data.get("live");
            if (Boolean.TRUE.equals(liveObj) && cmdResult.exitCode != null && cmdResult.exitCode == 0) {
                return new Result("live", "python_webcast", 0);
            }
            if (Boolean.FALSE.equals(liveObj) && 
                cmdResult.exitCode != null && cmdResult.exitCode == EXIT_OFFLINE) {
                return new Result("offline", "python_webcast", EXIT_OFFLINE);
            }
        }
        
        if (cmdResult.exitCode != null && cmdResult.exitCode == EXIT_OFFLINE) {
            return new Result("offline", source, EXIT_OFFLINE);
        }
        
        String status = dependencyText(cmdResult.stdout, cmdResult.stderr) ? 
                       "dependency_missing" : "technical_error";
        return new Result(status, source, EXIT_TECHNICAL);
    }

    private static Result directMediaFallback(String handle, int timeout) {
        List<Map.Entry<String, List<String>>> candidates = Arrays.asList(
            new AbstractMap.SimpleEntry<>(
                "direct_streamlink",
                Arrays.asList(
                    "streamlink", "--stream-url",
                    "https://www.tiktok.com/@" + handle + "/live",
                    "720p,best,480p,360p,worst"
                )
            ),
            new AbstractMap.SimpleEntry<>(
                "direct_yt_dlp",
                Arrays.asList(
                    "yt-dlp", "-g", "-f", "best[height<=720]/best",
                    "https://www.tiktok.com/@" + handle + "/live"
                )
            )
        );
        
        boolean available = false;
        for (Map.Entry<String, List<String>> candidate : candidates) {
            String method = candidate.getKey();
            List<String> command = candidate.getValue();
            
            CommandResult cmdResult = runBounded(command, Math.min(timeout, 45));
            if (cmdResult.exitCode == null && dependencyText(cmdResult.stderr)) {
                continue;
            }
            available = true;
            String url = findUrl(cmdResult.stdout, jsonObject(cmdResult.stdout, cmdResult.stderr));
            if (cmdResult.exitCode != null && cmdResult.exitCode == 0 && url != null && 
                streamUrlIsPlayable(url, timeout)) {
                return new Result("live", method, 0, url);
            }
        }
        
        return new Result(
            available ? "technical_error" : "dependency_missing",
            "direct_media_fallbacks",
            EXIT_TECHNICAL
        );
    }

    private static Result nodeFallback(String operation, String handle, String quality, int timeout) {
        List<Map.Entry<String, Map.Entry<Path, List<String>>>> candidates;
        
        if ("check".equals(operation)) {
            candidates = Arrays.asList(
                new AbstractMap.SimpleEntry<>(
                    "playwright_enhanced",
                    new AbstractMap.SimpleEntry<>(
                        PW_ENHANCED.resolve("tiktok-check-profile.js"),
                        Arrays.asList(handle)
                    )
                ),
                new AbstractMap.SimpleEntry<>(
                    "playwright_basic",
                    new AbstractMap.SimpleEntry<>(
                        PW_BASIC.resolve("tiktok-check-profile.js"),
                        Arrays.asList(handle)
                    )
                )
            );
        } else {
            candidates = Arrays.asList(
                new AbstractMap.SimpleEntry<>(
                    "playwright_streamlink_ytdlp",
                    new AbstractMap.SimpleEntry<>(
                        PW_ENHANCED.resolve("tiktok-get-stream.js"),
                        Arrays.asList(handle, quality, "--json")
                    )
                ),
                new AbstractMap.SimpleEntry<>(
                    "playwright_network_basic",
                    new AbstractMap.SimpleEntry<>(
                        PW_BASIC.resolve("tiktok-get-stream.js"),
                        Arrays.asList(handle, "--json")
                    )
                )
            );
        }
        
        List<String> statuses = new ArrayList<>();
        for (Map.Entry<String, Map.Entry<Path, List<String>>> candidate : candidates) {
            String method = candidate.getKey();
            Path script = candidate.getValue().getKey();
            List<String> extra = candidate.getValue().getValue();
            
            List<String> command = new ArrayList<>();
            command.add("node");
            command.add(script.toString());
            command.addAll(extra);
            
            CommandResult cmdResult = runBounded(command, timeout);
            Map<String, Object> data = jsonObject(cmdResult.stdout, cmdResult.stderr);
            String url = findUrl(cmdResult.stdout, data);
            
            String jsonData = (data != null) ? data.toString() : "{}"; // Simplified
            
            if (restrictionText(cmdResult.stdout, cmdResult.stderr, jsonData)) {
                return new Result("restricted", method, EXIT_OFFLINE);
            }
            
            if (cmdResult.exitCode != null && cmdResult.exitCode == 0 && "url".equals(operation) && url != null) {
                if (streamUrlIsPlayable(url, timeout)) {
                    List<Map<String, Object>> qualities = (data != null) ? 
                        qualitiesFromStreams(data.get("streams")) : new ArrayList<>();
                    return new Result("live", method, 0, url, null, qualities.isEmpty() ? null : qualities, null);
                }
                statuses.add("technical_error");
                continue;
            }
            
            if (data != null && Boolean.FALSE.equals(data.getOrDefault("live", data.get("isLive")))) {
                statuses.add("offline");
                continue;
            }
            
            if (cmdResult.exitCode != null && cmdResult.exitCode == 0 && "check".equals(operation) && data != null) {
                Object live = data.getOrDefault("live", data.get("isLive"));
                if (Boolean.TRUE.equals(live)) {
                    return new Result("live", method, 0);
                }
            }
            
            if (offlineText(cmdResult.stdout, cmdResult.stderr, jsonData)) {
                statuses.add("offline");
                continue;
            }
            
            statuses.add(dependencyText(cmdResult.stdout, cmdResult.stderr) ? 
                        "dependency_missing" : "technical_error");
        }
        
        if (!statuses.isEmpty() && statuses.stream().allMatch(s -> "offline".equals(s))) {
            return new Result("offline", "all_node_fallbacks", EXIT_OFFLINE);
        }
        if (!statuses.isEmpty() && statuses.stream().allMatch(s -> "dependency_missing".equals(s))) {
            return new Result("dependency_missing", "all_node_fallbacks", EXIT_TECHNICAL);
        }
        return new Result("technical_error", "all_available_methods", EXIT_TECHNICAL);
    }

    private static int dispatch(String operation, String handle, boolean jsonOutput, 
                               String quality, int timeout) throws IOException, InterruptedException {
        FileChannel slot = acquireDispatchSlot();
        Result finalResult;
        
        if (slot == null) {
            finalResult = new Result("overloaded", "concurrency_preflight", EXIT_OVERLOADED);
        } else {
            try {
                Result first = pythonFirst(operation, handle, timeout);
                if ("url".equals(operation) && "live".equals(first.status) && first.url != null) {
                    finalResult = first;
                } else {
                    Result direct = null;
                    if ("url".equals(operation) && "offline".equals(first.status)) {
                        direct = directMediaFallback(handle, timeout);
                    }
                    
                    Result fallback = (direct != null && "live".equals(direct.status)) ? 
                                      direct : nodeFallback(operation, handle, quality, timeout);
                    
                    if ("offline".equals(first.status) && "offline".equals(fallback.status)) {
                        try {
                            Thread.sleep(OFFLINE_RECHECK_DELAY_SECONDS * 1000);
                        } catch (InterruptedException e) {
                            Thread.currentThread().interrupt();
                            throw e;
                        }
                        
                        Result recheck = pythonFirst(operation, handle, timeout);
                        if ("live".equals(recheck.status)) {
                            fallback = recheck;
                        } else if (!"offline".equals(recheck.status)) {
                            fallback = new Result("technical_error", 
                                "offline_recheck_inconclusive", EXIT_TECHNICAL);
                        } else if ("url".equals(operation)) {
                            Result directRecheck = directMediaFallback(handle, timeout);
                            if ("live".equals(directRecheck.status)) {
                                fallback = directRecheck;
                            }
                        }
                    }
                    
                    if ("offline".equals(fallback.status) && !"offline".equals(first.status)) {
                        finalResult = new Result("technical_error", "source_disagreement", EXIT_TECHNICAL);
                    } else if (Arrays.asList("live", "offline", "restricted").contains(fallback.status)) {
                        finalResult = fallback;
                    } else if ("live".equals(first.status)) {
                        finalResult = first;
                    } else {
                        finalResult = fallback;
                    }
                }
            } finally {
                slot.close();
            }
        }
        
        Map<String, Object> payload = payloadFor(finalResult);
        if (jsonOutput || "check".equals(operation) || "overloaded".equals(finalResult.status)) {
            System.out.println(toJson(payload)); // Simplified - would need proper JSON library
        } else if (finalResult.url != null) {
            System.out.println(finalResult.url);
        }
        
        if (jsonOutput && Arrays.asList("offline", "restricted").contains(finalResult.status)) {
            return 0;
        }
        return finalResult.exitCode;
    }

    // Placeholder methods - would need proper implementations with JSON libraries
    private static Map<String, Object> parseJson(String json) {
        // Implementation would require a JSON library
        return new HashMap<>();
    }
    
    private static String toJson(Map<String, Object> map) {
        // Implementation would require a JSON library
        return map.toString();
    }

    public static void main(String[] args) {
        if (args.length < 2) {
            System.err.println("Usage: java TikTokDispatch <operation> <handle> [options]");
            System.exit(EXIT_USAGE);
        }
        
        String operation = args[0];
        String handle;
        try {
            handle = normalizeHandle(args[1]);
        } catch (IllegalArgumentException e) {
            System.err.println(e.getMessage());
            System.exit(EXIT_USAGE);
        }
        
        boolean jsonOutput = Arrays.asList(args).contains("--json");
        String quality = "hd";
        int timeout = 45;
        
        // Parse additional arguments
        for (int i = 2; i < args.length; i++) {
            if ("--quality".equals(args[i]) && i + 1 < args.length) {
                quality = args[++i];
            } else if ("--timeout".equals(args[i]) && i + 1 < args.length) {
                try {
                    timeout = Integer.parseInt(args[++i]);
                    timeout = Math.max(1, Math.min(timeout, 120));
                } catch (NumberFormatException e) {
                    System.err.println("Invalid timeout value");
                    System.exit(EXIT_USAGE);
                }
            }
        }
        
        try {
            int exitCode = dispatch(operation, handle, jsonOutput, quality, timeout);
            System.exit(exitCode);
        } catch (Exception e) {
            System.err.println("Error: " + e.getMessage());
            System.exit(EXIT_TECHNICAL);
        }
    }
}
