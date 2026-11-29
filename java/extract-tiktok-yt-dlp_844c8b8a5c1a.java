// abstraction-provenance: {"artifact_sha256": "5ccbc4e30b42e993d2cfd662274c7104aec6e6f73bdfd3e6d594bf437c1ff06a", "source_sha256": "b00f64d55d344bbcc351ae7ade12137f0d9293b556aa0881ede43bef5bcb778b", "target_language": "java"}
// extract-tiktok-yt-dlp.sh — portiert nach java
// Quelle: shell, OpenClaw@gateway2:skills/tiktok-live-mon/scripts/extraction-methods/extract-tiktok-yt-dlp.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.nio.file.*;
import java.time.*;
import java.time.format.DateTimeFormatter;
import java.util.*;
import java.util.regex.Pattern;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.node.ObjectNode;

public class ExtractTikTokYTDLP {
    private static final ObjectMapper objectMapper = new ObjectMapper();
    
    public static void main(String[] args) {
        if (args.length < 1) {
            System.err.println("Username required");
            System.exit(64);
            return;
        }
        
        String username = args[0].startsWith("@") ? args[0].substring(1) : args[0];
        String format = args.length > 1 ? args[1] : "best";
        String jsonFlag = args.length > 2 ? args[2] : "";
        String timestamp = ZonedDateTime.now(ZoneOffset.UTC).format(DateTimeFormatter.ISO_INSTANT).replace("+00:00", "Z");
        
        try {
            Path tmpDir = Files.createTempDirectory("tiktok-yt-dlp-");
            Runtime.getRuntime().addShutdownHook(new Thread(() -> {
                try {
                    deleteRecursively(tmpDir);
                } catch (IOException e) {
                    // Ignorieren
                }
            }));
            
            Path stdoutFile = tmpDir.resolve("stdout.json");
            Path stderrFile = tmpDir.resolve("stderr.log");
            
            validateUsername(username);
            validateFormat(format);
            
            if (isHostOverloaded()) {
                emitJson(false, "yt-dlp", username, "", format, "host overloaded", timestamp, "overloaded");
                System.exit(75);
                return;
            }
            
            if (!isCommandAvailable("yt-dlp")) {
                emitJson(false, "yt-dlp", username, "", format, "yt-dlp not installed", timestamp, "dependency_missing");
                System.exit(2);
                return;
            }
            
            String liveUrl = "https://www.tiktok.com/@" + username + "/live";
            int exitCode = executeYTDLPLive(liveUrl, format, stdoutFile, stderrFile);
            
            if (exitCode != 0) {
                String status, errorContent;
                int code;
                
                try {
                    String stderrContent = Files.readString(stderrFile);
                    if (Pattern.compile("not currently live|No live cdn found|not available|private video", Pattern.CASE_INSENSITIVE)
                            .matcher(stderrContent).find()) {
                        status = "offline";
                        code = 1;
                    } else {
                        status = "technical_error";
                        code = 2;
                    }
                    errorContent = stderrContent.length() > 1000 ? stderrContent.substring(0, 1000) : stderrContent;
                } catch (IOException e) {
                    errorContent = "Could not read error log";
                    status = "technical_error";
                    code = 2;
                }
                
                emitJson(false, "yt-dlp", username, "", format, errorContent, timestamp, status);
                System.exit(code);
                return;
            }
            
            String url = extractVideoUrl(stdoutFile);
            if (url == null || url.isEmpty()) {
                emitJson(false, "yt-dlp", username, "", format, "could not extract HTTPS video URL", timestamp, "offline");
                System.exit(1);
                return;
            }
            
            if ("--json".equals(jsonFlag)) {
                emitJson(true, "yt-dlp", username, url, format, "", timestamp, "live");
            } else {
                System.out.println(url);
            }
            
        } catch (Exception e) {
            System.err.println("Unexpected error: " + e.getMessage());
            System.exit(2);
        }
    }
    
    private static void validateUsername(String username) {
        if (!username.matches("^[A-Za-z0-9._]{1,24}$")) {
            System.err.println("Invalid TikTok username");
            System.exit(64);
        }
    }
    
    private static void validateFormat(String format) {
        Set<String> validFormats = new HashSet<>(Arrays.asList(
            "hls-origin/hls-pull/hls-uhd_60/hls-hd_60/hls-hd/hls-sd/hls-ld/flv-origin/flv-hd/flv-ld",
            "hls-uhd_60/hls-hd_60/hls-hd/hls-sd/hls-ld/flv-hd/flv-ld",
            "hls-hd_60/hls-hd/hls-sd/hls-ld/flv-hd/flv-ld",
            "hls-hd/hls-sd/hls-ld/flv-hd/flv-sd/flv-ld",
            "hls-sd/hls-ld/flv-sd/flv-ld",
            "hls-ld/flv-ld",
            "hls-origin/hls-hd/hls-sd/hls-ld/hls-pull/flv-origin/flv-hd/flv-ld"
        ));
        
        if (!validFormats.contains(format)) {
            System.err.println("Invalid yt-dlp format");
            System.exit(64);
        }
    }
    
    private static boolean isHostOverloaded() throws IOException, InterruptedException {
        double loadPerCpu = getLoadPerCPU();
        String maxLoadStr = System.getenv("TIKTOK_MAX_LOAD_PER_CPU");
        double maxLoad = maxLoadStr != null ? Double.parseDouble(maxLoadStr) : 1.5;
        return loadPerCpu > maxLoad;
    }
    
    private static double getLoadPerCPU() throws IOException, InterruptedException {
        Process process = Runtime.getRuntime().exec(new String[]{"python3", "-c", 
            "import os; print(os.getloadavg()[0] / max(1, os.cpu_count() or 1))"});
        BufferedReader reader = new BufferedReader(new InputStreamReader(process.getInputStream()));
        String line = reader.readLine();
        process.waitFor();
        return Double.parseDouble(line.trim());
    }
    
    private static boolean isCommandAvailable(String command) {
        try {
            Process process = Runtime.getRuntime().exec(new String[]{"which", command});
            return process.waitFor() == 0;
        } catch (Exception e) {
            return false;
        }
    }
    
    private static int executeYTDLPLive(String liveUrl, String format, Path stdoutFile, Path stderrFile) 
            throws IOException, InterruptedException {
        ProcessBuilder pb = new ProcessBuilder("yt-dlp", "--no-warnings", "--dump-single-json", 
            "--skip-download", "--format", format, liveUrl);
        pb.redirectOutput(stdoutFile.toFile());
        pb.redirectError(stderrFile.toFile());
        Process process = pb.start();
        return process.waitFor();
    }
    
    private static String extractVideoUrl(Path jsonFile) throws IOException {
        try {
            String content = Files.readString(jsonFile);
            Map<String, Object> data = objectMapper.readValue(content, Map.class);
            List<String> candidates = new ArrayList<>();
            
            if (data.containsKey("url") && data.get("url") instanceof String) {
                candidates.add((String) data.get("url"));
            }
            
            if (data.containsKey("formats") && data.get("formats") instanceof List) {
                for (Object item : (List<?>) data.get("formats")) {
                    if (item instanceof Map) {
                        Map<?, ?> itemMap = (Map<?, ?>) item;
                        if (itemMap.containsKey("url") && itemMap.get("url") instanceof String) {
                            candidates.add((String) itemMap.get("url"));
                        }
                    }
                }
            }
            
            for (String value : candidates) {
                String lowerValue = value.toLowerCase();
                if (value.startsWith("https://") && (lowerValue.contains(".m3u8") || lowerValue.contains(".flv")) 
                        && !lowerValue.contains("only_audio=1")) {
                    return value;
                }
            }
        } catch (Exception e) {
            // Ignorieren und null zurückgeben
        }
        return null;
    }
    
    private static void emitJson(boolean success, String method, String username, String url, 
                               String format, String error, String timestamp, String status) {
        try {
            ObjectNode node = objectMapper.createObjectNode();
            node.put("success", success);
            if (method != null && !method.isEmpty()) node.put("method", method);
            if (username != null && !username.isEmpty()) node.put("username", username);
            if (url != null && !url.isEmpty()) node.put("url", url);
            if (format != null && !format.isEmpty()) node.put("format", format);
            if (error != null && !error.isEmpty()) node.put("error", error);
            if (timestamp != null && !timestamp.isEmpty()) node.put("timestamp", timestamp);
            if (status != null && !status.isEmpty()) node.put("status", status);
            
            System.err.println(objectMapper.writeValueAsString(node));
        } catch (Exception e) {
            System.err.println("{\"error\":\"Failed to create JSON\"}");
        }
    }
    
    private static void deleteRecursively(Path path) throws IOException {
        if (Files.exists(path)) {
            if (Files.isDirectory(path)) {
                Files.list(path).forEach(child -> {
                    try {
                        deleteRecursively(child);
                    } catch (IOException e) {
                        // Ignorieren
                    }
                });
            }
            Files.delete(path);
        }
    }
}
