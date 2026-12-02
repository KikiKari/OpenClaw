// abstraction-provenance: {"artifact_sha256": "a9c97e7f8d7d4e8ea551abe653b4c28d1dcf29797b0038b75dbccb6a16b2b4d8", "source_sha256": "f7457ec6452a4969ad6708091f75664b03dee50579a9e0760734e91cbf81285d", "target_language": "java"}
// client.py — portiert nach java
// Quelle: python, OpenClaw@main:openclaw/client.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.time.Duration;
import java.util.Map;
import com.fasterxml.jackson.databind.ObjectMapper;

/**
 * HTTP client for a single OpenClaw gateway node.
 */
public class GatewayClient {
    private final String url;
    private final int timeout;
    private final HttpClient httpClient;
    private final ObjectMapper objectMapper;

    public GatewayClient(String url, int timeout) {
        this.url = url.replaceAll("/$", ""); // Entferne abschließende Schrägstriche
        this.timeout = timeout;
        this.httpClient = HttpClient.newBuilder()
                .connectTimeout(Duration.ofSeconds(timeout))
                .build();
        this.objectMapper = new ObjectMapper();
    }

    public GatewayClient(String url) {
        this(url, 5);
    }

    public Map<String, Object> health() throws Exception {
        HttpRequest request = HttpRequest.newBuilder()
                .uri(URI.create(this.url + "/health"))
                .timeout(Duration.ofSeconds(this.timeout))
                .build();

        HttpResponse<String> response = this.httpClient.send(request, HttpResponse.BodyHandlers.ofString());
        return this.objectMapper.readValue(response.body(), Map.class);
    }

    public Map<String, Object> send(Map<String, Object> payload, String endpoint) throws Exception {
        String jsonData = this.objectMapper.writeValueAsString(payload);
        
        HttpRequest request = HttpRequest.newBuilder()
                .uri(URI.create(this.url + endpoint))
                .timeout(Duration.ofSeconds(this.timeout))
                .header("Content-Type", "application/json")
                .POST(HttpRequest.BodyPublishers.ofString(jsonData))
                .build();

        HttpResponse<String> response = this.httpClient.send(request, HttpResponse.BodyHandlers.ofString());
        return this.objectMapper.readValue(response.body(), Map.class);
    }

    // Überladene Methode ohne expliziten Endpoint-Parameter
    public Map<String, Object> send(Map<String, Object> payload) throws Exception {
        return send(payload, "/api/agent");
    }
}
