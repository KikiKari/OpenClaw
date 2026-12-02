// abstraction-provenance: {"artifact_sha256": "c6a0dee443d3951d5c46a5ea167a7c7b28f7e0d79632c601684b53f13fb05b41", "source_sha256": "0ddf6eb5c981851b5be274e42b67906239d67dd8aa2d938e70eea7372f07c614", "target_language": "java"}
// cluster-ops.sh — portiert nach java
// Quelle: shell, OpenClaw@main:examples/cluster-ops.sh
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.net.*;
import java.nio.charset.StandardCharsets;
import java.util.*;
import java.util.concurrent.*;

public class ClusterOps {

    private static final String[] NODES = System.getenv("OPENCLAW_NODES") != null ?
            System.getenv("OPENCLAW_NODES").split("\\s+") :
            new String[]{"localhost:8080", "localhost:8081"};
    private static final int TIMEOUT = 5000;

    public static void main(String[] args) {
        String command = args.length > 0 ? args[0] : "health";
        
        try {
            switch (command) {
                case "health":
                    health();
                    break;
                case "restart":
                    restart();
                    break;
                case "logs":
                    String node = args.length > 1 ? args[1] : NODES[0];
                    logs(node);
                    break;
                default:
                    usage();
            }
        } catch (Exception e) {
            System.err.println("Error: " + e.getMessage());
            System.exit(1);
        }
    }

    private static void usage() {
        System.err.println("Usage: ClusterOps [health|restart|logs]");
        System.exit(1);
    }

    private static void health() throws Exception {
        int ok = 0, fail = 0;
        
        for (String node : NODES) {
            try {
                URL url = new URL("http://" + node + "/health");
                HttpURLConnection conn = (HttpURLConnection) url.openConnection();
                conn.setRequestMethod("GET");
                conn.setConnectTimeout(TIMEOUT);
                conn.setReadTimeout(TIMEOUT);
                
                int responseCode = conn.getResponseCode();
                if (responseCode >= 200 && responseCode < 300) {
                    System.out.println("  OK    " + node);
                    ok++;
                } else {
                    System.out.println("  FAIL  " + node);
                    fail++;
                }
            } catch (Exception e) {
                System.out.println("  FAIL  " + node);
                fail++;
            }
        }
        
        System.out.println("--- " + ok + " OK / " + fail + " FAIL");
        if (fail != 0) {
            System.exit(1);
        }
    }

    private static void restart() throws Exception {
        for (String node : NODES) {
            System.out.println("Restarting " + node + "...");
            try {
                URL url = new URL("http://" + node + "/admin/restart");
                HttpURLConnection conn = (HttpURLConnection) url.openConnection();
                conn.setRequestMethod("POST");
                conn.setConnectTimeout(TIMEOUT);
                conn.setReadTimeout(TIMEOUT);
                
                int responseCode = conn.getResponseCode();
                if (!(responseCode >= 200 && responseCode < 300)) {
                    System.out.println("  WARNING: " + node + " did not respond");
                }
            } catch (Exception e) {
                System.out.println("  WARNING: " + node + " did not respond");
            }
        }
    }

    private static void logs(String node) throws Exception {
        System.out.println("Streaming logs from " + node + " (Ctrl+C to stop)...");
        
        URL url = new URL("http://" + node + "/logs/stream");
        HttpURLConnection conn = (HttpURLConnection) url.openConnection();
        conn.setRequestMethod("GET");
        conn.setConnectTimeout(TIMEOUT);
        
        try (BufferedReader reader = new BufferedReader(
                new InputStreamReader(conn.getInputStream(), StandardCharsets.UTF_8))) {
            String line;
            while ((line = reader.readLine()) != null) {
                System.out.println(line);
            }
        }
    }
}
