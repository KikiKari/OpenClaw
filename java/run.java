// abstraction-provenance: {"artifact_sha256": "bf7a81f650857e6715863da4adc00bc7f0f24f4dc97dad2658afb00cb8ad1490", "source_sha256": "13d3188a43593fc462e34986e11913f715c38d3ec54128b71ba71024d5419be6", "target_language": "java"}
// run.sh — portiert nach java
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/docker/cleanup-smoke/run.sh
// Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.nio.file.*;
import java.util.*;

public class RunScript {
    public static void main(String[] args) {
        Path repoPath = Paths.get("/repo");
        Path stateDir = Paths.get("/tmp/openclaw-test");
        Path configPath = stateDir.resolve("openclaw.json");

        try {
            System.out.println("==> Build");
            ProcessBuilder buildProcess = new ProcessBuilder("pnpm", "build");
            buildProcess.directory(repoPath.toFile());
            Process build = buildProcess.start();
            try (BufferedReader reader = new BufferedReader(new InputStreamReader(build.getErrorStream()));
                 BufferedWriter writer = new BufferedWriter(new FileWriter("/tmp/openclaw-cleanup-build.log"))) {
                String line;
                while ((line = reader.readLine()) != null) {
                    writer.write(line);
                    writer.newLine();
                }
            }
            int exitCode = build.waitFor();
            if (exitCode != 0) {
                System.err.println(new String(Files.readAllBytes(Paths.get("/tmp/openclaw-cleanup-build.log"))));
                System.exit(1);
            }

            System.out.println("==> Seed state");
            Files.createDirectories(stateDir.resolve("credentials"));
            Files.createDirectories(stateDir.resolve("agents/main/sessions"));
            Files.write(configPath, "{}".getBytes());
            Files.write(stateDir.resolve("credentials/marker.txt"), "creds".getBytes());
            Files.write(stateDir.resolve("agents/main/sessions/sessions.json"), "session".getBytes());

            System.out.println("==> Reset (config+creds+sessions)");
            ProcessBuilder resetProcess = new ProcessBuilder("pnpm", "openclaw", "reset",
                "--scope", "config+creds+sessions", "--yes", "--non-interactive");
            resetProcess.directory(repoPath.toFile());
            Process reset = resetProcess.start();
            try (BufferedReader reader = new BufferedReader(new InputStreamReader(reset.getErrorStream()));
                 BufferedWriter writer = new BufferedWriter(new FileWriter("/tmp/openclaw-cleanup-reset.log"))) {
                String line;
                while ((line = reader.readLine()) != null) {
                    writer.write(line);
                    writer.newLine();
                }
            }
            exitCode = reset.waitFor();
            if (exitCode != 0) {
                System.err.println(new String(Files.readAllBytes(Paths.get("/tmp/openclaw-cleanup-reset.log"))));
                System.exit(1);
            }

            if (Files.exists(configPath)) {
                throw new RuntimeException("Config file still exists");
            }
            if (Files.exists(stateDir.resolve("credentials"))) {
                throw new RuntimeException("Credentials directory still exists");
            }
            if (Files.exists(stateDir.resolve("agents/main/sessions"))) {
                throw new RuntimeException("Sessions directory still exists");
            }

            System.out.println("==> Recreate minimal config");
            Files.createDirectories(stateDir.resolve("credentials"));
            Files.write(configPath, "{}".getBytes());

            System.out.println("==> Uninstall (state only)");
            ProcessBuilder uninstallProcess = new ProcessBuilder("pnpm", "openclaw", "uninstall",
                "--state", "--yes", "--non-interactive");
            uninstallProcess.directory(repoPath.toFile());
            Process uninstall = uninstallProcess.start();
            try (BufferedReader reader = new BufferedReader(new InputStreamReader(uninstall.getErrorStream()));
                 BufferedWriter writer = new BufferedWriter(new FileWriter("/tmp/openclaw-cleanup-uninstall.log"))) {
                String line;
                while ((line = reader.readLine()) != null) {
                    writer.write(line);
                    writer.newLine();
                }
            }
            exitCode = uninstall.waitFor();
            if (exitCode != 0) {
                System.err.println(new String(Files.readAllBytes(Paths.get("/tmp/openclaw-cleanup-uninstall.log"))));
                System.exit(1);
            }

            if (Files.exists(stateDir)) {
                throw new RuntimeException("State directory still exists");
            }

            System.out.println("OK");
        } catch (IOException | InterruptedException e) {
            System.err.println("Error: " + e.getMessage());
            System.exit(1);
        }
    }
}
