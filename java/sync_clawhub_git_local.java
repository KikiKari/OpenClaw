// abstraction-provenance: {"artifact_sha256": "9bf9ff2c133c4b524512a3ad620e3cef8efe1abaa276717713acbc40d6b8c93d", "source_sha256": "1bde9ce66616d24f21a9092c84abb4b447779e6077ec9035f2df678b92bb76f4", "target_language": "java"}
// sync_clawhub_git_local.py — portiert nach java
// Quelle: python, workspace@local:scripts/sync_clawhub_git_local.py
// auch in: workspace@local:scripts/sync_clawhub_git.py
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.nio.file.*;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;
import java.util.ArrayList;
import java.util.List;
import java.util.stream.Collectors;
import java.util.stream.Stream;

public class SyncClawhubGitLocal {

    // Konfiguration
    private static final Path WORKSPACE_DIR = Paths.get(System.getProperty("user.dir")).toAbsolutePath().getParent();
    private static final Path CLAWHUB_DIR = WORKSPACE_DIR.resolve("skills");
    private static final Path GIT_DIR = WORKSPACE_DIR.resolve("git/skills");
    private static final Path BACKUP_DIR = WORKSPACE_DIR.resolve("backups/sync");
    private static final Path LOG_FILE = WORKSPACE_DIR.resolve("logs/sync-agent.log");

    static {
        // Erstelle Verzeichnisse
        try {
            Files.createDirectories(GIT_DIR);
            Files.createDirectories(BACKUP_DIR);
            Files.createDirectories(LOG_FILE.getParent());
        } catch (IOException e) {
            log("Failed to create directories: " + e.getMessage(), "ERROR");
            System.exit(1);
        }
    }

    // Logging
    private static void log(String message) {
        log(message, "INFO");
    }

    private static void log(String message, String level) {
        String timestamp = LocalDateTime.now().format(DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm:ss"));
        String entry = String.format("[%s] [%s] %s", timestamp, level, message);
        System.out.println(entry);
        try (BufferedWriter writer = new BufferedWriter(new FileWriter(LOG_FILE.toFile(), true))) {
            writer.write(entry);
            writer.newLine();
        } catch (IOException e) {
            System.err.println("Failed to write to log file: " + e.getMessage());
        }
    }

    // Validierung
    private static boolean validateSkill(Path skillDir) {
        Path skillMd = skillDir.resolve("SKILL.md");
        if (!Files.exists(skillMd)) {
            log("Validation failed: " + skillDir.getFileName() + " missing SKILL.md", "ERROR");
            return false;
        }
        return true;
    }

    // Backup
    private static boolean createBackup(Path source, String skillName) {
        String timestamp = LocalDateTime.now().format(DateTimeFormatter.ofPattern("yyyyMMdd_HHmmss"));
        Path backupPath = BACKUP_DIR.resolve(skillName + "_" + timestamp);

        // Backup verzeichnis löschen falls es existiert
        if (Files.exists(backupPath)) {
            try {
                deleteRecursively(backupPath);
                log("Removed existing backup: " + backupPath);
            } catch (IOException e) {
                log("Failed to remove existing backup " + backupPath + ": " + e.getMessage(), "ERROR");
                return false;
            }
        }

        try {
            copyDirectory(source, backupPath);
            log("Backup created: " + backupPath);
            return true;
        } catch (IOException e) {
            log("Backup failed: " + e.getMessage(), "ERROR");
            return false;
        }
    }

    private static void deleteRecursively(Path path) throws IOException {
        if (Files.isDirectory(path)) {
            try (Stream<Path> entries = Files.list(path)) {
                entries.forEach(entry -> {
                    try {
                        deleteRecursively(entry);
                    } catch (IOException e) {
                        log("Failed to delete " + entry + ": " + e.getMessage(), "ERROR");
                    }
                });
            }
        }
        Files.delete(path);
    }

    private static void copyDirectory(Path source, Path target) throws IOException {
        Files.walk(source)
                .forEach(sourcePath -> {
                    try {
                        Path targetPath = target.resolve(source.toString().substring(source.toString().length()));
                        if (sourcePath.equals(source)) {
                            targetPath = target;
                        } else {
                            targetPath = target.resolve(source.relativize(sourcePath).toString());
                        }

                        if (Files.isDirectory(sourcePath)) {
                            Files.createDirectories(targetPath);
                        } else {
                            Files.copy(sourcePath, targetPath, StandardCopyOption.REPLACE_EXISTING);
                        }
                    } catch (IOException e) {
                        log("Failed to copy " + sourcePath + " to " + targetPath + ": " + e.getMessage(), "ERROR");
                    }
                });
    }

    // Hash-Vergleich
    private static String getFileHash(Path filePath) {
        try {
            MessageDigest digest = MessageDigest.getInstance("SHA-256");
            try (InputStream is = Files.newInputStream(filePath)) {
                byte[] buffer = new byte[4096];
                int bytesRead;
                while ((bytesRead = is.read(buffer)) != -1) {
                    digest.update(buffer, 0, bytesRead);
                }
            }
            byte[] hashBytes = digest.digest();
            StringBuilder hexString = new StringBuilder();
            for (byte b : hashBytes) {
                String hex = Integer.toHexString(0xff & b);
                if (hex.length() == 1) hexString.append('0');
                hexString.append(hex);
            }
            return hexString.toString();
        } catch (IOException | NoSuchAlgorithmException e) {
            log("Failed to compute hash for " + filePath + ": " + e.getMessage(), "ERROR");
            return "";
        }
    }

    // Sync Richtung ClawHub → Git
    private static boolean syncToGit(String skillName, boolean dryRun) {
        Path source = CLAWHUB_DIR.resolve(skillName);
        Path target = GIT_DIR.resolve(skillName);

        if (!validateSkill(source)) {
            return false;
        }

        // Backup vor Änderungen (nur wenn target existiert)
        if (!dryRun && Files.exists(target)) {
            createBackup(target, skillName);
        }

        // Änderungen erkennen
        List<String> changes = new ArrayList<>();
        try {
            Files.walk(source).forEach(sourcePath -> {
                if (Files.isDirectory(sourcePath)) return;
                Path relPath = source.relativize(sourcePath);
                Path tgtFile = target.resolve(relPath);

                if (!Files.exists(tgtFile)) {
                    changes.add("ADD " + relPath.toString());
                } else if (!getFileHash(sourcePath).equals(getFileHash(tgtFile))) {
                    changes.add("UPDATE " + relPath.toString());
                }
            });
        } catch (IOException e) {
            log("Failed to walk source directory: " + e.getMessage(), "ERROR");
            return false;
        }

        // Dry-Run Report
        if (dryRun) {
            log("DRY-RUN: " + skillName + " - " + changes.size() + " changes");
            changes.forEach(change -> log("  " + change));
            return true;
        }

        // Echte Synchronisation
        log("SYNC: " + skillName + " - Applying " + changes.size() + " changes");
        try {
            if (Files.exists(target)) {
                deleteRecursively(target);
            }
            copyDirectory(source, target);
        } catch (IOException e) {
            log("Failed to copy directory: " + e.getMessage(), "ERROR");
            return false;
        }
        log("SYNC: " + skillName + " - Complete");
        return true;
    }

    // Sync Richtung Git → ClawHub
    private static boolean syncToClawhub(String skillName, boolean dryRun) {
        Path source = GIT_DIR.resolve(skillName);
        Path target = CLAWHUB_DIR.resolve(skillName);

        if (!validateSkill(source)) {
            return false;
        }

        // Backup vor Änderungen (nur wenn target existiert)
        if (!dryRun && Files.exists(target)) {
            createBackup(target, skillName);
        }

        // Änderungen erkennen
        List<String> changes = new ArrayList<>();
        try {
            Files.walk(source).forEach(sourcePath -> {
                if (Files.isDirectory(sourcePath)) return;
                Path relPath = source.relativize(sourcePath);
                Path tgtFile = target.resolve(relPath);

                if (!Files.exists(tgtFile)) {
                    changes.add("ADD " + relPath.toString());
                } else if (!getFileHash(sourcePath).equals(getFileHash(tgtFile))) {
                    changes.add("UPDATE " + relPath.toString());
                }
            });
        } catch (IOException e) {
            log("Failed to walk source directory: " + e.getMessage(), "ERROR");
            return false;
        }

        // Dry-Run Report
        if (dryRun) {
            log("DRY-RUN: " + skillName + " - " + changes.size() + " changes");
            changes.forEach(change -> log("  " + change));
            return true;
        }

        // Echte Synchronisation
        log("SYNC: " + skillName + " - Applying " + changes.size() + " changes");
        try {
            if (Files.exists(target)) {
                deleteRecursively(target);
            }
            copyDirectory(source, target);
        } catch (IOException e) {
            log("Failed to copy directory: " + e.getMessage(), "ERROR");
            return false;
        }
        log("SYNC: " + skillName + " - Complete");
        return true;
    }

    // Hauptfunktion
    public static void main(String[] args) {
        if (args.length < 2) {
            System.err.println("Usage: java SyncClawhubGitLocal --skill <name> --direction <to-git|to-clawhub> [--dry-run] [--force]");
            System.exit(1);
        }

        String skillName = null;
        String direction = null;
        boolean dryRun = false;
        boolean force = false;

        for (int i = 0; i < args.length; i++) {
            switch (args[i]) {
                case "--skill":
                    if (i + 1 < args.length) {
                        skillName = args[++i];
                    }
                    break;
                case "--direction":
                    if (i + 1 < args.length) {
                        direction = args[++i];
                    }
                    break;
                case "--dry-run":
                    dryRun = true;
                    break;
                case "--force":
                    force = true;
                    break;
            }
        }

        if (skillName == null || direction == null) {
            System.err.println("Missing required arguments: --skill and --direction are required.");
            System.exit(1);
        }

        log("Starting sync: " + skillName + " (" + direction + ")");

        boolean success;
        if ("to-git".equals(direction)) {
            success = syncToGit(skillName, dryRun);
        } else if ("to-clawhub".equals(direction)) {
            success = syncToClawhub(skillName, dryRun);
        } else {
            log("Invalid direction: " + direction, "ERROR");
            System.exit(1);
            return;
        }

        if (!success) {
            log("Sync failed", "ERROR");
            System.exit(1);
        }

        log("Sync completed");
    }
}
