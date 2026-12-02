// abstraction-provenance: {"artifact_sha256": "13f62f1ba799914ab985089fcdc65153466ef2d01d585c732f5d68e9ea9e7837", "source_sha256": "bdd08cb7cb317990edf3c4e23730ea74210ea701ec4672659edbcc854c321666", "target_language": "java"}
// check-live.js — portiert nach java
// Quelle: javascript, OpenClaw@gateway2:tiktok-live-app/check-live.js
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

// LEGACY PROTOTYPE: retained for history only.
// Use tiktok-monitor/tiktok_dispatch.py for operational checks.

import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

public class CheckLive {

    private static final String USERNAME = System.getProperty("user.name", "example_creator");
    
    public static void main(String[] args) {
        String username = args.length > 0 ? args[0] : USERNAME;
        
        try {
            checkLiveStatus(username);
        } catch (Exception e) {
            System.err.println("Fehler beim Prüfen des Status: " + e.getMessage());
            System.exit(1);
        }
    }
    
    private static void checkLiveStatus(String username) throws Exception {
        HttpClient client = HttpClient.newHttpClient();
        
        // TikTok Webseite aufrufen um Live-Status zu prüfen
        HttpRequest request = HttpRequest.newBuilder()
                .uri(URI.create("https://www.tiktok.com/@" + username))
                .header("User-Agent", "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36")
                .build();
                
        HttpResponse<String> response = client.send(request, HttpResponse.BodyHandlers.ofString());
        
        String html = response.body();
        
        // Suche nach Indikatoren für einen Live-Stream
        boolean isLive = html.contains("\"liveRoom\"") || 
                         html.contains("isLive\":true") ||
                         html.contains("liveStream") ||
                         html.contains("going_live");
                         
        if (isLive) {
            System.out.println("✅ @" + username + " IST LIVE!");
            
            // Stream ID aus dem HTML extrahieren (vereinfacht)
            String roomId = extractRoomId(html);
            if (roomId != null) {
                System.out.println("Stream ID: " + roomId);
            }
            
            // Zuschauerzahl versuchen zu extrahieren
            String viewerCount = extractViewerCount(html);
            System.out.println("Zuschauer: " + (viewerCount != null ? viewerCount : "unbekannt"));
            
            DateTimeFormatter formatter = DateTimeFormatter.ofPattern("dd.MM.yyyy, HH:mm:ss");
            System.out.println("Startzeit: " + LocalDateTime.now().format(formatter));
            
        } else {
            System.out.println("❌ @" + username + " ist NICHT live.");
        }
        
        System.exit(0);
    }
    
    private static String extractRoomId(String html) {
        // Vereinfachte Extraktion der Room ID
        Pattern pattern = Pattern.compile("\"roomId\":(\\d+)");
        Matcher matcher = pattern.matcher(html);
        if (matcher.find()) {
            return matcher.group(1);
        }
        return null;
    }
    
    private static String extractViewerCount(String html) {
        // Vereinfachte Extraktion der Zuschauerzahl
        Pattern pattern = Pattern.compile("\"userCount\":(\\d+)");
        Matcher matcher = pattern.matcher(html);
        if (matcher.find()) {
            return matcher.group(1);
        }
        return null;
    }
}
