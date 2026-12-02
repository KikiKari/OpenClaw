// abstraction-provenance: {"artifact_sha256": "93478f27cd5d22c493209b8b4e2dd35551b530b1ecc9548d1be4ed945d7851f4", "source_sha256": "2650544865ea01173e95c95ab46c2656bb0aba4302c38b2eee3c272f18ba937d", "target_language": "java"}
// backup_dbs.py — portiert nach java
// Quelle: python, OpenClaw@gateway2:tmp/backup_dbs.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

import java.io.File;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.StandardCopyOption;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;

/**
 * Backup docs.db and tree.db with timestamp into /workspace/db/backups
 */
public class BackupDBs {
    public static void main(String[] args) {
        String workspace = System.getenv("OPENCLAW_WORKSPACE");
        if (workspace == null) {
            workspace = "/workspace";
        }
        
        File backupDir = new File(workspace, "db/backups");
        // Ensure backupDir exists
        backupDir.mkdirs();
        
        String timestamp = LocalDateTime.now().format(DateTimeFormatter.ofPattern("yyyy-MM-dd_HH-mm"));
        
        for (String dbName : new String[]{"docs.db", "tree.db"}) {
            File src = new File(workspace, dbName);
            if (src.isFile()) {
                File dest = new File(backupDir, timestamp + "_" + dbName + ".bak");
                try {
                    Files.copy(src.toPath(), dest.toPath(), StandardCopyOption.REPLACE_EXISTING);
                    System.out.println("Backup created: " + dest.getAbsolutePath());
                } catch (IOException e) {
                    System.err.println("Failed to copy " + src + " to " + dest + ": " + e.getMessage());
                }
            } else {
                System.out.println("Source db not found: " + src.getAbsolutePath());
            }
        }
    }
}
