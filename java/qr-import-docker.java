// abstraction-provenance: {"artifact_sha256": "3ae7ca331bc0f22719fa319cc2a3c20d88b412946087e4bc0e54cf75d4f5f85c", "source_sha256": "ce0f93167c11e62f243a62f6a5af39094d3ac2aa1e3580b3b497c5c2a95b332b", "target_language": "java"}
// qr-import-docker.sh — portiert nach java
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/e2e/qr-import-docker.sh
// Erzeugt: 2026-12-04 durch ABSTRACTIONS_MANAGER.py

import java.io.BufferedReader;
import java.io.IOException;
import java.io.InputStream;
import java.io.InputStreamReader;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.stream.Collectors;

public class QRImportDocker {

    public static void main(String[] args) throws IOException, InterruptedException {
        String rootDir = getRootDirectory();
        String imageName = System.getenv("OPENCLAW_QR_SMOKE_IMAGE") != null
                ? System.getenv("OPENCLAW_QR_SMOKE_IMAGE")
                : "openclaw-qr-smoke";

        System.out.println("Building Docker image...");
        buildDockerImage(rootDir, imageName);

        System.out.println("Running qrcode-terminal import smoke...");
        runDockerContainer(imageName);
    }

    private static String getRootDirectory() throws IOException {
        Path scriptPath = Paths.get(QRImportDocker.class.getProtectionDomain().getCodeSource().getLocation().toURI())
                .getParent().getParent().getParent().toString();
        return Files.readSymbolicLink(scriptPath).toString();
    }

    private static void buildDockerImage(String rootDir, String imageName) throws IOException, InterruptedException {
        ProcessBuilder buildProcess = new ProcessBuilder(
                "docker", "build",
                "-t", imageName,
                "-f", rootDir + "/scripts/e2e/Dockerfile.qr-import",
                rootDir
        );

        Process process = buildProcess.start();
        try (InputStream inputStream = process.getInputStream();
             BufferedReader reader = new BufferedReader(new InputStreamReader(inputStream))) {
            String line;
            while ((line = reader.readLine()) != null) {
                System.out.println(line);
            }
        }
        int exitCode = process.waitFor();
        if (exitCode != 0) {
            throw new RuntimeException("Docker build failed with exit code: " + exitCode);
        }
    }

    private static void runDockerContainer(String imageName) throws IOException, InterruptedException {
        ProcessBuilder runProcess = new ProcessBuilder(
                "docker", "run", "--rm", "-t", imageName,
                "node", "-e", "require('qrcode-terminal').generate('qr-smoke',{small:true})"
        );

        Process process = runProcess.start();
        try (InputStream inputStream = process.getInputStream();
             BufferedReader reader = new BufferedReader(new InputStreamReader(inputStream))) {
            String line;
            while ((line = reader.readLine()) != null) {
                System.out.println(line);
            }
        }
        int exitCode = process.waitFor();
        if (exitCode != 0) {
            throw new RuntimeException("Docker run failed with exit code: " + exitCode);
        }
    }
}
