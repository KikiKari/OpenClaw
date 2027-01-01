// abstraction-provenance: {"artifact_sha256": "e6a2620acff9b357e6aa9a7ca762276b5987c69c9544034bd1f56177bb6cb12f", "source_sha256": "ee91c6d59c97c113be329cbf6d85d5b60f185a132a531636ae9e2b7b5200119a", "target_language": "java"}
// sandbox-setup.sh — portiert nach java
// Quelle: shell, Manager: sandbox-setup.sh
// Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

import java.io.BufferedReader;
import java.io.IOException;
import java.io.InputStreamReader;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;

public class SandboxSetup {

    public static void main(String[] args) throws IOException, InterruptedException {
        String imageName = "openclaw-sandbox:bookworm-slim";
        Path dockerfilePath = Paths.get("Dockerfile.sandbox");
        
        if (!Files.exists(dockerfilePath)) {
            throw new IOException("Dockerfile.sandbox not found.");
        }

        ProcessBuilder processBuilder = new ProcessBuilder(
            "docker", "build", "-t", imageName, "-f", dockerfilePath.toString(), "."
        );
        processBuilder.redirectErrorStream(true);

        Process process = processBuilder.start();

        try (BufferedReader reader = new BufferedReader(new InputStreamReader(process.getInputStream()))) {
            String line;
            while ((line = reader.readLine()) != null) {
                System.out.println(line);
            }
        }

        int exitCode = process.waitFor();
        
        if (exitCode == 0) {
            System.out.println("Built " + imageName);
        } else {
            throw new RuntimeException("Docker build failed with exit code: " + exitCode);
        }
    }
}
