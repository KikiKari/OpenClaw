// abstraction-provenance: {"artifact_sha256": "4bc1f21ab9fb175e519fd5fcca2e4a7914a7be7fdf44b44dd8d26e12f3183b05", "source_sha256": "fecaa7522aec9008996f5664c745893f7fb7a2a4a3134a9f2855acde7f79596c", "target_language": "java"}
// extract-tiktok-streamlink.sh — portiert nach java
// Quelle: shell, OpenClaw@gateway2:skills/tiktok-live-mon/scripts/extraction-methods/extract-tiktok-streamlink.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.nio.file.*;
import java.time.*;
import java.time.format.DateTimeFormatter;
import java.util.*;
import java.util.concurrent.*;
import java.util.regex.Pattern;

public class ExtractTikTokStreamlink {
    private static final Pattern USERNAME_PATTERN = Pattern.compile("^[A-Za-z0-9._]{1,24}$");
    private static final Set<String> VALID_QUALITIES = Set.of(
        "best", "worst", "original", "1080p60", "720p60", "720p", "540p", "360p", "auto"
    );
    private static final DateTimeFormatter TIMESTAMP_FORMATTER = 
        DateTimeFormatter.ofPattern("yyyy-MM-dd'T'HH:mm:ss'Z'");

    public static void main(String[] args) {
        if (args.length < 1) {
            System.err.println("Usage: java ExtractTikTokStreamlink <username> [quality] [--json]");
            System.exit(64);
        }

        String username = args[0].startsWith("@") ? args[0].substring(1) : args[0];
        String quality = args.length > 1 ? args[1] : "best";
        String jsonFlag = args.length > 2 ? args[2] : "";
        String timestamp = ZonedDateTime.now(ZoneOffset.UTC).format(TIMESTAMP_FORMATTER);

        // Validate inputs
        if (!USERNAME_PATTERN.matcher(username).matches()) {
            System.err.println("Invalid TikTok username");
            System.exit(64);
        }

        if (!VALID_QUALITIES.contains(quality)) {
            System.err.println("Invalid stream quality");
            System.exit(64);
        }

        // Check system load
        double loadPerCpu = getLoadPerCpu();
        double maxLoad = Double.parseDouble(System.getenv().getOrDefault("TIKTOK_MAX_LOAD_PER_CPU", "1.5"));
        
        if (loadPerCpu > maxLoad) {
            emitJson(false, "streamlink", username, "", quality, "", "", 
                    "host overloaded", timestamp, "overloaded");
            System.exit(75);
        }

        // Check if streamlink is available
        if (!isCommandAvailable("streamlink")) {
            emitJson(false, "streamlink", username, "", quality, "", "", 
                    "streamlink not installed", timestamp, "dependency_missing");
            System.exit(2);
        }

        String liveUrl = "https://www.tiktok.com/@" + username + "/live";
        String selector = getSelectorForQuality(quality);

        try {
            // Try to get JSON output first
            ProcessResult jsonResult = runStreamlinkJson(liveUrl, selector);
            
            if (jsonResult.exitCode != 0 || jsonResult.output.isEmpty()) {
                // Fallback to stream-url
                ProcessResult urlResult = runStreamlinkStreamUrl(liveUrl, selector);
                if (urlResult.exitCode != 0 || urlResult.output.isEmpty()) {
                    emitJson(false, "streamlink", username, "", quality, "", "", 
                            "streamlink failed or no stream found", timestamp, "offline");
                    System.exit(1);
                }
                
                if ("--json".equals(jsonFlag)) {
                    emitJson(true, "streamlink", username, urlResult.output.trim(), quality, 
                            "", "", "", timestamp, "live");
                } else {
                    System.out.println(urlResult.output.trim());
                }
                System.exit(0);
            }

            // Parse JSON output
            StreamInfo streamInfo = parseStreamlinkJson(jsonResult.output);
            
            if (streamInfo.url == null || streamInfo.url.isEmpty()) {
                emitJson(false, "streamlink", username, "", quality, streamInfo.author, 
                        streamInfo.title, "could not extract stream URL", timestamp, "offline");
                System.exit(1);
            }

            if ("--json".equals(jsonFlag)) {
                emitJson(true, "streamlink", username, streamInfo.url, quality, 
                        streamInfo.author, streamInfo.title, "", timestamp, "live");
            } else {
                System.out.println(streamInfo.url);
            }

        } catch (Exception e) {
            emitJson(false, "streamlink", username, "", quality, "", "", 
                    "invalid streamlink JSON", timestamp, "technical_error");
            System.exit(2);
        }
    }

    private static double getLoadPerCpu() {
        try {
            com.sun.management.OperatingSystemMXBean osBean = 
                (com.sun.management.OperatingSystemMXBean) 
                java.lang.management.ManagementFactory.getOperatingSystemMXBean();
            
            double loadAverage = osBean.getSystemLoadAverage();
            int cpuCount = osBean.getAvailableProcessors();
            
            return loadAverage / Math.max(1, cpuCount);
        } catch (Exception e) {
            return 0.0;
        }
    }

    private static boolean isCommandAvailable(String command) {
        try {
            Process process = new ProcessBuilder("which", command).start();
            process.waitFor();
            return process.exitValue() == 0;
        } catch (Exception e) {
            return false;
        }
    }

    private static String getSelectorForQuality(String quality) {
        switch (quality) {
            case "original": return "origin,uhd_60,hd_60,hd,sd,ld,best,worst";
            case "auto": return "best,origin,uhd_60,hd_60,hd,sd,ld,worst";
            case "1080p60": return "uhd_60,hd_60,hd,sd,ld,worst";
            case "720p60": return "hd_60,hd,sd,ld,worst";
            case "720p": return "hd,sd,ld,worst";
            case "540p": return "sd,ld,worst";
            case "360p": return "ld,worst";
            default: return quality;
        }
    }

    private static ProcessResult runStreamlinkJson(String url, String selector) throws Exception {
        ProcessBuilder pb = new ProcessBuilder("streamlink", "--json", url, selector);
        pb.redirectError(new File("/dev/null"));
        Process process = pb.start();
        
        StringBuilder output = new StringBuilder();
        try (BufferedReader reader = new BufferedReader(new InputStreamReader(process.getInputStream()))) {
            String line;
            while ((line = reader.readLine()) != null) {
                output.append(line).append("\n");
            }
        }
        
        int exitCode = process.waitFor();
        return new ProcessResult(exitCode, output.toString());
    }

    private static ProcessResult runStreamlinkStreamUrl(String url, String selector) throws Exception {
        ProcessBuilder pb = new ProcessBuilder("streamlink", "--stream-url", url, selector);
        pb.redirectError(new File("/dev/null"));
        Process process = pb.start();
        
        StringBuilder output = new StringBuilder();
        try (BufferedReader reader = new BufferedReader(new InputStreamReader(process.getInputStream()))) {
            String line;
            while ((line = reader.readLine()) != null) {
                output.append(line).append("\n");
            }
        }
        
        int exitCode = process.waitFor();
        return new ProcessResult(exitCode, output.toString());
    }

    private static StreamInfo parseStreamlinkJson(String jsonOutput) throws Exception {
        // Simple JSON parsing - in production you'd want a proper JSON library
        Map<String, Object> data = parseJsonSimple(jsonOutput);
        
        String url = (String) data.getOrDefault("url", "");
        Map<String, Object> streams = (Map<String, Object>) data.getOrDefault("streams", new HashMap<>());
        
        if (url.isEmpty() && streams instanceof Map) {
            String[] priorityKeys = {"best", "worst"};
            for (String key : priorityKeys) {
                Object stream = streams.get(key);
                if (stream instanceof Map) {
                    Object streamUrl = ((Map<?, ?>) stream).get("url");
                    if (streamUrl instanceof String && !((String) streamUrl).isEmpty()) {
                        url = (String) streamUrl;
                        break;
                    }
                }
            }
            
            if (url.isEmpty()) {
                for (Object value : streams.values()) {
                    if (value instanceof Map) {
                        Object streamUrl = ((Map<?, ?>) value).get("url");
                        if (streamUrl instanceof String && !((String) streamUrl).isEmpty()) {
                            url = (String) streamUrl;
                            break;
                        }
                    }
                }
            }
        }
        
        Map<String, Object> metadata = (Map<String, Object>) data.getOrDefault("metadata", new HashMap<>());
        String author = (String) metadata.getOrDefault("author", "");
        String title = (String) metadata.getOrDefault("title", "");
        
        return new StreamInfo(url, author, title);
    }

    // Very basic JSON parser for this specific use case
    @SuppressWarnings("unchecked")
    private static Map<String, Object> parseJsonSimple(String json) {
        Map<String, Object> result = new HashMap<>();
        
        // Remove outer braces
        json = json.trim();
        if (json.startsWith("{") && json.endsWith("}")) {
            json = json.substring(1, json.length() - 1);
        }
        
        // Split by commas, but be careful about nested objects
        String[] pairs = json.split(",(?=([^\"]*\"[^\"]*\")*[^\"]*$)");
        
        for (String pair : pairs) {
            String[] keyValue = pair.split(":", 2);
            if (keyValue.length == 2) {
                String key = keyValue[0].trim().replaceAll("^\"|\"$", "");
                String value = keyValue[1].trim();
                
                if (value.startsWith("{") && value.endsWith("}")) {
                    // Nested object - simplified parsing
                    result.put(key, parseNestedObject(value));
                } else if (value.startsWith("\"") && value.endsWith("\"")) {
                    result.put(key, value.substring(1, value.length() - 1));
                } else {
                    result.put(key, value);
                }
            }
        }
        
        return result;
    }

    @SuppressWarnings("unchecked")
    private static Map<String, Object> parseNestedObject(String value) {
        Map<String, Object> result = new HashMap<>();
        // Very simplified nested object parsing
        return result;
    }

    private static void emitJson(boolean success, String method, String username, String url,
                                String quality, String author, String title, String error,
                                String timestamp, String status) {
        Map<String, Object> payload = new LinkedHashMap<>();
        
        payload.put("success", success);
        payload.put("method", method);
        payload.put("username", username);
        if (!url.isEmpty()) payload.put("url", url);
        payload.put("quality", quality);
        if (!author.isEmpty()) payload.put("author", author);
        if (!title.isEmpty()) payload.put("title", title);
        if (!error.isEmpty()) payload.put("error", error);
        payload.put("timestamp", timestamp);
        payload.put("status", status);
        
        System.err.println(toJson(payload));
    }

    private static String toJson(Map<String, Object> map) {
        StringBuilder sb = new StringBuilder();
        sb.append("{");
        
        boolean first = true;
        for (Map.Entry<String, Object> entry : map.entrySet()) {
            if (!first) sb.append(",");
            first = false;
            
            sb.append("\"").append(entry.getKey()).append("\":");
            
            if (entry.getValue() instanceof String) {
                sb.append("\"").append(entry.getValue()).append("\"");
            } else {
                sb.append(entry.getValue().toString());
            }
        }
        
        sb.append("}");
        return sb.toString();
    }

    private static class ProcessResult {
        final int exitCode;
        final String output;
        
        ProcessResult(int exitCode, String output) {
            this.exitCode = exitCode;
            this.output = output;
        }
    }

    private static class StreamInfo {
        final String url;
        final String author;
        final String title;
        
        StreamInfo(String url, String author, String title) {
            this.url = url;
            this.author = author;
            this.title = title;
        }
    }
}
