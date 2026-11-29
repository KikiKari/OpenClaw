// abstraction-provenance: {"artifact_sha256": "b30c483b43266197dfde521373d6f7a7cef9fb9c8b1189446800deb6518246bb", "source_sha256": "d5eb18db536b690023fd61c3dfa4d99f899ec602247f48fb044c53baebb78556", "target_language": "java"}
// serve_compare_transfer.sh — portiert nach java
// Quelle: shell, OpenClaw@gateway1:scripts/serve_compare_transfer.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.net.*;
import java.nio.file.*;
import java.util.*;
import java.util.stream.*;

public class ServeCompareTransfer {
    private static final String COMPARE_DIR = "/home/openclaw/.openclaw/workspace/vscode/compare";
    private static final String TRANSFER_DIR = "/home/openclaw/.openclaw/workspace/vscode/compare/transfer";
    private static final String HOST_IP = "152.53.145.65";
    private static final int PORT = 80;

    public static void main(String[] args) {
        Path comparePath = Paths.get(COMPARE_DIR);
        if (!Files.exists(comparePath) || !Files.isDirectory(comparePath)) {
            System.err.println("Verzeichnis " + COMPARE_DIR + " existiert nicht.");
            System.exit(1);
        }

        try {
            List<Path> files = Files.list(comparePath)
                    .filter(Files::isRegularFile)
                    .sorted()
                    .collect(Collectors.toList());

            if (files.isEmpty()) {
                System.out.println("Keine Dateien in " + COMPARE_DIR + " gefunden.");
                System.exit(1);
            }

            System.out.println();
            System.out.println("Bereitgestellte Dateien aus " + COMPARE_DIR + ":");
            for (Path file : files) {
                System.out.println("- " + file.getFileName());
            }

            System.out.println();
            System.out.println("Copy/Paste auf anderem Gateway (Download nach " + TRANSFER_DIR + "):");
            for (Path file : files) {
                String filename = file.getFileName().toString();
                System.out.println("curl -fL --retry 3 --connect-timeout 10 -o " + TRANSFER_DIR + "/" + filename +
                        " http://" + HOST_IP + ":" + PORT + "/" + filename);
            }

            System.out.println();
            System.out.println("Server auf Port " + PORT + " aktiv. Beenden mit STRG+C.");
            System.out.println();

            HttpServer server = HttpServer.create(new InetSocketAddress("0.0.0.0", PORT), 0);
            server.createContext("/", new FileHandler(comparePath));
            server.setExecutor(null);
            server.start();

            // Warten bis zum Beenden (STRG+C)
            Runtime.getRuntime().addShutdownHook(new Thread(() -> {
                System.out.println("\nServer wird beendet.");
                server.stop(1);
            }));

            // Blockieren bis zum Beenden
            Thread.currentThread().join();

        } catch (IOException | InterruptedException e) {
            e.printStackTrace();
            System.exit(1);
        }
    }

    static class FileHandler implements HttpHandler {
        private final Path rootDir;

        FileHandler(Path rootDir) {
            this.rootDir = rootDir;
        }

        @Override
        public void handle(HttpExchange exchange) throws IOException {
            String path = exchange.getRequestURI().getPath();
            Path requestedFile = rootDir.resolve(path.substring(1)).normalize();

            // Sicherheitscheck: Nur Dateien innerhalb des compare-Verzeichnisses erlauben
            if (!requestedFile.startsWith(rootDir)) {
                exchange.sendResponseHeaders(403, 0);
                exchange.close();
                return;
            }

            if (Files.exists(requestedFile) && Files.isRegularFile(requestedFile)) {
                exchange.sendResponseHeaders(200, Files.size(requestedFile));
                try (OutputStream os = exchange.getResponseBody();
                     InputStream is = Files.newInputStream(requestedFile)) {
                    is.transferTo(os);
                }
            } else {
                exchange.sendResponseHeaders(404, 0);
            }
            exchange.close();
        }
    }
}
