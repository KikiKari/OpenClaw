// abstraction-provenance: {"artifact_sha256": "68507d146df28761a840b8328bbe4a67cbc273f0b8315a31ef8f02e9003052d2", "source_sha256": "f7cd9fc1fe6b9909bb0df672b2313709a085b2793c5d761844bc91cea2053c8c", "target_language": "java"}
// db_maintainer.py — portiert nach java
// Quelle: python, OpenClaw@gateway2:db_maintainer.py
// auch in: OpenClaw@gateway2:db_maintainer_custom.py
// auch in: OpenClaw@gateway2:db-maintainer.py
// auch in: OpenClaw@gateway2:tmp/db_maintainer.py
// auch in: 2 weiteren Fundstellen
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.nio.file.*;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;
import java.util.*;
import java.util.concurrent.TimeUnit;
import java.util.stream.Collectors;

/**
 * Database Maintainer Sub-Agent
 * Automated database maintenance with 30min checks, hourly backups (3 days retention),
 * band tree command execution for important/openclaw-tree.txt
 */
public class DbMaintainer {
    private static final Path WORKSPACE = Paths.get("/workspace");
    private static final Path DB_DIR = WORKSPACE.resolve("db");
    private static final Path BACKUP_DIR = DB_DIR.resolve("backups");
    private static final Path LOG_DIR = WORKSPACE.resolve("logs").resolve("db-maintainer");
    private static final Path IMPORTANT_DIR = WORKSPACE.resolve("important");

    static {
        // Verzeichnisse erstellen
        try {
            Files.createDirectories(BACKUP_DIR);
            Files.createDirectories(LOG_DIR);
        } catch (IOException e) {
            System.err.println("Failed to create directories: " + e.getMessage());
            System.exit(1);
        }
    }

    public static void main(String[] args) {
        DbMaintainer maintainer = new DbMaintainer();
        try {
            maintainer.runCycle();
        } catch (Exception e) {
            maintainer.getLogger().error("CRITICAL ERROR: " + e.getMessage());
            System.exit(1);
        }
    }

    private Logger logger;

    public DbMaintainer() {
        this.logger = new Logger();
    }

    public Logger getLogger() {
        return logger;
    }

    /**
     * Einfacher Logger mit Datei-Ausgabe
     */
    static class Logger {
        private Path logFile;

        public Logger() {
            String today = LocalDateTime.now().format(DateTimeFormatter.ofPattern("yyyy-MM-dd"));
            this.logFile = LOG_DIR.resolve(today + ".log");
        }

        public void log(String level, String message) {
            String timestamp = LocalDateTime.now().format(DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm:ss"));
            String line = "[" + timestamp + "] [" + level + "] " + message;
            System.out.println(line);
            try (PrintWriter writer = new PrintWriter(new FileWriter(logFile.toFile(), true))) {
                writer.println(line);
            } catch (IOException e) {
                System.err.println("Failed to write to log file: " + e.getMessage());
            }
        }

        public void info(String msg) { log("INFO", msg); }
        public void warn(String msg) { log("WARN", msg); }
        public void error(String msg) { log("ERROR", msg); }
    }

    private static class State {
        public String lastCheck;
        public String lastBackup;
        public String lastTreeUpdate;
        public Map<String, String> fileHashes;

        public State() {
            this.fileHashes = new HashMap<>();
        }
    }

    private Path stateFile = DB_DIR.resolve("maintainer_state.json");
    private int retentionDays = 3; // 3 Tage Backup-Aufbewahrung

    /**
     * Lädt letzten Check-Zustand
     */
    private State loadState() {
        if (Files.exists(stateFile)) {
            try (BufferedReader reader = Files.newBufferedReader(stateFile)) {
                StringBuilder content = new StringBuilder();
                String line;
                while ((line = reader.readLine()) != null) {
                    content.append(line);
                }
                
                // Simple JSON parsing (manual approach since we avoid external libraries)
                String json = content.toString();
                State state = new State();
                
                if (json.contains("\"last_check\"")) {
                    int start = json.indexOf("\"last_check\"") + 14;
                    int end = json.indexOf("\"", start);
                    state.lastCheck = json.substring(start, end);
                }
                
                if (json.contains("\"last_backup\"")) {
                    int start = json.indexOf("\"last_backup\"") + 15;
                    int end = json.indexOf("\"", start);
                    state.lastBackup = json.substring(start, end);
                }
                
                if (json.contains("\"last_tree_update\"")) {
                    int start = json.indexOf("\"last_tree_update\"") + 20;
                    int end = json.indexOf("\"", start);
                    state.lastTreeUpdate = json.substring(start, end);
                }
                
                if (json.contains("\"file_hashes\"")) {
                    int start = json.indexOf("\"file_hashes\"") + 15;
                    int end = json.lastIndexOf("}");
                    String hashesSection = json.substring(start, end + 1);
                    // Very basic parsing - assumes simple key-value pairs
                    String[] entries = hashesSection.replace("{", "").replace("}", "").split(",");
                    for (String entry : entries) {
                        if (entry.trim().isEmpty()) continue;
                        String[] parts = entry.split(":");
                        if (parts.length >= 2) {
                            String key = parts[0].trim().replace("\"", "");
                            String value = parts[1].trim().replace("\"", "");
                            state.fileHashes.put(key, value);
                        }
                    }
                }
                
                return state;
            } catch (IOException e) {
                logger.error("Failed to load state: " + e.getMessage());
            }
        }
        return new State();
    }

    /**
     * Speichert aktuellen Zustand
     */
    private void saveState(State state) {
        try (PrintWriter writer = new PrintWriter(Files.newOutputStream(stateFile))) {
            writer.println("{");
            writer.println("  \"last_check\": \"" + (state.lastCheck != null ? state.lastCheck : "") + "\",");
            writer.println("  \"last_backup\": \"" + (state.lastBackup != null ? state.lastBackup : "") + "\",");
            writer.println("  \"last_tree_update\": \"" + (state.lastTreeUpdate != null ? state.lastTreeUpdate : "") + "\",");
            writer.println("  \"file_hashes\": {");
            for (Map.Entry<String, String> entry : state.fileHashes.entrySet()) {
                writer.println("    \"" + entry.getKey() + "\": \"" + entry.getValue() + "\",");
            }
            writer.println("  }");
            writer.println("}");
        } catch (IOException e) {
            logger.error("Failed to save state: " + e.getMessage());
        }
    }

    /**
     * Berechnet MD5-Hash einer Datei
     */
    private String getFileHash(Path filepath) {
        try {
            MessageDigest md = MessageDigest.getInstance("MD5");
            try (InputStream is = Files.newInputStream(filepath);
                 BufferedInputStream bis = new BufferedInputStream(is)) {
                byte[] buffer = new byte[8192];
                int bytesRead;
                while ((bytesRead = bis.read(buffer)) != -1) {
                    md.update(buffer, 0, bytesRead);
                }
            }
            byte[] digest = md.digest();
            StringBuilder sb = new StringBuilder();
            for (byte b : digest) {
                sb.append(String.format("%02x", b));
            }
            return sb.toString();
        } catch (NoSuchAlgorithmException | IOException e) {
            return null;
        }
    }

    /**
     * Führt tree -a -L 6 auf workspace aus und gibt Ergebnis zurück
     */
    private String runTreeCommand() {
        try {
            ProcessBuilder pb = new ProcessBuilder("tree", "-a", "-L", "6", WORKSPACE.toString());
            Process process = pb.start();
            
            if (!process.waitFor(60, TimeUnit.SECONDS)) {
                process.destroyForcibly();
                logger.error("tree command timed out");
                return null;
            }
            
            if (process.exitValue() == 0) {
                logger.info("tree -a -L 6 erfolgreich ausgeführt");
                return new String(process.getInputStream().readAllBytes());
            } else {
                String error = new String(process.getErrorStream().readAllBytes());
                logger.error("tree command fehlgeschlagen: " + error);
                return null;
            }
        } catch (Exception e) {
            logger.error("tree command Exception: " + e.getMessage());
            return null;
        }
    }

    /**
     * Schreibt tree-output in important/openclaw-tree.txt
     */
    private boolean updateTreeFile(String treeOutput) {
        if (treeOutput == null || treeOutput.isEmpty()) {
            return false;
        }

        Path treeFile = IMPORTANT_DIR.resolve("openclaw-tree.txt");

        String header = "# OpenClaw Workspace Tree\n" +
                       "# Generiert: " + LocalDateTime.now().toString() + "\n" +
                       "# Befehl: tree -a -L 6 " + WORKSPACE.toString() + "\n" +
                       "# Diese Datei wird automatisch von db-maintainer aktualisiert\n\n";

        try {
            Files.createDirectories(IMPORTANT_DIR);
            try (PrintWriter writer = new PrintWriter(Files.newOutputStream(treeFile))) {
                writer.print(header);
                writer.print(treeOutput);
            }
            logger.info("openclaw-tree.txt aktualisiert: " + treeFile.toString());
            return true;
        } catch (IOException e) {
            logger.error("Fehler beim Schreiben von openclaw-tree.txt: " + e.getMessage());
            return false;
        }
    }

    /**
     * Scannt alle .md Dateien auf Änderungen
     */
    private List<Map<String, Object>> scanDocumentations() {
        List<Map<String, Object>> docs = new ArrayList<>();
        
        try {
            Files.walk(WORKSPACE)
                .filter(Files::isRegularFile)
                .filter(path -> path.toString().endsWith(".md"))
                .filter(path -> !path.toString().contains("db/backups"))
                .filter(path -> !path.toString().contains("node_modules"))
                .forEach(path -> {
                    try {
                        Map<String, Object> doc = new HashMap<>();
                        doc.put("path", WORKSPACE.relativize(path).toString());
                        doc.put("hash", getFileHash(path));
                        doc.put("mtime", Files.getLastModifiedTime(path).toMillis());
                        docs.add(doc);
                    } catch (IOException e) {
                        logger.error("Error scanning file " + path + ": " + e.getMessage());
                    }
                });
        } catch (IOException e) {
            logger.error("Error walking workspace: " + e.getMessage());
        }
        
        return docs;
    }

    /**
     * Prüft auf Änderungen seit letztem Lauf
     */
    private Map<String, Object> checkForChanges() {
        State state = loadState();
        List<Map<String, Object>> currentDocs = scanDocumentations();

        List<String> changes = new ArrayList<>();
        Map<String, String> currentHashes = new HashMap<>();

        for (Map<String, Object> doc : currentDocs) {
            String path = (String) doc.get("path");
            String hash = (String) doc.get("hash");
            currentHashes.put(path, hash);

            if (!state.fileHashes.containsKey(path)) {
                changes.add("NEW: " + path);
            } else if (!state.fileHashes.get(path).equals(hash)) {
                changes.add("CHANGED: " + path);
            }
        }

        // Prüfe auf gelöschte Dateien
        for (String oldPath : state.fileHashes.keySet()) {
            if (!currentHashes.containsKey(oldPath)) {
                changes.add("DELETED: " + oldPath);
            }
        }

        Map<String, Object> result = new HashMap<>();
        result.put("changes", changes);
        result.put("currentHashes", currentHashes);
        return result;
    }

    /**
     * Führt DB-Update-Scripts aus
     */
    private boolean updateDatabases() {
        try {
            ProcessBuilder pb = new ProcessBuilder("python3", 
                WORKSPACE.resolve("scripts").resolve("update_docs_db.py").toString());
            Process process = pb.start();
            
            if (!process.waitFor(60, TimeUnit.SECONDS)) {
                process.destroyForcibly();
                logger.error("DB update timed out");
                return false;
            }
            
            if (process.exitValue() == 0) {
                logger.info("docs.db aktualisiert");
                return true;
            } else {
                String error = new String(process.getErrorStream().readAllBytes());
                logger.error("DB-Update fehlgeschlagen: " + error);
                return false;
            }
        } catch (Exception e) {
            logger.error("DB-Update Exception: " + e.getMessage());
            return false;
        }
    }

    /**
     * Führt tree_indexer_v2.py aus
     */
    private boolean updateTreeDbV2() {
        try {
            ProcessBuilder pb = new ProcessBuilder("python3", 
                WORKSPACE.resolve("scripts").resolve("tree_indexer_v2.py").toString());
            Process process = pb.start();
            
            if (!process.waitFor(120, TimeUnit.SECONDS)) {
                process.destroyForcibly();
                logger.error("Tree DB v2 update timed out");
                return false;
            }
            
            if (process.exitValue() == 0) {
                logger.info("tree.db v2 aktualisiert");
                return true;
            } else {
                String error = new String(process.getErrorStream().readAllBytes());
                logger.error("Tree-DB v2 fehlgeschlagen: " + error);
                return false;
            }
        } catch (Exception e) {
            logger.error("Tree-DB v2 Exception: " + e.getMessage());
            return false;
        }
    }

    /**
     * Erstellt Backup beider Datenbanken
     */
    private String createBackup() throws IOException {
        String timestamp = LocalDateTime.now().format(DateTimeFormatter.ofPattern("yyyy-MM-dd_HH-mm"));

        for (String dbName : new String[]{"docs.db", "tree.db"}) {
            Path source = DB_DIR.resolve(dbName);
            if (Files.exists(source)) {
                String backupName = timestamp + "_" + dbName + ".bak";
                Path backupPath = BACKUP_DIR.resolve(backupName);
                Files.copy(source, backupPath, StandardCopyOption.REPLACE_EXISTING);
                logger.info("Backup erstellt: " + backupName);
            }
        }

        return timestamp;
    }

    /**
     * Löscht Backups älter als 3 Tage
     */
    private void cleanupOldBackups() {
        LocalDateTime cutoff = LocalDateTime.now().minusDays(retentionDays);
        int deleted = 0;

        for (String dbName : new String[]{"docs.db", "tree.db"}) {
            try {
                Files.list(BACKUP_DIR)
                    .filter(path -> path.toString().endsWith("_" + dbName + ".bak"))
                    .forEach(backup -> {
                        try {
                            // Extrahiere Datum aus Filename (Format: YYYY-MM-DD_HH-MM)
                            String fileName = backup.getFileName().toString();
                            String[] parts = fileName.split("_");
                            if (parts.length >= 2) {
                                String dateStr = parts[0];
                                String timeStr = parts[1];
                                LocalDateTime backupTime = LocalDateTime.parse(dateStr + "T" + timeStr.replace("-", ":"));
                                
                                if (backupTime.isBefore(cutoff)) {
                                    Files.delete(backup);
                                    deleted++;
                                    logger.info("Altes Backup gelöscht: " + fileName);
                                }
                            }
                        } catch (Exception e) {
                            logger.warn("Konnte Backup-Datum nicht parsen: " + backup.getFileName());
                        }
                    });
            } catch (IOException e) {
                logger.error("Error listing backups: " + e.getMessage());
            }
        }

        if (deleted == 0) {
            logger.info("Keine alten Backups zum Löschen");
        } else {
            logger.info(deleted + " alte Backups gelöscht (< 3 Tage)");
        }
    }

    /**
     * Ein kompletter Wartungszyklus
     */
    public void runCycle() throws IOException {
        logger.info("============================================================");
        logger.info("DB MAINTAINER CYCLE START");
        logger.info("============================================================");

        State state = loadState();

        // 1. Tree-Befehl ausführen und in openclaw-tree.txt schreiben
        logger.info("Führe tree -a -L 8 aus...");
        String treeOutput = runTreeCommand();
        if (treeOutput != null) {
            updateTreeFile(treeOutput);
            state.lastTreeUpdate = LocalDateTime.now().toString();
        }

        // 2. tree.db aktualisieren (intern v2)
        logger.info("Aktualisiere tree.db v2...");
        updateTreeDbV2();

        // 3. Änderungen prüfen
        logger.info("Prüfe auf Dokumentations-Änderungen...");
        Map<String, Object> changesResult = checkForChanges();
        @SuppressWarnings("unchecked")
        List<String> changes = (List<String>) changesResult.get("changes");
        @SuppressWarnings("unchecked")
        Map<String, String> currentHashes = (Map<String, String>) changesResult.get("currentHashes");

        if (!changes.isEmpty()) {
            logger.info(changes.size() + " Änderungen gefunden:");
            int count = 0;
            for (String change : changes) {
                if (count++ < 10) {
                    logger.info("  - " + change);
                }
            }
            if (changes.size() > 10) {
                logger.info("  ... und " + (changes.size() - 10) + " weitere");
            }

            // 4. docs.db aktualisieren
            logger.info("Aktualisiere docs.db...");
            if (updateDatabases()) {
                state.lastCheck = LocalDateTime.now().toString();
                state.fileHashes = currentHashes;
            }
        } else {
            logger.info("Keine Dokumentations-Änderungen gefunden");
        }

        // 5. Prüfe ob Backup fällig (stündlich)
        boolean doBackup = false;
        if (state.lastBackup != null && !state.lastBackup.isEmpty()) {
            LocalDateTime lastBackupTime = LocalDateTime.parse(state.lastBackup);
            doBackup = LocalDateTime.now().minusHours(1).isAfter(lastBackupTime);
        } else {
            doBackup = true;
        }

        if (doBackup) {
            logger.info("Erstelle stündliches Backup...");
            String timestamp = createBackup();
            state.lastBackup = LocalDateTime.now().toString();

            // 6. Alte Backups aufräumen (3 Tage Retention)
            logger.info("Räume alte Backups auf (3 Tage Retention)...");
            cleanupOldBackups();
        } else {
            logger.info("Backup nicht nötig (letztes < 1h)");
        }

        saveState(state);

        logger.info("============================================================");
        logger.info("DB MAINTAINER CYCLE END");
        logger.info("============================================================");
    }
}
