// abstraction-provenance: {"artifact_sha256": "e6d174800da68651ee1c5250c7a4bace933759583898e7a80b00d15fb38f39ca", "source_sha256": "f834c7f0b77fc283e7f0d2ec1c386facc1ecd917d407a7c24c6700b9276355e3", "target_language": "java"}
// check-now.js — portiert nach java
// Quelle: javascript, OpenClaw@gateway2:tiktok-live-app/check-now.js
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

// LEGACY PROTOTYPE: retained for history only.
// Use tiktok-monitor/tiktok_dispatch.py for operational checks.

import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.net.URI;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import com.google.gson.JsonObject;
import com.google.gson.JsonParser;

public class CheckNow {
    
    private static final HttpClient client = HttpClient.newHttpClient();
    
    public static void main(String[] args) {
        String username = args.length > 0 ? args[0] : "example_creator";
        getStreamUrl(username);
    }
    
    private static void getStreamUrl(String username) {
        try {
            // Create request to TikTok live endpoint
            HttpRequest request = HttpRequest.newBuilder()
                .uri(URI.create("https://www.tiktok.com/api/live/detail/?aid=1988&roomID=" + username))
                .header("User-Agent", "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36")
                .GET()
                .build();
            
            HttpResponse<String> response = client.send(request, HttpResponse.BodyHandlers.ofString());
            JsonObject data = JsonParser.parseString(response.body()).getAsJsonObject();
            
            if (data.has("LiveRoomInfo")) {
                JsonObject liveRoomInfo = data.getAsJsonObject("LiveRoomInfo");
                boolean isLive = liveRoomInfo.get("status").getAsInt() == 2;
                
                if (isLive && liveRoomInfo.has("stream_url")) {
                    JsonObject streamUrls = liveRoomInfo.getAsJsonObject("stream_url");
                    
                    String flvUrl = streamUrls.has("flv_pull_url") ? 
                        streamUrls.getAsJsonObject("flv_pull_url").toString() : "NOT_FOUND";
                    String hlsUrl = streamUrls.has("hls_pull_url") ? 
                        streamUrls.getAsJsonObject("hls_pull_url").toString() : "NOT_FOUND";
                    String rtmpUrl = "NOT_FOUND"; // RTMP not typically provided in public API
                    
                    System.out.println("FLV_URL: " + extractUrl(flvUrl));
                    System.out.println("HLS_URL: " + extractUrl(hlsUrl));
                    System.out.println("RTMP_URL: " + rtmpUrl);
                } else {
                    System.out.println("OFFLINE");
                }
            } else {
                System.out.println("OFFLINE");
            }
        } catch (Exception e) {
            System.out.println("ERROR: " + e.getMessage());
        }
        System.exit(0);
    }
    
    private static String extractUrl(String json) {
        // Simple extraction of URL from JSON string
        Pattern pattern = Pattern.compile("\"([^\\\"]+)\":\"([^\"]+)\"");
        Matcher matcher = pattern.matcher(json);
        if (matcher.find()) {
            return matcher.group(2);
        }
        return "NOT_FOUND";
    }
}
