// abstraction-provenance: {"artifact_sha256": "f1167dc2a97d278294210ec04580cf873dc4a3bcaeacabe652d3161e58820ffe", "source_sha256": "51f5b34ff6f398ed9eaabc321590a420a098ce02aa3fd8372b46d7bad8523c19", "target_language": "java"}
// check-nodes.ps1 — portiert nach java
// Quelle: powershell, OpenClaw@main:examples/check-nodes.ps1
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.time.Duration;
import java.util.Arrays;
import java.util.List;

public class CheckNodes {
    
    public static void main(String[] args) {
        // Standardwerte für Nodes und Timeout
        List<String> nodes = Arrays.asList("http://localhost:8080", "http://localhost:8081");
        int timeoutSeconds = 5;
        
        // Überschreiben der Standardwerte, falls Argumente übergeben wurden
        if (args.length > 0) {
            if (args.length % 2 != 0) {
                System.out.println("Ungültige Anzahl an Argumenten. Bitte geben Sie Knoten-URLs paarweise an.");
                return;
            }
            
            nodes = Arrays.asList(Arrays.copyOfRange(args, 0, args.length - 1));
            try {
                timeoutSeconds = Integer.parseInt(args[args.length - 1]);
            } catch (NumberFormatException e) {
                System.out.println("Letztes Argument muss eine Zahl sein (Timeout in Sekunden).");
                return;
            }
        }
        
        HttpClient client = HttpClient.newBuilder()
                .connectTimeout(Duration.ofSeconds(timeoutSeconds))
                .build();
        
        for (String node : nodes) {
            try {
                HttpRequest request = HttpRequest.newBuilder()
                        .uri(URI.create(node + "/health"))
                        .timeout(Duration.ofSeconds(timeoutSeconds))
                        .build();
                
                HttpResponse<String> response = client.send(request, HttpResponse.BodyHandlers.ofString());
                System.out.println("OK   " + node + " -> " + response.statusCode());
            } catch (Exception e) {
                System.out.println("FAIL " + node + " -> " + e.getMessage());
            }
        }
    }
}
