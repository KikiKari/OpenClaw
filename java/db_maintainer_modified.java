// abstraction-provenance: {"artifact_sha256": "6bdeb80c0afc69bdfe07518df66ec20a13a2f82bc85aacc4e0bf3854632ccbda", "source_sha256": "28dc4d8a4fae9b52f4c819847295d39a8cb5619addbeacc425d2c9f4a32fa1c9", "target_language": "java"}
// db_maintainer_modified.py — portiert nach java
// Quelle: python, OpenClaw@gateway2:db_maintainer_modified.py
// auch in: OpenClaw@gateway2:db_maintainer_fixed.py
// auch in: OpenClaw@gateway2:skills/db-maintainer/scripts/db_maintainer.py
// Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.nio.file.*;
import java.nio.file.attribute.BasicFileAttributes;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.time.*;
import java.time.format.DateTimeFormatter;
import java.util.*;
import java.util.stream.Collectors;

public class DatabaseMaintainerModified {

    private static final Path WORKSPACE = Paths.get("/home/openclaw/.openclaw/workspace");
    private static final Path DB_DIR = WORKSPACE.resolve("db");
    private static final Path BACKUP_DIR = DB_DIR.resolve("backups");
    private static final Path LOG_DIR = WORKSPACE.resolve("logs").resolve("db-maintainer");
    private static final Path IMPORTANT_DIR = WORKSPACE.resolve("important");

    private static final int RETENTION_DAYS = 3;

    static {
        try {
            Files.createDirectories(BACKUP_DIR);
            Files.createDirectories(LOG_DIR);
        } catch (IOException e) {
            System.err.println("Fehler beim Erstellen der Verzeichnisse: " + e.getMessage());
        }
    }

    private static class Logger {
        private final Path logFile;

        public Logger() {
            String today = LocalDate.now().format(DateTimeFormatter.ofPattern("yyyy-MM-dd"));
            this.logFile = LOG_DIR.resolve(today + ".log");
        }

        private void log(String level, String message) {
            String timestamp = LocalDateTime.now().format(DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm:ss"));
            String line = String.format("[%s] [%s] %s", timestamp, level, message);
            System.out.println(line);
            try (BufferedWriter writer = Files.newBufferedWriter(logFile, StandardOpenOption.CREATE, StandardOpenOption.APPEND)) {
                writer.write(line);
                writer.newLine();
            } catch (IOException e) {
                System.err.println("Fehler beim Schreiben des Log-Eintrags: " + e.getMessage());
            }
        }

        public void info(String msg) { log("INFO", msg); }
        public void warn(String msg) { log("WARN", msg); }
        public void error(String msg) { log("ERROR", msg); }
    }

    private static class MaintainerState {
        private String lastCheck;
        private String lastBackup;
        private String lastTreeUpdate;
        private Map<String, String> fileHashes = new HashMap<>();

        public String getLastCheck() { return lastCheck; }
        public void setLastCheck(String lastCheck) { this.lastCheck = lastCheck; }

        public String getLastBackup() { return lastBackup; }
        public void setLastBackup(String lastBackup) { this.lastBackup = lastBackup; }

        public String getLastTreeUpdate() { return lastTreeUpdate; }
        public void setLastTreeUpdate(String lastTreeUpdate) { this.lastTreeUpdate = lastTreeUpdate; }

        public Map<String, String> getFileHashes() { return fileHashes; }
        public void setFileHashes(Map<String, String> fileHashes) { this.fileHashes = fileHashes; }
    }

    private final Logger logger;
    private final Path stateFile;

    public DatabaseMaintainerModified() {
        this.logger = new Logger();
        this.stateFile = DB_DIR.resolve("maintainer_state.json");
    }

    private MaintainerState loadState() {
        MaintainerState state = new MaintainerState();
        if (Files.exists(stateFile)) {
            try {
                String content = new String(Files.readAllBytes(stateFile));
                // Einfache JSON-Parsing-Logik (ohne externe Bibliothek)
                state = parseState(content);
            } catch (IOException e) {
                logger.error("Fehler beim Laden des Status: " + e.getMessage());
            }
        }
        return state;
    }

    private MaintainerState parseState(String json) {
        MaintainerState state = new MaintainerState();
        try {
            // Einfaches JSON-Parsing für die benötigten Felder
            json = json.replaceAll("\\s+", " ").trim();
            if (json.startsWith("{")) json = json.substring(1);
            if (json.endsWith("}")) json = json.substring(0, json.length() - 1);

            // Parse fileHashes
            int fileHashesStart = json.indexOf("\"fileHashes\":{");
            if (fileHashesStart >= 0) {
                int fileHashesEnd = findMatchingBrace(json, fileHashesStart + "\"fileHashes\":{".length());
                String fileHashesStr = json.substring(fileHashesStart + "\"fileHashes\":{".length(), fileHashesEnd);
                state.setFileHashes(parseFileHashes(fileHashesStr));
            }

            // Parse andere Felder
            state.setLastCheck(extractStringField(json, "lastCheck"));
            state.setLastBackup(extractStringField(json, "lastBackup"));
            state.setLastTreeUpdate(extractStringField(json, "lastTreeUpdate"));
        } catch (Exception e) {
            logger.error("Fehler beim Parsen des JSON: " + e.getMessage());
        }
        return state;
    }

    private String extractStringField(String json, String fieldName) {
        int idx = json.indexOf("\"" + fieldName + "\"");
        if (idx < 0) return null;
        int start = json.indexOf("\"", idx + fieldName.length() + 2);
        if (start < 0) return null;
        int end = json.indexOf("\"", start + 1);
        if (end < 0) return null;
        return json.substring(start + 1, end);
    }

    private Map<String, String> parseFileHashes(String fileHashesStr) {
        Map<String, String> hashes = new HashMap<>();
        String[] entries = fileHashesStr.split(",");
        for (String entry : entries) {
            entry = entry.trim();
            if (entry.isEmpty()) continue;
            int colonIdx = entry.indexOf(":");
            if (colonIdx > 0) {
                String key = entry.substring(0, colonIdx).trim();
                String value = entry.substring(colonIdx + 1).trim();
                // Entferne Anführungszeichen
                if (key.startsWith("\"") && key.endsWith("\"")) key = key.substring(1, key.length() - 1);
                if (value.startsWith("\"") && value.endsWith("\"")) value = value.substring(1, value.length() - 1);
                hashes.put(key, value);
            }
        }
        return hashes;
    }

    private int findMatchingBrace(String json, int start) {
        int depth = 1;
        for (int i = start; i < json.length(); i++) {
            char c = json.charAt(i);
            if (c == '{') depth++;
            else if (c == '}') {
                depth--;
                if (depth == 0) return i;
            }
        }
        return json.length();
    }

    private void saveState(MaintainerState state) {
        try (BufferedWriter writer = Files.newBufferedWriter(stateFile, StandardOpenOption.CREATE, StandardOpenOption.TRUNCATE_EXISTING)) {
            writer.write("{\n");
            writer.write("  \"last_check\": \"" + (state.getLastCheck() != null ? state.getLastCheck() : "") + "\",\n");
            writer.write("  \"last_backup\": \"" + (state.getLastBackup() != null ? state.getLastBackup() : "") + "\",\n");
            writer.write("  \"last_tree_update\": \"" + (state.getLastTreeUpdate() != null ? state.getLastTreeUpdate() : "") + "\",\n");
            writer.write("  \"file_hashes\": {\n");
            Map<String, String> hashes = state.getFileHashes();
            List<String> sortedKeys = new ArrayList<>(hashes.keySet());
            Collections.sort(sortedKeys);
            for (int i = 0; i < sortedKeys.size(); i++) {
                String key = sortedKeys.get(i);
                String value = hashes.get(key);
                writer.write("    \"" + key + "\": \"" + value + "\"");
                if (i < sortedKeys.size() - 1) writer.write(",");
                writer.write("\n");
            }
            writer.write("  }\n");
            writer.write("}\n");
        } catch (IOException e) {
            logger.error("Fehler beim Speichern des Status: " + e.getMessage());
        }
    }

    private String getFileHash(Path filepath) {
        try {
            MessageDigest md = MessageDigest.getInstance("MD5");
            byte[] fileBytes = Files.readAllBytes(filepath);
            byte[] digest = md.digest(fileBytes);
            StringBuilder hexString = new StringBuilder();
            for (byte b : digest) {
                String hex = Integer.toHexString(0xff & b);
                if (hex.length() == 1) hexString.append('0');
                hexString.append(hex);
            }
            return hexString.toString();
        } catch (IOException | NoSuchAlgorithmException e) {
            return null;
        }
    }

    private String runTreeCommand() {
        try {
            ProcessBuilder pb = new ProcessBuilder("tree", "-a", "-L", "6", WORKSPACE.toString());
            pb.redirectErrorStream(true);
            Process process = pb.start();
            StringBuilder output = new StringBuilder();
            try (BufferedReader reader = new BufferedReader(new InputStreamReader(process.getInputStream()))) {
                String line;
                while ((line = reader.readLine()) != null) {
                    output.append(line).append("\n");
                }
            }
            int exitCode = process.waitFor();
            if (exitCode == 0) {
                logger.info("tree -a -L 6 erfolgreich ausgeführt");
                return output.toString();
            } else {
                logger.error("tree command fehlgeschlagen: " + output.toString());
                return null;
            }
        } catch (IOException | InterruptedException e) {
            logger.error("tree command Exception: " + e.getMessage());
            return null;
        }
    }

    private boolean updateTreeFile(String treeOutput) {
        if (treeOutput == null) return false;

        Path treeFile = IMPORTANT_DIR.resolve("openclaw-tree.txt");
        String header = "# OpenClaw Workspace Tree\n" +
                "# Generiert: " + LocalDateTime.now().format(DateTimeFormatter.ISO_LOCAL_DATE_TIME) + "\n" +
                "# Befehl: tree -a -L 6 " + WORKSPACE + "\n" +
                "# Diese Datei wird automatisch von db-maintainer aktualisiert\n\n";

        try (BufferedWriter writer = Files.newBufferedWriter(treeFile, StandardOpenOption.CREATE, StandardOpenOption.TRUNCATE_EXISTING)) {
            writer.write(header);
            writer.write(treeOutput);
            logger.info("openclaw-tree.txt aktualisiert: " + treeFile);
            return true;
        } catch (IOException e) {
            logger.error("Fehler beim Schreiben von openclaw-tree.txt: " + e.getMessage());
            return false;
        }
    }

    private List<Map<String, Object>> scanDocumentations() {
        List<Map<String, Object>> docs = new ArrayList<>();

        try {
            Files.walkFileTree(WORKSPACE, new SimpleFileVisitor<Path>() {
                @Override
                public FileVisitResult visitFile(Path file, BasicFileAttributes attrs) {
                    String fileName = file.getFileName().toString();
                    if (fileName.endsWith(".md") && !Files.isSymbolicLink(file)) {
                        String relativePath = WORKSPACE.relativize(file).toString();
                        if (!relativePath.contains("db/backups") && !relativePath.contains("node_modules")) {
                            Map<String, Object> doc = new HashMap<>();
                            doc.put("path", relativePath);
                            doc.put("hash", getFileHash(file));
                            try {
                                doc.put("mtime", Files.getLastModifiedTime(file).toMillis());
                            } catch (IOException e) {
                                doc.put("mtime", 0L);
                            }
                            docs.add(doc);
                        }
                    }
                    return FileVisitResult.CONTINUE;
                }
            });
        } catch (IOException e) {
            logger.error("Fehler beim Scannen der Dokumentationen: " + e.getMessage());
        }

        return docs;
    }

    private Map<String, String> checkForChanges(MaintainerState state) {
        List<Map<String, Object>> currentDocs = scanDocumentations();
        Map<String, String> currentHashes = new HashMap<>();

        for (Map<String, Object> doc : currentDocs) {
            String path = (String) doc.get("path");
            String hash = (String) doc.get("hash");
            currentHashes.put(path, hash);
        }

        // Prüfe auf Änderungen
        for (Map.Entry<String, String> entry : currentHashes.entrySet()) {
            String path = entry.getKey();
            String currentHash = entry.getValue();
            Map<String, String> oldHashes = state.getFileHashes();
            if (!oldHashes.containsKey(path)) {
                logger.info("NEW: " + path);
            } else if (!oldHashes.get(path).equals(currentHash)) {
                logger.info("CHANGED: " + path);
            }
        }

        // Prüfe auf gelöschte Dateien
        for (String oldPath : state.getFileHashes().keySet()) {
            if (!currentHashes.containsKey(oldPath)) {
                logger.info("DELETED: " + oldPath);
            }
        }

        return currentHashes;
    }

    private boolean updateDatabases() {
        try {
            ProcessBuilder pb = new ProcessBuilder("python3", WORKSPACE.resolve("scripts/update_docs_db.py").toString());
            pb.redirectErrorStream(true);
            Process process = pb.start();
            StringBuilder output = new StringBuilder();
            try (BufferedReader reader = new BufferedReader(new InputStreamReader(process.getInputStream()))) {
                String line;
                while ((line = reader.readLine()) != null) {
                    output.append(line).append("\n");
                }
            }
            int exitCode = process.waitFor();
            if (exitCode == 0) {
                logger.info("docs.db aktualisiert");
                return true;
            } else {
                logger.error("DB-Update fehlgeschlagen: " + output.toString());
                return false;
            }
        } catch (IOException | InterruptedException e) {
            logger.error("DB-Update Exception: " + e.getMessage());
            return false;
        }
    }

    private boolean updateTreeDbV2() {
        try {
            ProcessBuilder pb = new ProcessBuilder("python3", WORKSPACE.resolve("scripts/tree_indexer_v2.py").toString());
            pb.redirectErrorStream(true);
            Process process = pb.start();
            StringBuilder output = new StringBuilder();
            try (BufferedReader reader = new BufferedReader(new InputStreamReader(process.getInputStream()))) {
                String line;
                while ((line = reader.readLine()) != null) {
                    output.append(line).append("\n");
                }
            }
            int exitCode = process.waitFor();
            if (exitCode == 0) {
                logger.info("tree.db v2 aktualisiert");
                return true;
            } else {
                logger.error("Tree-DB v2 fehlgeschlagen: " + output.toString());
                return false;
            }
        } catch (IOException | InterruptedException e) {
            logger.error("Tree-DB v2 Exception: " + e.getMessage());
            return false;
        }
    }

    private String createBackup() {
        String timestamp = LocalDateTime.now().format(DateTimeFormatter.ofPattern("yyyy-MM-dd_HH-mm"));

        for (String dbName : new String[]{"docs.db", "tree.db"}) {
            Path source = DB_DIR.resolve(dbName);
            if (Files.exists(source)) {
                String backupName = timestamp + "_" + dbName + ".bak";
                Path backupPath = BACKUP_DIR.resolve(backupName);
                try {
                    Files.copy(source, backupPath, StandardCopyOption.REPLACE_EXISTING);
                    logger.info("Backup erstellt: " + backupName);
                } catch (IOException e) {
                    logger.error("Fehler beim Erstellen des Backups " + backupName + ": " + e.getMessage());
                }
            }
        }

        return timestamp;
    }

    private void cleanupOldBackups() {
        LocalDate cutoff = LocalDate.now().minusDays(RETENTION_DAYS);
        int deleted = 0;

        for (String dbName : new String[]{"docs.db", "tree.db"}) {
            try (DirectoryStream<Path> stream = Files.newDirectoryStream(BACKUP_DIR, "*" + dbName + ".bak")) {
                for (Path backup : stream) {
                    String fileName = backup.getFileName().toString();
                    try {
                        String[] parts = fileName.split("_");
                        if (parts.length >= 2) {
                            String dateStr = parts[0];
                            String timeStr = parts[1].replace(".bak", "");
                            LocalDate backupDate = LocalDate.parse(dateStr, DateTimeFormatter.ofPattern("yyyy-MM-dd"));
                            if (backupDate.isBefore(cutoff)) {
                                Files.delete(backup);
                                deleted++;
                                logger.info("Altes Backup gelöscht: " + fileName);
                            }
                        }
                    } catch (Exception e) {
                        logger.warn("Konnte Backup-Datum nicht parsen: " + fileName);
                    }
                }
            } catch (IOException e) {
                logger.error("Fehler beim Aufräumen der Backups: " + e.getMessage());
            }
        }

        if (deleted == 0) {
            logger.info("Keine alten Backups zum Löschen");
        } else {
            logger.info(deleted + " alte Backups gelöscht (< 3 Tage)");
        }
    }

    public void runCycle() {
        logger.info("=".repeat(60));
        logger.info("DB MAINTAINER CYCLE START");
        logger.info("=".repeat(60));

        MaintainerState state = loadState();

        // 1. Tree-Befehl ausführen und in openclaw-tree.txt schreiben
        logger.info("Führe tree -a -L 6 aus...");
        String treeOutput = runTreeCommand();
        if (treeOutput != null) {
            if (updateTreeFile(treeOutput)) {
                state.setLastTreeUpdate(LocalDateTime.now().format(DateTimeFormatter.ISO_LOCAL_DATE_TIME));
            }
        }

        // 2. tree.db aktualisieren (intern v2)
        logger.info("Aktualisiere tree.db v2...");
        updateTreeDbV2();

        // 3. Änderungen prüfen
        logger.info("Prüfe auf Dokumentations-Änderungen...");
        Map<String, String> currentHashes = checkForChanges(state);

        // 4. docs.db aktualisieren
        logger.info("Aktualisiere docs.db...");
        if (updateDatabases()) {
            state.setLastCheck(LocalDateTime.now().format(DateTimeFormatter.ISO_LOCAL_DATE_TIME));
            state.setFileHashes(currentHashes);
        } else {
            logger.info("Keine Dokumentations-Änderungen gefunden");
        }

        // 5. Prüfe ob Backup fällig (stündlich)
        String lastBackup = state.getLastBackup();
        boolean doBackup = true;
        if (lastBackup != null && !lastBackup.isEmpty()) {
            try {
                LocalDateTime lastBackupTime = LocalDateTime.parse(lastBackup);
                doBackup = LocalDateTime.now().isAfter(lastBackupTime.plusHours(1));
            } catch (Exception e) {
                logger.warn("Konnte letzten Backup-Zeitpunkt nicht parsen: " + lastBackup);
            }
        }

        if (doBackup) {
            logger.info("Erstelle stündliches Backup...");
            createBackup();
            state.setLastBackup(LocalDateTime.now().format(DateTimeFormatter.ISO_LOCAL_DATE_TIME));

            // 6. Alte Backups aufräumen (3 Tage Retention)
            logger.info("Räume alte Backups auf (3 Tage Retention)...");
            cleanupOldBackups();
        } else {
            logger.info("Backup nicht nötig (letztes < 1h)");
        }

        saveState(state);

        logger.info("=".repeat(60));
        logger.info("DB MAINTAINER CYCLE END");
        logger.info("=".repeat(60));
    }

    public static void main(String[] args) {
        DatabaseMaintainerModified maintainer = new DatabaseMaintainerModified();
        try {
            maintainer.runCycle();
        } catch (Exception e) {
            maintainer.logger.error("CRITICAL ERROR: " + e.getMessage());
            System.exit(1);
        }
    }
}
