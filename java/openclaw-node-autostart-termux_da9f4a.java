// abstraction-provenance: {"artifact_sha256": "ef28bf23383dafbb250c3e54af01037a045fd4dc257d94b8c76d585ad33eddbf", "source_sha256": "da9f4a716d86edcd44ac04784224125d56fa0437e967c7e89953e14ef6bae22c", "target_language": "java"}
// openclaw-node-autostart-termux.sh — portiert nach java
// Quelle: shell, workspace@local:scripts/openclaw-node-autostart-termux.sh
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

import java.io.BufferedReader;
import java.io.File;
import java.io.IOException;
import java.io.InputStreamReader;
import java.io.PrintWriter;
import java.net.InetAddress;
import java.net.UnknownHostException;
import java.util.logging.FileHandler;
import java.util.logging.Logger;
import java.util.logging.SimpleFormatter;

public class OpenClawNodeAutostart {

    private static final String SESSION = "openclaw-node";
    private static final String LOGFILE = System.getProperty("user.home") + "/.openclaw/node.log";
    private static final String GATEWAY = "10.10.0.1";
    private static final String PORT = "18789";

    public static void main(String[] args) throws IOException, InterruptedException {
        // Log-Verzeichnis erstellen
        File logDir = new File(System.getProperty("user.home") + "/.openclaw");
        logDir.mkdirs();

        // Prüfen ob tmux Session bereits läuft
        Process process = Runtime.getRuntime().exec("tmux has-session -t " + SESSION);
        if (process.waitFor() == 0) {
            System.out.println("[" + new java.util.Date().toString() + "] OpenClaw Node läuft bereits in tmux Session '" + SESSION + "'");
            return;
        }

        // Neue tmux Session erstellen und OpenClaw starten
        Runtime.getRuntime().exec("tmux new-session -d -s " + SESSION + " -n \"node\" \"");
        Runtime.getRuntime().exec("while true; do");
        Runtime.getRuntime().exec("echo '[" + new java.util.Date().toString() + "] Starting OpenClaw Node Mode...' | tee -a '" + LOGFILE + "'");
        Runtime.getRuntime().exec("if ! ping -c 1 -W 3 " + GATEWAY + " >/dev/null 2>&1; then");
        Runtime.getRuntime().exec("echo '[" + new java.util.Date().toString() + "] FEHLER: WireGuard Gateway " + GATEWAY + " nicht erreichbar!' | tee -a '" + LOGFILE + "'");
        Runtime.getRuntime().exec("echo '[" + new java.util.Date().toString() + "] Warte 10 Sekunden...' | tee -a '" + LOGFILE + "'");
        Runtime.getRuntime().exec("sleep 10");
        Runtime.getRuntime().exec("continue");
        Runtime.getRuntime().exec("fi");
        Runtime.getRuntime().exec("openclaw node run --host " + GATEWAY + " --port " + PORT + " 2>&1 | tee -a '" + LOGFILE + "'");
        Runtime.getRuntime().exec("if ! ping -c 1 -W 3 " + GATEWAY + " >/dev/null 2>&1; then");
        Runtime.getRuntime().exec("echo '[" + new java.util.Date().toString() + "] OpenClaw beendet. Neustart in 5 Sekunden...' | tee -a '" + LOGFILE + "'");
        Runtime.getRuntime().exec("sleep 5");
        Runtime.getRuntime().exec("done");
        Runtime.getRuntime().exec("\"");
        System.out.println("[" + new java.util.Date().toString() + "] OpenClaw Node Autostart aktiviert (tmux Session: " + SESSION + ")");
        System.out.println("[" + new java.util.Date().toString() + "] Log-Datei: " + LOGFILE);
        System.out.println("[" + new java.util.Date().toString() + "] OpenClaw Node Mode gestartet in tmux Session '" + SESSION + "'");
        System.out.println("[" + new java.util.Date().toString() + "] Zum Anschauen: tmux attach -t " + SESSION);
        // Optional: tmux attach Hinweis falls interaktiv gestartet
    }

    public static void initLogger() throws IOException {
        FileHandler fileHandler = new FileHandler(LOGFILE, true);
        Logger logger = Logger.getLogger(OpenClawNodeAutostart.class.getName());
        logger.setLevel(java.util.logging.Level.ALL);
        logger.addHandler(fileHandler);
        SimpleFormatter formatter = new SimpleFormatter();
        fileHandler.setFormatter(formatter);
    }
}
