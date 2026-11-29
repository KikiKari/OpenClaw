// abstraction-provenance: {"artifact_sha256": "3144a8cbd800a649e39d9e765c394caef7f9e5712a41ed0f8c4fbdc2f4416ced", "source_sha256": "c372bc97113533b0ca2400d318d3cd0e8cd55cea37f0cc563ab714990cc9efb6", "target_language": "java"}
// run_sync_agent.py — portiert nach java
// Quelle: python, OpenClaw@gateway2:scripts/run_sync_agent.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

import java.io.File;
import java.nio.file.Path;
import java.nio.file.Paths;

public class RunSyncAgent {
    public static final Path WS = Paths.get("/workspace");
    
    static {
        System.setProperty("java.library.path", "/workspace/scripts:/workspace/skills/clawhub-git-sync-agent/scripts");
        // Hinweis: Das Setzen des Classpath zur Laufzeit ist in Java begrenzt möglich.
        // Die Skripte sollten über den Classpath beim Start bereitgestellt werden.
        System.setProperty("CLAWHUB_DIR", WS.resolve("skills").toString());
        System.setProperty("GIT_DIR", WS.resolve("git").resolve("skills").toString());
        System.setProperty("STATE_FILE", WS.resolve("db").resolve("sync_state.json").toString());
    }

    public static void main(String[] args) {
        SyncAgent.main(args);
    }
}
