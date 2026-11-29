// abstraction-provenance: {"artifact_sha256": "0c451bc7c4f3e5a7dc57cebf7c4f14dc56fbcf40c94d2b5602d59730441416db", "source_sha256": "76a9327ec4d8b7b9abcabfcbbbf89350cb4a3a4fdc0c949a0b343fe059dc87a8", "target_language": "java"}
// abstractions-manager.sh — portiert nach java
// Quelle: shell, OpenClaw@gateway2:scripts/abstractions-manager.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

import java.io.IOException;
import java.nio.file.Paths;

public class AbstractionsManager {
    public static void main(String[] args) {
        try {
            // Führe das externe Skript abstractions-manager-cron.sh mit denselben Argumenten aus
            ProcessBuilder processBuilder = new ProcessBuilder();
            
            // Bestimme den Pfad zum Skript relativ zum Home-Verzeichnis
            String userHome = System.getProperty("user.home");
            String scriptPath = Paths.get(userHome, ".openclaw", "scripts", "abstractions-manager-cron.sh").toString();
            
            // Baue den Befehl zusammen
            processBuilder.command(scriptPath);
            
            // Füge alle übergebenen Argumente hinzu
            for (String arg : args) {
                processBuilder.command().add(arg);
            }
            
            // Starte den Prozess
            Process process = processBuilder.start();
            
            // Warte auf das Ende des Prozesses und übernehme dessen Exit-Code
            int exitCode = process.waitFor();
            System.exit(exitCode);
            
        } catch (IOException | InterruptedException e) {
            System.err.println("Fehler beim Ausführen des Skripts: " + e.getMessage());
            System.exit(1);
        }
    }
}
