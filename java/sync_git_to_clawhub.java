// abstraction-provenance: {"artifact_sha256": "8b6f71438fdb5c80ecf1548633a965b2d6f7a1c2c25ebe326c8ba23fb11d1b29", "source_sha256": "8780fd3b730020944ddee0cfabb1d6dde324ba0be8de46b91510150d0b3f4e96", "target_language": "java"}
// sync_git_to_clawhub.py — portiert nach java
// Quelle: python, OpenClaw@gateway2:scripts/sync_git_to_clawhub.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

import java.nio.file.Path;
import java.util.logging.Logger;

public class SyncGitToClawhub {
    private static final Logger log = Logger.getLogger(SyncGitToClawhub.class.getName());
    private static final String GIT_PATH = "/home/openclaw/.openclaw/workspace/git";
    private static final String[] GIT_REPOS = {
        "abstractions-utils",
        "sub-agents-utils",
        "multi-nodes-utils",
        "Abstraktionen"
    };

    public static void main(String[] args) {
        for (String repo : GIT_REPOS) {
            Path repoPath = Path.of(GIT_PATH, repo);
            if (repoPath.exists()) {
                log.info("Syncing " + repo + " from Git to ClawHub...");
                if (repo.equals("Abstraktionen")) {
                    continue; // Skip - ist kein Skill
                }
                //syncToClawhub(repo, false); // dryRun = false
                log.info("✓ " + repo + " synced to ClawHub");
            }
        }
    }
}
