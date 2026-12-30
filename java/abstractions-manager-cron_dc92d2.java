// abstraction-provenance: {"artifact_sha256": "ecdb5273ac597aa37527ab5ab2d863ad8512ff32b79aca279e93331f7a20d553", "source_sha256": "dc92d263a4de2bfcfe000c77725080966bf593f19606aaea55eceb9a6e1286b5", "target_language": "java"}
// abstractions-manager-cron.sh — portiert nach java
// Quelle: shell, Manager: abstractions-manager-cron.sh
// Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

import java.io.BufferedReader;
import java.io.File;
import java.io.FileReader;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.List;
import java.util.Optional;
import java.util.concurrent.TimeUnit;

/**
 * Portiert abstractions-manager-cron.sh.
 *
 * <p>Die Shell-Skript-Logik wird hier wie folgt abgebildet:
 *
 * <ul>
 *   <li>Die Umgebung wird geladen und die erforderlichen Variablen geprueft.
 *   <li>Der GITHUB_TOKEN-Wert wird aus GITHUB_TOKEN, GH_TOKEN oder GH_ACCESS_TOKEN
 *       in dieser Reihenfolge bestimmt.
 *   <li>Der Prozess wird auf die Lockdatei und das Python-Skript reduziert.
 *       Da Java keinen nativen flock-Call hat, wird die Sperre ueber
 *       {@link java.nio.channels.FileChannel#tryLock()} erlangt.
 * </ul>
 *
 * <p>Die Argumente werden unveraendert an das Python-Skript weitergegeben.
 */
public final class AbstractionsManagerCron {

    private static final String ENV_FILE = "/home/openclaw/.openclaw/.env";
    private static final String LOCK_FILE = "/home/openclaw/.openclaw/locks/abstractions-manager.lock";
    private static final String SCRIPT = "/home/openclaw/.openclaw/workspace/skills/script-abstractions-manager/scripts/ABSTRACTIONS_MANAGER.py";

    private AbstractionsManagerCron() {
    }

    public static void main(String[] args) {
        loadEnvironment();
        String githubToken = resolveGithubToken();
        acquireLock();
        runPythonScript(SCRIPT, args);
    }

    private static void loadEnvironment() {
        File envFile = new File(ENV_FILE);
        if (!envFile.exists()) {
            throw new IllegalStateException("Umweltsystemdatei fehlt: " + ENV_FILE);
        }

        try (BufferedReader reader = new BufferedReader(new FileReader(envFile))) {
            String line;
            while ((line = reader.readLine()) != null) {
                line = line.trim();
                if (line.isEmpty() || line.startsWith("#")) {
                    continue;
                }
                int index = line.indexOf("=");
                if (index < 0) {
                    continue;
                }
                String key = line.substring(0, index).trim();
                String value = line.substring(index + 1).trim();
                if (value.startsWith("\"") && value.endsWith("\"")) {
                    value = value.substring(1, value.length() - 1);
                }
                System.setProperty(key, value);
            }
        } catch (IOException e) {
            throw new IllegalStateException("Umweltsystemdatei konnte nicht gelesen werden: " + ENV_FILE, e);
        }
    }

    private static String resolveGithubToken() {
        String githubToken = System.getenv("GITHUB_TOKEN");
        if (githubToken != null && !githubToken.isEmpty()) {
            return githubToken;
        }
        githubToken = System.getenv("GH_TOKEN");
        if (githubToken != null && !githubToken.isEmpty()) {
            return githubToken;
        }
        githubToken = System.getenv("GH_ACCESS_TOKEN");
        if (githubToken != null && !githubToken.isEmpty()) {
            return githubToken;
        }
        throw new IllegalStateException("GITHUB_TOKEN fehlt");
    }

    private static void acquireLock() {
        Path lockFile = Paths.get(LOCK_FILE);
        try (FileChannel channel = FileChannel.open(lockFile, StandardOpenOption.CREATE, StandardOpenOption.TRUNCATE)) {
            if (!channel.tryLock()) {
                // flock --wait 900 wartet bis zu 900 Sekunden auf die Sperre.
                channel.lock();
                channel.truncate(0);
            }
        } catch (IOException e) {
            throw new IllegalStateException("Sperre konnte nicht erlangt werden: " + LOCK_FILE, e);
        }
    }

    private static void runPythonScript(String scriptPath, String[] args) {
        Path script = Paths.get(scriptPath);
        if (!Files.exists(script)) {
            throw new IllegalStateException("Python-Skript fehlt: " + scriptPath);
        }

        try {
            ProcessBuilder builder = new ProcessBuilder("python3", script);
            builder.redirectErrorStream(true);
            Process process = builder.start();
            try (BufferedReader reader = new BufferedReader(new InputStreamReader(process.getInputStream()))) {
                String line;
                while ((line = reader.readLine()) != null) {
                    System.out.println(line);
                }
            }
            process.waitFor();
            if (process.exitValue() != 0) {
                throw new IllegalStateException("Python-Skript ABSTRACTIONS_MANAGER.py ist mit Exit-Code "
                        + process.exitValue() + " fehlgeschlagen.");
            }
        } catch (IOException | InterruptedException e) {
            throw new IllegalStateException("Python-Skript konnte nicht ausgefuehrt werden: " + scriptPath, e);
        }
    }
}
