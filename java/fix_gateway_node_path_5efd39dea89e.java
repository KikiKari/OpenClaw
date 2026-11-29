// abstraction-provenance: {"artifact_sha256": "e86a4d357ad98b73c3270d3bbccc0b7b5c5200d27042e5a5b4169dd203796344", "source_sha256": "04518825207cd6ef771c2d840daf0a025f3144f4e384f1d13b46e016570f59df", "target_language": "java"}
// fix_gateway_node_path.sh — portiert nach java
// Quelle: shell, OpenClaw@gateway1:scripts/fix_gateway_node_path.sh
// auch in: OpenClaw@gateway2:scripts/fix_gateway_node_path.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.nio.file.*;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;

public class FixGatewayNodePath {

    public static void main(String[] args) {
        try {
            // Backup der originalen Service-Datei
            backupServiceFile();

            // Korrektur des Node.js Pfads in der Service-Datei
            // Annahme: Node.js ist unter /usr/bin/node verfügbar (wie von 'which node' gezeigt)
            fixNodePath();

            // Service neu laden und neu starten
            reloadAndRestartService();

            // Status prüfen
            checkServiceStatus();

        } catch (Exception e) {
            System.err.println("Fehler beim Ausführen des Skripts: " + e.getMessage());
            e.printStackTrace();
        }
    }

    private static void backupServiceFile() throws IOException {
        String serviceFilePath = "/etc/systemd/system/openclaw-gateway.service";
        LocalDateTime now = LocalDateTime.now();
        DateTimeFormatter formatter = DateTimeFormatter.ofPattern("yyyyMMdd_HHmmss");
        String backupFileName = "openclaw-gateway.service.backup-" + now.format(formatter);
        String backupFilePath = "/etc/systemd/system/" + backupFileName;

        Path source = Paths.get(serviceFilePath);
        Path backup = Paths.get(backupFilePath);

        Files.copy(source, backup);
        System.out.println("Backup erstellt: " + backupFilePath);
    }

    private static void fixNodePath() throws IOException {
        String serviceFilePath = "/etc/systemd/system/openclaw-gateway.service";
        String oldPath = "/home/openclaw/.nvm/versions/node/v22.22.2/bin/node";
        String newPath = "/usr/bin/node";

        Path path = Paths.get(serviceFilePath);
        String content = new String(Files.readAllBytes(path));
        content = content.replace(oldPath, newPath);
        Files.write(path, content.getBytes());

        System.out.println("Node.js Pfad korrigiert in der Service-Datei");
    }

    private static void reloadAndRestartService() throws IOException, InterruptedException {
        // systemctl daemon-reload
        ProcessBuilder pb1 = new ProcessBuilder("systemctl", "daemon-reload");
        Process process1 = pb1.start();
        process1.waitFor();

        // systemctl restart openclaw-gateway
        ProcessBuilder pb2 = new ProcessBuilder("systemctl", "restart", "openclaw-gateway");
        Process process2 = pb2.start();
        process2.waitFor();

        System.out.println("Service neu geladen und neu gestartet");
    }

    private static void checkServiceStatus() throws IOException, InterruptedException {
        ProcessBuilder pb = new ProcessBuilder("systemctl", "status", "openclaw-gateway", "--no-pager");
        Process process = pb.start();

        // Ausgabe des Status direkt an die Konsole weiterleiten
        BufferedReader reader = new BufferedReader(new InputStreamReader(process.getInputStream()));
        String line;
        while ((line = reader.readLine()) != null) {
            System.out.println(line);
        }

        process.waitFor();
    }
}
