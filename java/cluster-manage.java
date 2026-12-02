// abstraction-provenance: {"artifact_sha256": "1cff72911e417ad404372ea4cff1e3811083e780c516702a0c454445e8b65d84", "source_sha256": "114fbf96a97520dcaaa500856f24e0a322ef5d74f968eb5c209a1df6a3b39a06", "target_language": "java"}
// cluster-manage.ps1 — portiert nach java
// Quelle: powershell, OpenClaw@main:examples/cluster-manage.ps1
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.time.Duration;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.CompletableFuture;
import java.util.stream.Collectors;

public class ClusterManage {

    // Enum für mögliche Aktionen
    enum Action {
        Health, Restart, Logs, Status
    }

    private static final HttpClient client = HttpClient.newHttpClient();
    private static int timeoutSec = 5;

    public static void main(String[] args) {
        // Standardwerte
        Action action = Action.Health;
        List<String> nodes = List.of("http://localhost:8080", "http://localhost:8081");

        // Argumente parsen (vereinfachte Implementierung)
        // In einer echten Anwendung sollte ein CLI-Framework wie picocli verwendet werden
        for (int i = 0; i < args.length; i++) {
            switch (args[i]) {
                case "-action":
                    action = Action.valueOf(args[++i]);
                    break;
                case "-nodes":
                    String[] nodeArray = args[++i].split(",");
                    nodes = List.of(nodeArray);
                    break;
                case "-timeoutSec":
                    timeoutSec = Integer.parseInt(args[++i]);
                    break;
            }
        }

        switch (action) {
            case Health -> healthCheck(nodes);
            case Restart -> restartNodes(nodes);
            case Status -> showStatus(nodes);
            default -> System.out.println("Aktion nicht implementiert: " + action);
        }
    }

    static class NodeResponse {
        boolean success;
        int statusCode;
        String body;
        String error;

        NodeResponse(boolean success, int statusCode, String body, String error) {
            this.success = success;
            this.statusCode = statusCode;
            this.body = body;
            this.error = error;
        }
    }

    private static NodeResponse invokeNodeRequest(String uri, String method) {
        try {
            HttpRequest request = HttpRequest.newBuilder()
                    .uri(URI.create(uri))
                    .timeout(Duration.ofSeconds(timeoutSec))
                    .method(method, HttpRequest.BodyPublishers.noBody())
                    .build();

            HttpResponse<String> response = client.send(request, HttpResponse.BodyHandlers.ofString());
            return new NodeResponse(true, response.statusCode(), response.body(), null);
        } catch (Exception e) {
            return new NodeResponse(false, 0, null, e.getMessage());
        }
    }

    private static void healthCheck(List<String> nodes) {
        List<NodeResult> results = nodes.parallelStream()
                .map(node -> {
                    NodeResponse r = invokeNodeRequest(node + "/health", "GET");
                    String status = r.success ? "OK" : "FAIL";
                    return new NodeResult(node, status, r.statusCode);
                })
                .collect(Collectors.toList());

        // Ergebnisse ausgeben (ähnlich wie Format-Table)
        System.out.printf("%-20s %-10s %-10s%n", "Node", "Status", "Code");
        System.out.println("----------------------------------------");
        for (NodeResult result : results) {
            System.out.printf("%-20s %-10s %-10s%n", result.node, result.status, result.code);
        }

        long failed = results.stream().filter(r -> r.status.equals("FAIL")).count();
        if (failed > 0) {
            System.err.println(failed + " node(s) unreachable");
            System.exit(1);
        }
    }

    private static void restartNodes(List<String> nodes) {
        nodes.forEach(node -> {
            System.out.println("Restarting " + node + "...");
            NodeResponse r = invokeNodeRequest(node + "/admin/restart", "POST");
            if (r.success) {
                System.out.println("  OK");
            } else {
                System.out.println("  WARN: " + r.error);
            }
        });
    }

    private static void showStatus(List<String> nodes) {
        nodes.forEach(node -> {
            NodeResponse r = invokeNodeRequest(node + "/status", "GET");
            String output = r.success ? r.body : r.error;
            System.out.println(node + ": " + output);
        });
    }

    static class NodeResult {
        String node;
        String status;
        int code;

        NodeResult(String node, String status, int code) {
            this.node = node;
            this.status = status;
            this.code = code;
        }
    }
}
