// abstraction-provenance: {"artifact_sha256": "605512fe793dc167dd8b1af7b5d531659ca4a5166d8559aa99c704ef5ea878be", "source_sha256": "4014e0481a6bcdf0b187f24f14803d9cc8965cd80dd501cbf5b9be069c10712a", "target_language": "java"}
// cluster-status.rb — portiert nach java
// Quelle: ruby, OpenClaw@main:examples/cluster-status.rb
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

import java.net.HttpURLConnection;
import java.net.URL;
import java.io.BufferedReader;
import java.io.InputStreamReader;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.List;
import java.util.ArrayList;
import java.util.Arrays;

public class ClusterStatus {

    private static final String NODES_ENV = System.getenv("OPENCLAW_NODES");
    private static final String[] NODES = (NODES_ENV != null ? NODES_ENV : "localhost:8080,localhost:8081").split(",");

    public static void main(String[] args) {
        ExecutorService executor = Executors.newFixedThreadPool(NODES.length);
        List<CompletableFuture<Void>> futures = new ArrayList<>();

        for (String node : NODES) {
            CompletableFuture<Void> future = CompletableFuture.runAsync(() -> checkNode(node), executor);
            futures.add(future);
        }

        CompletableFuture.allOf(futures.toArray(new CompletableFuture[0])).join();
        executor.shutdown();
    }

    static class NodeResult {
        String node;
        int status;
        boolean ok;
        String error;

        NodeResult(String node, int status, boolean ok) {
            this.node = node;
            this.status = status;
            this.ok = ok;
        }

        NodeResult(String node, String error) {
            this.node = node;
            this.error = error;
            this.status = 0;
            this.ok = false;
        }
    }

    private static void checkNode(String nodeAddress) {
        try {
            String[] parts = nodeAddress.split(":");
            String host = parts[0];
            String portStr = parts.length > 1 ? parts[1] : "8080";
            int port = Integer.parseInt(portStr);

            URL url = new URL("http://" + host + ":" + port + "/health");
            HttpURLConnection connection = (HttpURLConnection) url.openConnection();
            connection.setConnectTimeout(3000);
            connection.setReadTimeout(3000);
            connection.setRequestMethod("GET");

            int statusCode = connection.getResponseCode();
            boolean isOk = statusCode == 200;

            NodeResult result = new NodeResult(host + ":" + port, statusCode, isOk);
            printResult(result);
        } catch (Exception e) {
            NodeResult result = new NodeResult(nodeAddress, e.getMessage());
            printResult(result);
        }
    }

    private static void printResult(NodeResult result) {
        String statusSymbol = result.ok ? "✓" : "✗";
        System.out.println(statusSymbol + " " + result.node + " — " + result.status);
    }
}
