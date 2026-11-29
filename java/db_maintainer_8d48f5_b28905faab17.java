// abstraction-provenance: {"artifact_sha256": "870af07d0c09421cdebefb87587a8b87016f648e1dec7d31ccf838d11c4f1ebc", "source_sha256": "8d48f51942bb1c171bbd41e0696beb0722cb4b94d6596233f54b32928b645086", "target_language": "java"}
// db_maintainer.py — portiert nach java
// Quelle: python, OpenClaw@gateway2:scripts/db_maintainer.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.nio.file.*;
import java.security.MessageDigest;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;
import java.util.*;
import java.util.concurrent.TimeUnit;
import com.google.gson.Gson;
import com.google.gson.reflect.TypeToken;

/**
 * Database Maintainer Sub-Agent
 * Automated database maintenance with 30min checks, hourly backups (3 days retention),
 * band tree command execution for important/openclaw-tree.txt
 */
public class DbMaintainer {
    
    private static final Path WORKSPACE = Paths.get(System.getenv().getOrDefault("OPENCLAW_WORKSPACE", 
        new File(DbMaintainer.class.getProtectionDomain().getCodeSource().getLocation().getPath()).getParentFile().getParent()));
    private static final Path DB_DIR = WORKSPACE;
    private static final Path BACKUP_DIR = WORKSPACE.resolve("db").resolve("backups");
    private static final Path LOG_DIR = WORKSPACE.resolve("logs").resolve("db-maintainer");
    private static final Path IMPORTANT_DIR = WORKSPACE.resolve("important");
    
    private final Logger logger;
    private final Path stateFile;
    private final int retentionDays = 3; // 3 Tage Backup-Aufbewahrung
    
    static {
        try {
            Files.createDirectories(BACKUP_DIR);
            Files.createDirectories(LOG_DIR);
            Files.createDirectories(IMPORTANT_DIR);
        } catch (IOException e) {
            System.err.println("Failed to create directories: " + e.getMessage());
            System.exit(1);
        }
    }
    
    public DbMaintainer() {
        this.logger = new Logger();
        this.stateFile = DB_DIR.resolve("maintainer_state.json");
    }
    
    /**
     * Einfacher Logger mit Datei-Ausgabe
     */
    static class Logger {
        private final Path logFile;
        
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
    
    static class State {
        String lastCheck;
        String lastBackup;
        String lastTreeUpdate;
        Map<String, String> fileHashes = new HashMap<>();
    }
    
    private State loadState() {
        if (Files.exists(stateFile)) {
            try (BufferedReader reader = Files.newBufferedReader(stateFile)) {
                Gson gson = new Gson();
                return gson.fromJson(reader, State.class);
            } catch (IOException e) {
                logger.warn("Could not read state file: " + e.getMessage());
            }
        }
        return new State();
    }
    
    private void saveState(State state) {
        try (PrintWriter writer = new PrintWriter(Files.newBufferedWriter(stateFile))) {
            Gson gson = new Gson();
            gson.toJson(state, writer);
        } catch (IOException e) {
            logger.error("Could not save state: " + e.getMessage());
        }
    }
    
    private String getFileHash(Path filepath) {
        try {
            MessageDigest md = MessageDigest.getInstance("MD5");
            byte[] data = Files.readAllBytes(filepath);
            byte[] hash = md.digest(data);
            StringBuilder sb = new StringBuilder();
            for (byte b : hash) {
                sb.append(String.format("%02x", b));
            }
            return sb.toString();
        } catch (Exception e) {
            return null;
        }
    }
    
    private String pythonTreeFallback(int maxDepth) {
        StringBuilder result = new StringBuilder();
        result.append(WORKSPACE.toString()).append("\n");
        walkDirectory(WORKSPACE, "", 1, maxDepth, result);
        return result.toString();
    }
    
    private void walkDirectory(Path dir, String prefix, int depth, int maxDepth, StringBuilder result) {
        if (depth > maxDepth) return;
        
        try {
            List<Path> entries = new ArrayList<>();
            Files.list(dir).forEach(entries::add);
            entries.sort((a, b) -> {
                boolean aIsDir = Files.isDirectory(a);
                boolean bIsDir = Files.isDirectory(b);
                if (aIsDir && !bIsDir) return -1;
                if (!aIsDir && bIsDir) return 1;
                return a.getFileName().toString().compareTo(b.getFileName().toString());
            });
            
            for (int i = 0; i < entries.size(); i++) {
                Path entry = entries.get(i);
                String connector = (i == entries.size() - 1) ? "└── " : "├── ";
                result.append(prefix).append(connector).append(entry.getFileName()).append("\n");
                
                if (Files.isDirectory(entry) && !Files.isSymbolicLink(entry)) {
                    String extension = (i == entries.size() - 1) ? "    " : "│   ";
                    walkDirectory(entry, prefix + extension, depth + 1, maxDepth, result);
                }
            }
        } catch (IOException | SecurityException e) {
            // Ignore permission errors
        }
    }
    
    private String runTreeCommand() {
        try {
            Process process = new ProcessBuilder("tree", "-a", "-L", "8", WORKSPACE.toString())
                .redirectErrorStream(true)
                .start();
            
            if (process.waitFor(60, TimeUnit.SECONDS)) {
                if (process.exitValue() == 0) {
                    logger.info("tree -a -L 8 erfolgreich ausgeführt");
                    return new String(process.getInputStream().readAllBytes());
                } else {
                    String error = new String(process.getErrorStream().readAllBytes()).trim();
                    logger.warn("tree command fehlgeschlagen: " + error + " – nutze Python-Fallback");
                    return pythonTreeFallback(8);
                }
            } else {
                process.destroyForcibly();
                logger.warn("tree command timed out – nutze Python-Fallback");
                return pythonTreeFallback(8);
            }
        } catch (IOException e) {
            logger.warn("tree-Binary nicht installiert – nutze Python-Fallback");
            return pythonTreeFallback(8);
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            logger.error("tree command interrupted: " + e.getMessage());
            return null;
        }
    }
    
    private boolean updateTreeFile(String treeOutput) {
        if (treeOutput == null || treeOutput.isEmpty()) {
            return false;
        }
        
        Path treeFile = IMPORTANT_DIR.resolve("openclaw-tree.txt");
        String timestamp = LocalDateTime.now().format(DateTimeFormatter.ISO_LOCAL_DATE_TIME);
        
        String header = "# OpenClaw Workspace Tree\n" +
                       "# Generiert: " + timestamp + "\n" +
                       "# Befehl: tree -a -L 8 " + WORKSPACE + "\n" +
                       "# Diese Datei wird automatisch von db-maintainer aktualisiert\n\n";
        
        try (PrintWriter writer = new PrintWriter(Files.newBufferedWriter(treeFile))) {
            writer.print(header);
            writer.print(treeOutput);
            logger.info("openclaw-tree.txt aktualisiert: " + treeFile);
            return true;
        } catch (IOException e) {
            logger.error("Fehler beim Schreiben von openclaw-tree.txt: " + e.getMessage());
            return false;
        }
    }
    
    private List<Map<String, Object>> scanDocumentations() {
        List<Map<String, Object>> docs = new ArrayList<>();
        Set<Path> processed = new HashSet<>();
        
        try {
            // Scan *.md files directly in workspace
            try (DirectoryStream<Path> stream = Files.newDirectoryStream(WORKSPACE, "*.md")) {
                for (Path file : stream) {
                    if (Files.isRegularFile(file) && !Files.isSymbolicLink(file)) {
                        addDocumentation(docs, file, processed);
                    }
                }
            }
            
            // Scan recursively all *.md files
            Files.walk(WORKSPACE)
                .filter(path -> path.toString().endsWith(".md"))
                .filter(Files::isRegularFile)
                .filter(path -> !Files.isSymbolicLink(path))
                .forEach(path -> addDocumentation(docs, path, processed));
                
        } catch (IOException e) {
            logger.error("Error scanning documentations: " + e.getMessage());
        }
        
        return docs;
    }
    
    private void addDocumentation(List<Map<String, Object>> docs, Path file, Set<Path> processed) {
        try {
            String relativePath = WORKSPACE.relativize(file).toString();
            
            // Skip backups and node_modules
            if (relativePath.contains("db/backups") || relativePath.contains("node_modules")) {
                return;
            }
            
            if (!processed.contains(file)) {
                Map<String, Object> doc = new HashMap<>();
                doc.put("path", relativePath);
                doc.put("hash", getFileHash(file));
                doc.put("mtime", Files.getLastModifiedTime(file).toMillis() / 1000.0);
                docs.add(doc);
                processed.add(file);
            }
        } catch (IOException e) {
            logger.warn("Could not process file " + file + ": " + e.getMessage());
        }
    }
    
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
    
    private boolean updateDatabases() {
        try {
            Process process = new ProcessBuilder("python3", 
                WORKSPACE.resolve("scripts").resolve("update_docs_db.py").toString())
                .redirectErrorStream(true)
                .start();
                
            if (process.waitFor(60, TimeUnit.SECONDS)) {
                if (process.exitValue() == 0) {
                    logger.info("docs.db aktualisiert");
                    return true;
                } else {
                    String error = new String(process.getErrorStream().readAllBytes());
                    logger.error("DB-Update fehlgeschlagen: " + error);
                    return false;
                }
            } else {
                process.destroyForcibly();
                logger.error("DB-Update timed out");
                return false;
            }
        } catch (Exception e) {
            logger.error("DB-Update Exception: " + e.getMessage());
            return false;
        }
    }
    
    private boolean updateTreeDbV2() {
        try {
            Process process = new ProcessBuilder("python3",
                WORKSPACE.resolve("scripts").resolve("tree_indexer_v2.py").toString())
                .redirectErrorStream(true)
                .start();
                
            if (process.waitFor(120, TimeUnit.SECONDS)) {
                if (process.exitValue() == 0) {
                    logger.info("tree.db v2 aktualisiert");
                    return true;
                } else {
                    String error = new String(process.getErrorStream().readAllBytes());
                    logger.error("Tree-DB v2 fehlgeschlagen: " + error);
                    return false;
                }
            } else {
                process.destroyForcibly();
                logger.error("Tree-DB v2 timed out");
                return false;
            }
        } catch (Exception e) {
            logger.error("Tree-DB v2 Exception: " + e.getMessage());
            return false;
        }
    }
    
    private String createBackup() {
        String timestamp = LocalDateTime.now().format(DateTimeFormatter.ofPattern("yyyy-MM-dd_HH-mm"));
        
        for (String dbName : Arrays.asList("docs.db", "tree.db")) {
            Path source = DB_DIR.resolve(dbName);
            if (Files.exists(source)) {
                String backupName = timestamp + "_" + dbName + ".bak";
                Path backupPath = BACKUP_DIR.resolve(backupName);
                try {
                    Files.copy(source, backupPath, StandardCopyOption.REPLACE_EXISTING);
                    logger.info("Backup erstellt: " + backupName);
                } catch (IOException e) {
                    logger.error("Failed to create backup " + backupName + ": " + e.getMessage());
                }
            }
        }
        
        return timestamp;
    }
    
    private void cleanupOldBackups() {
        LocalDateTime cutoff = LocalDateTime.now().minusDays(retentionDays);
        int deleted = 0;
        
        for (String dbName : Arrays.asList("docs.db", "tree.db")) {
            try (DirectoryStream<Path> stream = Files.newDirectoryStream(BACKUP_DIR, "*" + dbName + ".bak")) {
                for (Path backup : stream) {
                    try {
                        String fileName = backup.getFileName().toString();
                        String[] parts = fileName.split("_");
                        if (parts.length >= 2) {
                            String dateStr = parts[0];
                            String timeStr = parts[1].split("\\.")[0];
                            LocalDateTime backupTime = LocalDateTime.parse(dateStr + "_" + timeStr, 
                                DateTimeFormatter.ofPattern("yyyy-MM-dd_HH-mm"));
                            
                            if (backupTime.isBefore(cutoff)) {
                                Files.delete(backup);
                                deleted++;
                                logger.info("Altes Backup gelöscht: " + backup.getFileName());
                            }
                        }
                    } catch (Exception e) {
                        logger.warn("Konnte Backup-Datum nicht parsen: " + backup.getFileName());
                    }
                }
            } catch (IOException e) {
                logger.error("Error cleaning up backups: " + e.getMessage());
            }
        }
        
        if (deleted == 0) {
            logger.info("Keine alten Backups zum Löschen");
        } else {
            logger.info(deleted + " alte Backups gelöscht (< 3 Tage)");
        }
    }
    
    public void runCycle() {
        logger.info("============================================================");
        logger.info("DB MAINTAINER CYCLE START");
        logger.info("============================================================");
        
        State state = loadState();
        
        // 1. Tree-Befehl ausführen und in openclaw-tree.txt schreiben
        logger.info("Führe tree -a -L 8 aus...");
        String treeOutput = runTreeCommand();
        if (treeOutput != null) {
            updateTreeFile(treeOutput);
            state.lastTreeUpdate = LocalDateTime.now().format(DateTimeFormatter.ISO_LOCAL_DATE_TIME);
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
                state.lastCheck = LocalDateTime.now().format(DateTimeFormatter.ISO_LOCAL_DATE_TIME);
                state.fileHashes = currentHashes;
            }
        } else {
            logger.info("Keine Dokumentations-Änderungen gefunden");
        }
        
        // 5. Prüfe ob Backup fällig (stündlich)
        boolean doBackup = false;
        if (state.lastBackup != null) {
            LocalDateTime lastBackupTime = LocalDateTime.parse(state.lastBackup, DateTimeFormatter.ISO_LOCAL_DATE_TIME);
            doBackup = LocalDateTime.now().isAfter(lastBackupTime.plusHours(1));
        } else {
            doBackup = true;
        }
        
        if (doBackup) {
            logger.info("Erstelle stündliches Backup...");
            String timestamp = createBackup();
            state.lastBackup = LocalDateTime.now().format(DateTimeFormatter.ISO_LOCAL_DATE_TIME);
            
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
    
    public static void main(String[] args) {
        DbMaintainer maintainer = new DbMaintainer();
        
        try {
            maintainer.runCycle();
        } catch (Exception e) {
            maintainer.logger.error("CRITICAL ERROR: " + e.getMessage());
            System.exit(1);
        }
    }
}
