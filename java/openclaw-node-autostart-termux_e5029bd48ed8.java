// abstraction-provenance: {"artifact_sha256": "9051c0532f011bd29b0eea475be5ab7ad3cd11f04104c1692324579e8a395d90", "source_sha256": "dd115a5287b5db772bd4af098a6620a66b294c0e327633048101753a48a3976b", "target_language": "java"}
// openclaw-node-autostart-termux.sh — portiert nach java
// Quelle: shell, OpenClaw@gateway1:scripts/openclaw-node-autostart-termux.sh
// auch in: OpenClaw@gateway2:scripts/openclaw-node-autostart-termux.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.net.*;
import java.nio.file.*;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;

public class OpenClawNodeAutostart {

    private static final String SESSION = "openclaw-node";
    private static final String LOGFILE = System.getProperty("user.home") + "/.openclaw/node.log";
    private static final String GATEWAY = "10.10.0.1";
    private static final String PORT = "18789";

    public static void main(String[] args) {
        try {
            // Log-Verzeichnis erstellen
            Path logDir = Paths.get(System.getProperty("user.home"), ".openclaw");
            Files.createDirectories(logDir);

            // Prüfen ob Prozess bereits läuft (vereinfacht über Lock-Datei)
            Path lockFile = Paths.get(logDir.toString(), "node.lock");
            if (Files.exists(lockFile)) {
                logMessage("OpenClaw Node läuft bereits");
                System.exit(0);
            }

            // Lock-Datei erstellen
            Files.createFile(lockFile);

            // Neue Session erstellen und OpenClaw starten
            runOpenClawNode();

            logMessage("OpenClaw Node Autostart aktiviert");

            // Optional: Hinweis für interaktiven Modus
            if (System.console() != null) {
                System.out.println("OpenClaw Node Mode gestartet");
                System.out.println("Log-Datei: " + LOGFILE);
            }

        } catch (Exception e) {
            e.printStackTrace();
        }
    }

    private static void runOpenClawNode() {
        new Thread(() -> {
            try {
                while (true) {
                    logMessage("Starting OpenClaw Node Mode...");

                    // Prüfe WireGuard Verbindung
                    if (!isReachable(GATEWAY)) {
                        logMessage("FEHLER: WireGuard Gateway " + GATEWAY + " nicht erreichbar!");
                        logMessage("Warte 10 Sekunden...");
                        Thread.sleep(10000);
                        continue;
                    }

                    // OpenClaw Node Mode starten
                    ProcessBuilder pb = new ProcessBuilder("openclaw", "node", "run", "--host", GATEWAY, "--port", PORT);
                    pb.redirectErrorStream(true);
                    
                    Process process = pb.start();
                    
                    // Log-Ausgabe des Prozesses
                    BufferedReader reader = new BufferedReader(new InputStreamReader(process.getInputStream()));
                    String line;
                    while ((line = reader.readLine()) != null) {
                        logMessage(line);
                    }
                    
                    int exitCode = process.waitFor();
                    logMessage("OpenClaw beendet mit Exit-Code " + exitCode + ". Neustart in 5 Sekunden...");
                    Thread.sleep(5000);
                }
            } catch (Exception e) {
                logMessage("Fehler beim Ausführen von OpenClaw: " + e.getMessage());
            }
        }).start();
    }

    private static boolean isReachable(String host) {
        try {
            InetAddress address = InetAddress.getByName(host);
            return address.isReachable(3000); // 3 Sekunden Timeout
        } catch (Exception e) {
            return false;
        }
    }

    private static void logMessage(String message) {
        try {
            String timestamp = LocalDateTime.now().format(DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm:ss"));
            String logEntry = "[" + timestamp + "] " + message;
            
            Files.write(
                Paths.get(LOGFILE),
                (logEntry + System.lineSeparator()).getBytes(),
                StandardOpenOption.CREATE,
                StandardOpenOption.APPEND
            );
            
            System.out.println(logEntry);
        } catch (IOException e) {
            System.err.println("Fehler beim Schreiben ins Log: " + e.getMessage());
        }
    }
}
