// abstraction-provenance: {"artifact_sha256": "c5da09be6999702c1c3c8cf2ab5925981c4b0f928d3fd08e8aef9d1a45c77170", "source_sha256": "6d4e147e945237ebfaf12074a7a6dc2a6d4af3b7c9b9331248f7400e2a23b4fc", "target_language": "java"}
// sandbox-browser-setup.sh — portiert nach java
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/sandbox-browser-setup.sh
// Erzeugt: 2026-12-07 durch ABSTRACTIONS_MANAGER.py

public class SandboxBrowserSetup {
    public static void main(String[] args) {
        String imageName = "openclaw-sandbox-browser:bookworm-slim";
        String dockerfile = "Dockerfile.${imageName}";
        ProcessBuilder pb = new ProcessBuilder("docker", "build", "-t", imageName, "-f", dockerfile, ".");
        pb.inheritIO();
        pb.redirectErrorStream(true);
        try {
            Process p = pb.start();
            int exit = p.waitFor();
            if (exit != 0) {
                System.err.println("Docker build failed with exit code " + exit);
                System.exit(exit);
            }
        } catch (Exception e) {
            System.err.println("Error running docker build: " + e.getMessage());
            e.printStackTrace();
            System.exit(1);
        }
        System.out.println("Built " + imageName);
    }
}
