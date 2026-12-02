// abstraction-provenance: {"artifact_sha256": "2b6dff978ea5d047f2242111b50b3c1d916adfb1da780fa11237a39e64d02282", "source_sha256": "d273395243fc246e0a80abc9279dec1092f823c3ce3d8e63970024565a7391a2", "target_language": "java"}
// cluster.py — portiert nach java
// Quelle: python, OpenClaw@main:openclaw/cluster.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.Callable;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;

/**
 * Manages a pool of OpenClaw gateway nodes.
 */
public class ClusterManager {
    private final List<GatewayClient> nodes;

    public ClusterManager(List<String> nodeUrls) {
        this.nodes = new ArrayList<>();
        for (String url : nodeUrls) {
            this.nodes.add(new GatewayClient(url));
        }
    }

    public List<java.util.Map<String, Object>> healthCheck() {
        ExecutorService executor = Executors.newCachedThreadPool();
        List<Callable<java.util.Map<String, Object>>> tasks = new ArrayList<>();
        
        for (GatewayClient client : nodes) {
            tasks.add(() -> check(client));
        }
        
        try {
            List<Future<java.util.Map<String, Object>>> futures = executor.invokeAll(tasks);
            List<java.util.Map<String, Object>> results = new ArrayList<>();
            for (Future<java.util.Map<String, Object>> future : futures) {
                results.add(future.get());
            }
            executor.shutdown();
            return results;
        } catch (Exception e) {
            throw new RuntimeException(e);
        }
    }

    private java.util.Map<String, Object> check(GatewayClient client) {
        java.util.Map<String, Object> result = new java.util.HashMap<>();
        result.put("url", client.getUrl());
        try {
            client.health();
            result.put("status", "ok");
        } catch (Exception exc) {
            result.put("status", "error");
            result.put("error", exc.getMessage());
        }
        return result;
    }

    public List<java.util.Map<String, Object>> broadcast(java.util.Map<String, Object> payload) {
        List<java.util.Map<String, Object>> results = new ArrayList<>();
        for (GatewayClient node : nodes) {
            results.add(node.send(payload));
        }
        return results;
    }
}
