// abstraction-provenance: {"artifact_sha256": "74d871239f46b76b6f8d6e16261e425cd1cbb0825fda29fd26ee3b5284782f6c", "source_sha256": "5b380d1a67da5f2652bc4d722b5a632cc7d287de264a2e8af36a525e00d5a9ec", "target_language": "java"}
// db_maintainer_adapted.py — portiert nach java
// Quelle: python, OpenClaw@gateway2:db_maintainer_adapted.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.nio.file.*;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;
import java.time.temporal.ChronoUnit;
import java.util.*;
import java.util.concurrent.TimeUnit;
import java.util.stream.Collectors;
import java.util.stream.Stream;

/**
 * Database Maintainer Sub-Agent - Adapted for container
 * Automated database maintenance with 30min checks, hourly backups (3 days retention),
 * band tree command execution for important/openclaw-tree.txt
 */
public class DbMaintainerAdapted {
    
    // Use the actual workspace path inside container
    private static final Path WORKSPACE = Paths.get("/workspace/.openclaw/workspace");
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
        DatabaseMaintainer maintainer = new DatabaseMaintainer();
        try {
            maintainer.runCycle();
        } catch (Exception e) {
            maintainer.getLogger().error("CRITICAL ERROR: " + e.getMessage());
            System.exit(1);
        }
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
            try {
                Files.write(logFile, (line + "\n").getBytes(), StandardOpenOption.CREATE, StandardOpenOption.APPEND);
            } catch (IOException e) {
                System.err.println("Failed to write to log file: " + e.getMessage());
            }
        }
        
        public void info(String msg) { log("INFO", msg); }
        public void warn(String msg) { log("WARN", msg); }
        public void error(String msg) { log("ERROR", msg); }
    }
    
    static class DatabaseMaintainer {
        private Logger logger;
        private Path stateFile;
        private int retentionDays = 3; // 3 Tage Backup-Aufbewahrung
        
        public DatabaseMaintainer() {
            this.logger = new Logger();
            this.stateFile = DB_DIR.resolve("maintainer_state.json");
        }
        
        public Logger getLogger() {
            return logger;
        }
        
        /**
         * Lädt letzten Check-Zustand
         */
        @SuppressWarnings("unchecked")
        public Map<String, Object> loadState() {
            if (Files.exists(stateFile)) {
                try {
                    String content = new String(Files.readAllBytes(stateFile));
                    return new ObjectMapper().readValue(content, Map.class);
                } catch (IOException e) {
                    logger.error("Failed to read state file: " + e.getMessage());
                }
            }
            Map<String, Object> defaultState = new HashMap<>();
            defaultState.put("last_check", null);
            defaultState.put("last_backup", null);
            defaultState.put("last_tree_update", null);
            defaultState.put("file_hashes", new HashMap<String, String>());
            return defaultState;
        }
        
        /**
         * Speichert aktuellen Zustand
         */
        public void saveState(Map<String, Object> state) {
            try {
                String json = new ObjectMapper().writeValueAsString(state);
                Files.write(stateFile, json.getBytes(), StandardOpenOption.CREATE, StandardOpenOption.TRUNCATE_EXISTING);
            } catch (IOException e) {
                logger.error("Failed to save state: " + e.getMessage());
            }
        }
        
        /**
         * Berechnet MD5-Hash einer Datei
         */
        public String getFileHash(Path filepath) {
            try {
                MessageDigest md = MessageDigest.getInstance("MD5");
                byte[] data = Files.readAllBytes(filepath);
                byte[] hashBytes = md.digest(data);
                StringBuilder sb = new StringBuilder();
                for (byte b : hashBytes) {
                    sb.append(String.format("%02x", b));
                }
                return sb.toString();
            } catch (Exception e) {
                return null;
            }
        }
        
        /**
         * Führt tree -a -L 6 auf workspace aus und gibt Ergebnis zurück
         */
        public String runTreeCommand() {
            try {
                // First try to use system tree command
                Process process = new ProcessBuilder("tree", "-a", "-L", "6", WORKSPACE.toString())
                    .redirectErrorStream(true)
                    .start();
                
                boolean finished = process.waitFor(60, TimeUnit.SECONDS);
                if (!finished) {
                    process.destroyForcibly();
                    throw new RuntimeException("Process timed out");
                }
                
                if (process.exitValue() == 0) {
                    String output = new String(process.getInputStream().readAllBytes());
                    logger.info("tree -a -L 6 erfolgreich ausgeführt");
                    return output;
                } else {
                    String error = new String(process.getErrorStream().readAllBytes());
                    logger.warn("tree command fehlgeschlagen: " + error + ", fallback to Python implementation");
                    return pythonTree();
                }
            } catch (Exception e) {
                logger.warn("tree command nicht gefunden, verwende Python Implementation: " + e.getMessage());
                return pythonTree();
            }
        }
        
        /**
         * Python implementation of tree -a -L 6
         */
        private String pythonTree() {
            try {
                List<String> lines = new ArrayList<>();
                int maxDepth = 6;
                
                lines.add(WORKSPACE.getFileName().toString());
                walkDirectory(WORKSPACE, "", 0, lines, maxDepth);
                
                return String.join("\n", lines);
            } catch (Exception e) {
                logger.error("Python tree implementation failed: " + e.getMessage());
                return "Error generating tree: " + e.getMessage();
            }
        }
        
        private void walkDirectory(Path dirPath, String prefix, int depth, List<String> lines, int maxDepth) {
            if (depth > maxDepth) {
                return;
            }
            
            try (Stream<Path> stream = Files.list(dirPath).sorted(Comparator.comparing(path -> path.getFileName().toString().toLowerCase()))) {
                List<Path> entries = stream.collect(Collectors.toList());
                
                for (int i = 0; i < entries.size(); i++) {
                    Path entry = entries.get(i);
                    boolean isLast = i == entries.size() - 1;
                    String connector = isLast ? "└── " : "├── ";
                    lines.add(prefix + connector + entry.getFileName().toString());
                    
                    if (Files.isDirectory(entry) && depth < maxDepth) {
                        String extension = isLast ? "    " : "│   ";
                        walkDirectory(entry, prefix + extension, depth + 1, lines, maxDepth);
                    }
                }
            } catch (IOException e) {
                lines.add(prefix + "└── [Permission Denied]");
            }
        }
        
        /**
         * Schreibt tree-output in important/openclaw-tree.txt
         */
        public boolean updateTreeFile(String treeOutput) {
            if (treeOutput == null || treeOutput.isEmpty()) {
                return false;
            }
            
            Path treeFile = IMPORTANT_DIR.resolve("openclaw-tree.txt");
            
            // Header mit Timestamp
            String header = "# OpenClaw Workspace Tree\n" +
                           "# Generiert: " + LocalDateTime.now().toString() + "\n" +
                           "# Befehl: tree -a -L 6 " + WORKSPACE.toString() + "\n" +
                           "# Diese Datei wird automatisch von db-maintainer aktualisiert\n\n";
            
            try {
                Files.write(treeFile, (header + treeOutput).getBytes(), 
                           StandardOpenOption.CREATE, StandardOpenOption.TRUNCATE_EXISTING);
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
        public List<Map<String, Object>> scanDocumentations() {
            List<Map<String, Object>> docs = new ArrayList<>();
            
            try {
                // Search for *.md files
                try (Stream<Path> stream1 = Files.walk(WORKSPACE, 1)) {
                    List<Path> mdFiles1 = stream1.filter(p -> p.toString().endsWith(".md")).collect(Collectors.toList());
                    for (Path mdFile : mdFiles1) {
                        if (Files.isRegularFile(mdFile) && !Files.isSymbolicLink(mdFile)) {
                            if (!mdFile.toString().contains("db/backups") && !mdFile.toString().contains("node_modules")) {
                                Map<String, Object> doc = new HashMap<>();
                                doc.put("path", WORKSPACE.relativize(mdFile).toString());
                                doc.put("hash", getFileHash(mdFile));
                                doc.put("mtime", Files.getLastModifiedTime(mdFile).toMillis());
                                docs.add(doc);
                            }
                        }
                    }
                }
                
                // Search for **/*.md files (recursive)
                try (Stream<Path> stream2 = Files.walk(WORKSPACE)) {
                    List<Path> mdFiles2 = stream2.filter(p -> p.toString().endsWith(".md")).collect(Collectors.toList());
                    for (Path mdFile : mdFiles2) {
                        if (Files.isRegularFile(mdFile) && !Files.isSymbolicLink(mdFile)) {
                            if (!mdFile.toString().contains("db/backups") && !mdFile.toString().contains("node_modules")) {
                                String relativePath = WORKSPACE.relativize(mdFile).toString();
                                // Avoid duplicates
                                boolean exists = docs.stream().anyMatch(doc -> doc.get("path").equals(relativePath));
                                if (!exists) {
                                    Map<String, Object> doc = new HashMap<>();
                                    doc.put("path", relativePath);
                                    doc.put("hash", getFileHash(mdFile));
                                    doc.put("mtime", Files.getLastModifiedTime(mdFile).toMillis());
                                    docs.add(doc);
                                }
                            }
                        }
                    }
                }
            } catch (IOException e) {
                logger.error("Error scanning documentations: " + e.getMessage());
            }
            
            return docs;
        }
        
        /**
         * Prüft auf Änderungen seit letztem Lauf
         */
        public Map<String, Object> checkForChanges() {
            Map<String, Object> state = loadState();
            List<Map<String, Object>> currentDocs = scanDocumentations();
            
            List<String> changes = new ArrayList<>();
            Map<String, String> currentHashes = new HashMap<>();
            
            @SuppressWarnings("unchecked")
            Map<String, String> fileHashes = (Map<String, String>) state.getOrDefault("file_hashes", new HashMap<>());
            
            for (Map<String, Object> doc : currentDocs) {
                String path = (String) doc.get("path");
                String hash = (String) doc.get("hash");
                currentHashes.put(path, hash);
                
                if (!fileHashes.containsKey(path)) {
                    changes.add("NEW: " + path);
                } else if (!fileHashes.get(path).equals(hash)) {
                    changes.add("CHANGED: " + path);
                }
            }
            
            // Prüfe auf gelöschte Dateien
            for (String oldPath : fileHashes.keySet()) {
                if (!currentHashes.containsKey(oldPath)) {
                    changes.add("DELETED: " + oldPath);
                }
            }
            
            Map<String, Object> result = new HashMap<>();
            result.put("changes", changes);
            result.put("current_hashes", currentHashes);
            return result;
        }
        
        /**
         * Führt DB-Update-Scripts aus
         */
        public boolean updateDatabases() {
            try {
                Process process = new ProcessBuilder("python3", 
                    WORKSPACE.resolve("scripts").resolve("update_docs_db.py").toString())
                    .redirectErrorStream(true)
                    .start();
                
                boolean finished = process.waitFor(60, TimeUnit.SECONDS);
                if (!finished) {
                    process.destroyForcibly();
                    throw new RuntimeException("Process timed out");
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
        public boolean updateTreeDbV2() {
            try {
                Process process = new ProcessBuilder("python3",
                    WORKSPACE.resolve("scripts").resolve("tree_indexer_v2.py").toString())
                    .redirectErrorStream(true)
                    .start();
                
                boolean finished = process.waitFor(120, TimeUnit.SECONDS);
                if (!finished) {
                    process.destroyForcibly();
                    throw new RuntimeException("Process timed out");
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
        public String createBackup() throws IOException {
            String timestamp = LocalDateTime.now().format(DateTimeFormatter.ofPattern("yyyy-MM-dd_HH-mm"));
            
            for (String dbName : Arrays.asList("docs.db", "tree.db")) {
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
        public void cleanupOldBackups() {
            LocalDateTime cutoff = LocalDateTime.now().minusDays(retentionDays);
            int deleted = 0;
            
            for (String dbName : Arrays.asList("docs.db", "tree.db")) {
                try (Stream<Path> stream = Files.list(BACKUP_DIR)) {
                    List<Path> backups = stream
                        .filter(p -> p.getFileName().toString().endsWith("_" + dbName + ".bak"))
                        .collect(Collectors.toList());
                    
                    for (Path backup : backups) {
                        // Extrahiere Datum aus Filename (Format: YYYY-MM-DD_HH-MM)
                        try {
                            String fileName = backup.getFileName().toString();
                            String[] parts = fileName.split("_");
                            String dateStr = parts[0];
                            String timeStr = parts[1];
                            LocalDateTime backupTime = LocalDateTime.parse(dateStr + "_" + timeStr, 
                                DateTimeFormatter.ofPattern("yyyy-MM-dd_HH-mm"));
                            
                            if (backupTime.isBefore(cutoff)) {
                                Files.delete(backup);
                                deleted++;
                                logger.info("Altes Backup gelöscht: " + backup.getFileName().toString());
                            }
                        } catch (Exception e) {
                            logger.warn("Konnte Backup-Datum nicht parsen: " + backup.getFileName().toString());
                        }
                    }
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
            
            Map<String, Object> state = loadState();
            
            // 1. Tree-Befehl ausführen und in openclaw-tree.txt schreiben
            logger.info("Führe tree -a -L 8 aus...");
            String treeOutput = runTreeCommand();
            if (treeOutput != null && !treeOutput.isEmpty()) {
                updateTreeFile(treeOutput);
                state.put("last_tree_update", LocalDateTime.now().toString());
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
            Map<String, String> currentHashes = (Map<String, String>) changesResult.get("current_hashes");
            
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
                    state.put("last_check", LocalDateTime.now().toString());
                    state.put("file_hashes", currentHashes);
                }
            } else {
                logger.info("Keine Dokumentations-Änderungen gefunden");
            }
            
            // 5. Prüfe ob Backup fällig (stündlich)
            Object lastBackupObj = state.get("last_backup");
            boolean doBackup;
            
            if (lastBackupObj != null) {
                LocalDateTime lastBackupTime = LocalDateTime.parse((String) lastBackupObj);
                long hoursSinceLastBackup = ChronoUnit.HOURS.between(lastBackupTime, LocalDateTime.now());
                doBackup = hoursSinceLastBackup >= 1;
            } else {
                doBackup = true;
            }
            
            if (doBackup) {
                logger.info("Erstelle stündliches Backup...");
                String timestamp = createBackup();
                state.put("last_backup", LocalDateTime.now().toString());
                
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
    
    /**
     * Simple JSON mapper for basic operations
     */
    static class ObjectMapper {
        public String writeValueAsString(Object obj) {
            if (obj instanceof Map) {
                return mapToJson((Map<?, ?>) obj);
            }
            throw new UnsupportedOperationException("Only Map serialization supported");
        }
        
        public Map<String, Object> readValue(String json, Class<?> clazz) {
            return jsonToMap(json);
        }
        
        private String mapToJson(Map<?, ?> map) {
            StringBuilder sb = new StringBuilder("{");
            boolean first = true;
            for (Map.Entry<?, ?> entry : map.entrySet()) {
                if (!first) sb.append(",");
                sb.append("\"").append(entry.getKey()).append("\":");
                if (entry.getValue() instanceof String) {
                    sb.append("\"").append(entry.getValue()).append("\"");
                } else if (entry.getValue() instanceof Map) {
                    sb.append(mapToJson((Map<?, ?>) entry.getValue()));
                } else {
                    sb.append(entry.getValue().toString());
                }
                first = false;
            }
            sb.append("}");
            return sb.toString();
        }
        
        private Map<String, Object> jsonToMap(String json) {
            // Very basic JSON parser for our specific use case
            Map<String, Object> result = new HashMap<>();
            json = json.trim();
            if (json.startsWith("{") && json.endsWith("}")) {
                json = json.substring(1, json.length() - 1);
                String[] pairs = json.split("(?<!\\\\)\"");
                for (int i = 1; i < pairs.length; i += 2) {
                    String key = pairs[i];
                    String valuePart = pairs[i+1].trim();
                    if (valuePart.startsWith(":")) {
                        String value = valuePart.substring(1).trim();
                        if (value.startsWith("\"") && value.endsWith("\"")) {
                            result.put(key, value.substring(1, value.length() - 1));
                        } else if (value.equals("null")) {
                            result.put(key, null);
                        } else {
                            // Try to parse as number or keep as string
                            result.put(key, value);
                        }
                    }
                }
            }
            return result;
        }
    }
}
