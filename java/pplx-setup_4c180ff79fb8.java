// abstraction-provenance: {"artifact_sha256": "94c49742ffbd00cac5d56e2b1c974459139728a65daf7f33b33e87aed3d18d86", "source_sha256": "d32ac11e0dc05ad59745834c2a59aec92d846417b8f7f07d0d21d66ae469c743", "target_language": "java"}
// pplx-setup.sh — portiert nach java
// Quelle: shell, OpenClaw@main:scripts/pplx-tools/pplx-setup.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

import java.io.BufferedReader;
import java.io.File;
import java.io.IOException;
import java.io.InputStreamReader;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.Arrays;
import java.util.Comparator;
import java.util.Optional;
import java.util.stream.Stream;

public class PplxSetup {
    // One-time (idempotent): make sure the Perplexity VS Code extension daemon can
    // find a Chromium. The daemon uses its OWN bundled patchright, which pins a
    // specific chromium revision; install exactly that revision.
    
    public static void main(String[] args) {
        try {
            runSetup();
        } catch (Exception e) {
            System.err.println("Error during setup: " + e.getMessage());
            System.exit(1);
        }
    }
    
    private static void runSetup() throws IOException, InterruptedException {
        String homeDir = System.getProperty("user.home");
        Path extensionsDir = Paths.get(homeDir, ".vscode-remote", "extensions");
        
        if (!Files.exists(extensionsDir)) {
            System.out.println("[setup] extensions directory not found");
            return;
        }
        
        Optional<Path> extPr = findExtensionPatchright(extensionsDir);
        if (extPr.isEmpty()) {
            System.out.println("[setup] extension patchright not found — is the Perplexity extension installed?");
            return;
        }
        
        String exp = getChromiumExecutablePath(extPr.get().toString());
        if (exp != null && Files.isExecutable(Paths.get(exp))) {
            System.out.println("[setup] daemon browser already present: " + exp);
            return;
        }
        
        System.out.println("[setup] installing matching chromium for the extension daemon (expected: " + 
                          (exp != null ? exp : "unknown") + ")...");
        installChromium(extPr.get().toString());
        System.out.println("[setup] done.");
    }
    
    private static Optional<Path> findExtensionPatchright(Path extensionsDir) throws IOException {
        try (Stream<Path> paths = Files.list(extensionsDir)) {
            return paths
                .filter(path -> path.getFileName().toString().startsWith("nskha.perplexity-vscode-"))
                .flatMap(dir -> {
                    try {
                        return Files.walk(dir, 5);
                    } catch (IOException e) {
                        return Stream.empty();
                    }
                })
                .filter(path -> path.toString().endsWith("dist/node_modules/patchright"))
                .sorted(Comparator.comparing(Path::toString))
                .reduce((first, second) -> second); // get last (equivalent to tail -1)
        }
    }
    
    private static String getChromiumExecutablePath(String extPrPath) {
        try {
            ProcessBuilder pb = new ProcessBuilder("node", "-e", 
                "const {chromium}=require('" + extPrPath + "');console.log(chromium.executablePath())");
            Process process = pb.start();
            
            BufferedReader reader = new BufferedReader(new InputStreamReader(process.getInputStream()));
            String result = reader.readLine();
            
            int exitCode = process.waitFor();
            if (exitCode == 0 && result != null && !result.isEmpty()) {
                return result;
            }
        } catch (Exception e) {
            // silently ignore as in original script
        }
        return null;
    }
    
    private static void installChromium(String extPrPath) throws IOException, InterruptedException {
        ProcessBuilder pb = new ProcessBuilder("node", extPrPath + "/cli.js", "install", "chromium");
        Process process = pb.inheritIO(); // equivalent to connecting to parent's stdin/out/err
        int exitCode = process.waitFor();
        if (exitCode != 0) {
            throw new RuntimeException("Failed to install chromium, exit code: " + exitCode);
        }
    }
}
