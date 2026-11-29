// abstraction-provenance: {"artifact_sha256": "a0c299c05d071ec406071bc6d08d7f0c9fe7d22e2cd7694491ae326404a038ca", "source_sha256": "03602fb41765aad7878e52af85d1c4c5a8d1d8a752b53a46602deb38e8783f73", "target_language": "java"}
// check-pairing-account-scope.mjs — portiert nach java
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-pairing-account-scope.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.nio.file.*;
import java.util.*;
import java.util.stream.*;
import com.fasterxml.jackson.databind.*;

public class CheckPairingAccountScope {
    private static final ObjectMapper objectMapper = new ObjectMapper();
    
    public static void main(String[] args) throws Exception {
        PairingGuardContext context = createPairingGuardContext();
        List<Violation> violations = collectFileViolations(context);
        
        if (violations.isEmpty()) {
            return;
        }
        
        System.err.println("Found unscoped pairing-store calls:");
        for (Violation violation : violations) {
            System.err.println("- " + violation.path + ":" + violation.line + " (" + violation.reason + ")");
        }
        System.exit(1);
    }
    
    private static PairingGuardContext createPairingGuardContext() throws Exception {
        Path currentPath = Paths.get(".").toAbsolutePath().normalize();
        List<Path> sourceRoots = Arrays.asList(
            currentPath.resolve("src"),
            currentPath.resolve("test")
        );
        return new PairingGuardContext(currentPath, sourceRoots);
    }
    
    private static List<Violation> collectFileViolations(PairingGuardContext context) throws Exception {
        List<Violation> allViolations = new ArrayList<>();
        
        for (Path sourceRoot : context.sourceRoots) {
            if (!Files.exists(sourceRoot)) {
                continue;
            }
            
            try (Stream<Path> files = Files.walk(sourceRoot)) {
                files.filter(path -> path.toString().endsWith(".js"))
                     .forEach(path -> {
                         try {
                             String content = Files.readString(path);
                             List<Violation> violations = findViolations(content, path.toString());
                             violations.forEach(v -> v.path = path.toString());
                             allViolations.addAll(violations);
                         } catch (Exception e) {
                             throw new RuntimeException(e);
                         }
                     });
            }
        }
        
        return allViolations;
    }
    
    private static List<Violation> findViolations(String content, String filePath) {
        // Dies ist eine vereinfachte Implementierung
        // In einer echten Implementierung würden Sie einen JavaScript-Parser wie Rhino oder Nashorn verwenden
        List<Violation> violations = new ArrayList<>();
        
        String[] lines = content.split("\n");
        for (int i = 0; i < lines.length; i++) {
            String line = lines[i];
            
            if (line.contains("readChannelAllowFromStore(")) {
                if (!line.contains("accountId:") || line.contains("accountId: undefined")) {
                    violations.add(new Violation(i + 1, "readChannelAllowFromStore call must pass explicit accountId as 3rd arg"));
                }
            } else if (line.contains("readLegacyChannelAllowFromStore(") || 
                      line.contains("readLegacyChannelAllowFromStoreSync(")) {
                String callName = line.contains("readLegacyChannelAllowFromStoreSync") ? 
                                 "readLegacyChannelAllowFromStoreSync" : "readLegacyChannelAllowFromStore";
                violations.add(new Violation(i + 1, callName + " is legacy-only; use account-scoped readChannelAllowFromStore* APIs"));
            } else if (line.contains("upsertChannelPairingRequest(")) {
                // Prüfung auf accountId im ersten Argument
                if (!line.contains("accountId:") || line.contains("accountId: undefined")) {
                    violations.add(new Violation(i + 1, "upsertChannelPairingRequest call must include accountId in params"));
                }
            }
        }
        
        return violations;
    }
    
    private static class PairingGuardContext {
        final Path repoRoot;
        final List<Path> sourceRoots;
        
        PairingGuardContext(Path repoRoot, List<Path> sourceRoots) {
            this.repoRoot = repoRoot;
            this.sourceRoots = sourceRoots;
        }
    }
    
    private static class Violation {
        int line;
        String reason;
        String path;
        
        Violation(int line, String reason) {
            this.line = line;
            this.reason = reason;
        }
    }
}
