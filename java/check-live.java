// abstraction-provenance: {"artifact_sha256": "9f546a2c3107de15409c5b2ebb9bb0881ce4f94b31f93a35087cebee82228334", "source_sha256": "c359490b2e3dc4b36d5ecbf94f7303d0eb3cb5cf5531b040dbb34c26499aa85d", "target_language": "java"}
// check-live.js — portiert nach java
// Quelle: javascript, OpenClaw@gateway1:tiktok-live-app/check-live.js
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;
import java.util.regex.Pattern;

/**
 * @deprecated Legacy API probe. Not a canonical Live-status signal.
 * See /home/openclaw/.openclaw/workspace/TIKTOK-CURRENT.md.
 */
public class CheckLive {
    private static final String BASE_URL = "https://www.tiktok.com/api/live/detail/?";
    
    public static void main(String[] args) {
        String username = args.length > 0 ? args[0].replaceAll("^@+", "") : "example_creator";
        
        try {
            checkLiveStatus(username);
        } catch (Exception e) {
            System.err.println("Fehler beim Prüfen des Status: " + e.getMessage());
            System.exit(1);
        }
    }
    
    private static void checkLiveStatus(String username) throws Exception {
        HttpClient client = HttpClient.newHttpClient();
        String url = BASE_URL + "aid=1988&live_id=&room_id=&sec_user_id=&user_unique_id=" + username;
        
        HttpRequest request = HttpRequest.newBuilder()
                .uri(URI.create(url))
                .header("User-Agent", "Mozilla/5.0")
                .build();
                
        HttpResponse<String> response = client.send(request, HttpResponse.BodyHandlers.ofString());
        
        // Simple parsing - in reality you would use a JSON library like Jackson or Gson
        String responseBody = response.body();
        
        boolean isLive = responseBody.contains("\"status\":4") || responseBody.contains("\"living_room_attrs\"");
        boolean hasRoomInfo = responseBody.contains("\"room_id\"");
        
        if (isLive && hasRoomInfo) {
            System.out.println("✅ @" + username + " IST LIVE!");
            
            // Extract room ID (simple string parsing)
            String roomId = extractValue(responseBody, "\"room_id\":\"([^\"]+)\"");
            System.out.println("Stream ID: " + (roomId != null ? roomId : "unknown"));
            
            // Extract viewer count
            String viewerCount = extractValue(responseBody, "\"user_count\":(\\d+)");
            System.out.println("Zuschauer: " + (viewerCount != null ? viewerCount : "unbekannt"));
            
            LocalDateTime now = LocalDateTime.now();
            DateTimeFormatter formatter = DateTimeFormatter.ofPattern("dd.MM.yyyy, HH:mm:ss");
            System.out.println("Startzeit: " + now.format(formatter));
        } else {
            System.out.println("❌ @" + username + " ist NICHT live.");
        }
        
        System.exit(0);
    }
    
    private static String extractValue(String json, String regex) {
        var pattern = Pattern.compile(regex);
        var matcher = pattern.matcher(json);
        if (matcher.find()) {
            return matcher.group(1);
        }
        return null;
    }
}
