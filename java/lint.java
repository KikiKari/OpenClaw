// abstraction-provenance: {"artifact_sha256": "3c1fc08b345ca54f55bd27a370d0c34be8617ab111e6074092cf71453b45e24f", "source_sha256": "55a6b11a1c41001ab69518efe2fe586d5484853fb23644218e5c4780faa3abce", "target_language": "java"}
// lint.sh — portiert nach java
// Quelle: shell, workspace@local:skills/github-clones/openclaw/Swabble/scripts/lint.sh
// Erzeugt: 2026-12-03 durch ABSTRACTIONS_MANAGER.py

import java.io.BufferedReader;
import java.io.IOException;
import java.io.InputStreamReader;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;

public class Lint {
    public static void main(String[] args) throws IOException, InterruptedException {
        Path root = Paths.get(new java.io.File(".").getAbsolutePath())
                .resolve("..")
                .normalize()
                .toAbsolutePath();

        Path config = root.resolve(".swiftlint.yml");

        if (!isSwiftLintInstalled()) {
            System.err.println("swiftlint not installed");
            System.exit(1);
        }

        ProcessBuilder processBuilder = new ProcessBuilder("swiftlint", "--config", config.toString());
        processBuilder.inheritIO();
        Process process = processBuilder.start();
        int exitCode = process.waitFor();
        System.exit(exitCode);
    }

    private static boolean isSwiftLintInstalled() throws IOException {
        ProcessBuilder processBuilder = new ProcessBuilder("swiftlint", "--version");
        processBuilder.redirectErrorStream(true);
        Process process = processBuilder.start();

        try (BufferedReader reader = new BufferedReader(
                new InputStreamReader(process.getInputStream()))) {
            String line;
            while ((line = reader.readLine()) != null) {
                return true;
            }
        }

        return process.waitFor() == 0;
    }
}
