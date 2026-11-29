// abstraction-provenance: {"artifact_sha256": "96699e4fa980084b1f85664fdc2c303e4a9cf46d928c2ccd75630990ef22b8ee", "source_sha256": "580708ba8136a21db9caeff52911141c9a4f2ed6daed6f9b9dacaaf4beae3f0b", "target_language": "java"}
// setup-xvfb-node2.sh — portiert nach java
// Quelle: shell, OpenClaw@gateway1:scripts/setup-xvfb-node2.sh
// auch in: OpenClaw@gateway2:scripts/setup-xvfb-node2.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardOpenOption;

public class SetupXvfbNode2 {

    private static final String SERVICE_CONTENT = 
            "[Unit]\n" +
            "Description=X Virtual Framebuffer\n" +
            "After=network.target\n" +
            "\n" +
            "[Service]\n" +
            "Type=simple\n" +
            "User=openclaw\n" +
            "ExecStart=/usr/bin/Xvfb :99 -screen 0 1920x1080x24 -ac +extension GLX +render -noreset\n" +
            "Restart=always\n" +
            "RestartSec=5\n" +
            "\n" +
            "[Install]\n" +
            "WantedBy=multi-user.target\n";

    private static final String SERVICE_PATH = "/etc/systemd/system/xvfb.service";

    public static void main(String[] args) {
        try {
            System.out.println("=== Xvfb + Chromium Setup für Node 2 ===");

            // Paketliste aktualisieren und Pakete installieren
            runCommand("sudo", "apt-get", "update");
            runCommand("sudo", "apt-get", "install", "-y",
                    "xvfb",
                    "chromium-browser",
                    "chromium-chromedriver",
                    "fonts-liberation",
                    "libappindicator3-1",
                    "libasound2",
                    "libatk-bridge2.0-0",
                    "libatk1.0-0",
                    "libcups2",
                    "libgtk-3-0",
                    "libnspr4",
                    "libnss3",
                    "libxss1",
                    "xdg-utils");

            // systemd-Service-Datei schreiben
            Files.write(Path.of(SERVICE_PATH), SERVICE_CONTENT.getBytes(), 
                    StandardOpenOption.CREATE, StandardOpenOption.TRUNCATE_EXISTING);

            // Service aktivieren und starten
            runCommand("sudo", "systemctl", "daemon-reload");
            runCommand("sudo", "systemctl", "enable", "xvfb");
            runCommand("sudo", "systemctl", "start", "xvfb");

            System.out.println("=== Xvfb läuft auf DISPLAY :99 ===");
            System.out.print("Chromium Version: ");
            try {
                Process process = new ProcessBuilder("chromium-browser", "--version").inheritIO().start();
                process.waitFor();
            } catch (Exception e) {
                System.out.println("Chromium nicht gefunden");
            }

            System.out.println("=== Setup abgeschlossen ===");

        } catch (Exception e) {
            System.err.println("Fehler beim Ausführen des Setups: " + e.getMessage());
            System.exit(1);
        }
    }

    private static void runCommand(String... command) throws IOException, InterruptedException {
        Process process = new ProcessBuilder(command).inheritIO().start();
        int exitCode = process.waitFor();
        if (exitCode != 0) {
            throw new RuntimeException("Befehl fehlgeschlagen: " + String.join(" ", command));
        }
    }
}
