// abstraction-provenance: {"artifact_sha256": "8ccb03eb9ff7c81720d43f4bb2d395ba5d61ff7d91a809644acf476f3e04cc72", "source_sha256": "1d99e732c8cf55678334e740a059dc0c89a67c6ac733361e0ea1ea7b4e2de14f", "target_language": "java"}
// db_maintainer_runner.py — portiert nach java
// Quelle: python, OpenClaw@gateway2:db_maintainer_runner.py
// Erzeugt: 2026-12-04 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.nio.file.*;
import java.nio.file.attribute.BasicFileAttributes;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.time.*;
import java.time.format.DateTimeFormatter;
import java.util.*;
import java.util.stream.Collectors;
import java.util.stream.Stream;

public class DbMaintainerRunner {
    private static final Path WORKSPACE = Paths.get("/workspace");
    private static final Path DB_DIR = WORKSPACE.resolve("db");
    private static final Path BACKUP_DIR = DB_DIR.resolve("backups");
    private static final Path LOG_DIR = WORKSPACE.resolve("logs").resolve("db-maintainer");
    private static final Path IMPORTANT_DIR = WORKSPACE.resolve("important");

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
            String line = "[" + timestamp + "] [" + level + "] " + message;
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

    private static class DatabaseMaintainer {
        private final Logger logger;
        private final Path stateFile;
        private final int retentionDays = 3;

        public DatabaseMaintainer() {
            this.logger = new Logger();
            this.stateFile = DB_DIR.resolve("maintainer_state.json");
        }

        private Map<String, Object> loadState() {
            if (Files.exists(stateFile)) {
                try {
                    String content = new String(Files.readAllBytes(stateFile));
                    return parseJson(content);
                } catch (IOException e) {
                    logger.error("Fehler beim Laden des State-Files: " + e.getMessage());
                }
            }
            Map<String, Object> initialState = new HashMap<>();
            initialState.put("last_check", null);
            initialState.put("last_backup", null);
            initialState.put("last_tree_update", null);
            initialState.put("file_hashes", new HashMap<String, String>());
            return initialState;
        }

        private void saveState(Map<String, Object> state) {
            try {
                String json = formatJson(state);
                Files.write(stateFile, json.getBytes());
            } catch (IOException e) {
                logger.error("Fehler beim Speichern des State-Files: " + e.getMessage());
            }
        }

        private String getFileHash(Path filepath) {
            try {
                byte[] content = Files.readAllBytes(filepath);
                MessageDigest md = MessageDigest.getInstance("MD5");
                byte[] hashBytes = md.digest(content);
                StringBuilder sb = new StringBuilder();
                for (byte b : hashBytes) {
                    sb.append(String.format("%02x", b));
                }
                return sb.toString();
            } catch (IOException | NoSuchAlgorithmException e) {
                return null;
            }
        }

        private String runTreeCommand() {
            try {
                ProcessBuilder pb = new ProcessBuilder("tree", "-a", "-L", "6", WORKSPACE.toString());
                pb.redirectErrorStream(true);
                Process process = pb.start();
                String output = readProcessOutput(process);
                int exitCode = process.waitFor();
                if (exitCode == 0) {
                    logger.info("tree -a -L 6 erfolgreich");
                    return output;
                }
            } catch (IOException | InterruptedException e) {
                // Ignoriere Fehler und fahre mit Fallback fort
            }

            logger.info("tree nicht verfuegbar, verwende find-fallback");
            try {
                List<String> cmd = Arrays.asList(
                    "find", WORKSPACE.toString(),
                    "-maxdepth", "6",
                    "-not", "-path", "*/node_modules/*",
                    "-not", "-path", "*/.git/*",
                    "-not", "-path", "*/db/backups/*"
                );
                ProcessBuilder pb = new ProcessBuilder(cmd);
                pb.redirectErrorStream(true);
                Process process = pb.start();
                String output = readProcessOutput(process);
                int exitCode = process.waitFor();
                if (exitCode == 0) {
                    List<String> lines = new ArrayList<>();
                    String[] split = output.trim().split("\n");
                    Arrays.sort(split);
                    for (String line : split) {
                        String rel = line.replace(WORKSPACE.toString() + "/", "");
                        if (rel.isEmpty()) continue;
                        int depth = rel.length() - rel.replace("/", "").length();
                        String indent = "    ".repeat(depth);
                        String name = rel.substring(rel.lastIndexOf('/') + 1);
                        String prefix = depth > 0 ? "├── " : "";
                        lines.add(indent + prefix + name);
                    }
                    return String.join("\n", lines);
                }
                return null;
            } catch (IOException | InterruptedException e) {
                logger.error("find-fallback Exception: " + e.getMessage());
                return null;
            }
        }

        private String readProcessOutput(Process process) throws IOException {
            StringBuilder sb = new StringBuilder();
            try (BufferedReader reader = new BufferedReader(new InputStreamReader(process.getInputStream()))) {
                String line;
                while ((line = reader.readLine()) != null) {
                    sb.append(line).append("\n");
                }
            }
            return sb.toString().trim();
        }

        private boolean updateTreeFile(String treeOutput) {
            if (treeOutput == null) return false;
            Path treeFile = IMPORTANT_DIR.resolve("openclaw-tree.txt");
            String header = "# OpenClaw Workspace Tree\n" +
                    "# Generiert: " + LocalDateTime.now().format(DateTimeFormatter.ISO_LOCAL_DATE_TIME) + "\n" +
                    "# Befehl: tree -a -L 6 " + WORKSPACE + " (find-fallback)\n" +
                    "# Diese Datei wird automatisch von db-maintainer aktualisiert\n\n";
            try {
                Files.write(treeFile, (header + treeOutput).getBytes());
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
                List<String> patterns = Arrays.asList("*.md", "**/*.md");
                for (String pattern : patterns) {
                    PathMatcher matcher = FileSystems.getDefault().getPathMatcher("glob:" + pattern);
                    Files.walkFileTree(WORKSPACE, new SimpleFileVisitor<Path>() {
                        @Override
                        public FileVisitResult visitFile(Path file, BasicFileAttributes attrs) {
                            if (attrs.isRegularFile() && !attrs.isSymbolicLink() && matcher.matches(file)) {
                                String s = file.toString();
                                if (s.contains("db/backups") || s.contains("node_modules") || s.contains(".openclaw/sandbox-skills")) {
                                    return FileVisitResult.CONTINUE;
                                }
                                Map<String, Object> doc = new HashMap<>();
                                doc.put("path", WORKSPACE.relativize(file).toString());
                                doc.put("hash", getFileHash(file));
                                try {
                                    doc.put("mtime", Files.getLastModifiedTime(file).toMillis());
                                } catch (IOException e) {
                                    doc.put("mtime", 0L);
                                }
                                docs.add(doc);
                            }
                            return FileVisitResult.CONTINUE;
                        }
                    });
                }
            } catch (IOException e) {
                logger.error("Fehler beim Scannen der Dokumentationen: " + e.getMessage());
            }
            return docs;
        }

        private List<String> checkForChanges(Map<String, Object> state) {
            List<Map<String, Object>> currentDocs = scanDocumentations();
            List<String> changes = new ArrayList<>();
            Map<String, String> currentHashes = new HashMap<>();

            for (Map<String, Object> doc : currentDocs) {
                String path = (String) doc.get("path");
                String hash = (String) doc.get("hash");
                currentHashes.put(path, hash);
                Map<String, String> fileHashes = (Map<String, String>) state.get("file_hashes");
                if (!fileHashes.containsKey(path)) {
                    changes.add("NEW: " + path);
                } else if (!fileHashes.get(path).equals(hash)) {
                    changes.add("CHANGED: " + path);
                }
            }

            Map<String, String> oldHashes = (Map<String, String>) state.get("file_hashes");
            for (String oldPath : oldHashes.keySet()) {
                if (!currentHashes.containsKey(oldPath)) {
                    changes.add("DELETED: " + oldPath);
                }
            }
            return changes;
        }

        private boolean updateDatabases() {
            Path updateScript = WORKSPACE.resolve("scripts").resolve("update_docs_db.py");
            if (!Files.exists(updateScript)) {
                logger.warn("update_docs_db.py nicht gefunden: " + updateScript);
                return false;
            }
            try {
                ProcessBuilder pb = new ProcessBuilder("python3", updateScript.toString());
                pb.redirectErrorStream(true);
                Process process = pb.start();
                String output = readProcessOutput(process);
                int exitCode = process.waitFor();
                if (exitCode == 0) {
                    logger.info("docs.db aktualisiert");
                    return true;
                } else {
                    logger.error("DB-Update fehlgeschlagen: " + output);
                    return false;
                }
            } catch (IOException | InterruptedException e) {
                logger.error("DB-Update Exception: " + e.getMessage());
                return false;
            }
        }

        private boolean updateTreeDbV2() {
            Path treeScript = WORKSPACE.resolve("scripts").resolve("tree_indexer_v2.py");
            if (!Files.exists(treeScript)) {
                logger.warn("tree_indexer_v2.py nicht gefunden: " + treeScript);
                return false;
            }
            try {
                ProcessBuilder pb = new ProcessBuilder("python3", treeScript.toString());
                pb.redirectErrorStream(true);
                Process process = pb.start();
                String output = readProcessOutput(process);
                int exitCode = process.waitFor();
                if (exitCode == 0) {
                    logger.info("tree.db v2 aktualisiert");
                    return true;
                } else {
                    logger.error("Tree-DB v2 fehlgeschlagen: " + output);
                    return false;
                }
            } catch (IOException | InterruptedException e) {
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
                        logger.error("Fehler beim Erstellen des Backups: " + e.getMessage());
                    }
                }
            }
            return timestamp;
        }

        private void cleanupOldBackups() {
            LocalDate cutoff = LocalDate.now().minusDays(retentionDays);
            int deleted = 0;
            for (String dbName : Arrays.asList("docs.db", "tree.db")) {
                try (Stream<Path> stream = Files.list(BACKUP_DIR)) {
                    stream.filter(p -> p.toString().endsWith("_" + dbName + ".bak"))
                            .forEach(backup -> {
                                try {
                                    String[] parts = backup.getFileName().toString().split("_");
                                    if (parts.length >= 2) {
                                        String dateStr = parts[0];
                                        String timeStr = parts[1].replace(".bak", "");
                                        try {
                                            LocalDateTime backupTime = LocalDateTime.parse(dateStr + "_" + timeStr,
                                                    DateTimeFormatter.ofPattern("yyyy-MM-dd_HH-mm"));
                                            if (backupTime.toLocalDate().isBefore(cutoff)) {
                                                Files.delete(backup);
                                                deleted++;
                                                logger.info("Altes Backup geloescht: " + backup.getFileName());
                                            }
                                        } catch (Exception e) {
                                            logger.warn("Konnte Backup-Datum nicht parsen: " + backup.getFileName());
                                        }
                                    }
                                } catch (IOException e) {
                                    logger.warn("Fehler beim Loeschen des Backups: " + e.getMessage());
                                }
                            });
                } catch (IOException e) {
                    logger.error("Fehler beim Aufrufen des Backup-Verzeichnisses: " + e.getMessage());
                }
            }
            if (deleted == 0) {
                logger.info("Keine alten Backups zum Loeschen");
            } else {
                logger.info(deleted + " alte Backups geloescht (< 3 Tage)");
            }
        }

        public void runCycle() {
            logger.info("=".repeat(60));
            logger.info("DB MAINTAINER CYCLE START");
            logger.info("=".repeat(60));

            Map<String, Object> state = loadState();

            // 1. Tree
            logger.info("Fuehre tree/find aus...");
            String treeOutput = runTreeCommand();
            if (treeOutput != null) {
                updateTreeFile(treeOutput);
                state.put("last_tree_update", LocalDateTime.now().format(DateTimeFormatter.ISO_LOCAL_DATE_TIME));
            }

            // 2. tree.db
            logger.info("Aktualisiere tree.db v2...");
            updateTreeDbV2();

            // 3. Changes
            logger.info("Pruefe auf Dokumentations-Aenderungen...");
            List<String> changes = checkForChanges(state);
            if (!changes.isEmpty()) {
                logger.info(changes.size() + " Aenderungen gefunden:");
                int limit = Math.min(changes.size(), 10);
                for (int i = 0; i < limit; i++) {
                    logger.info("  - " + changes.get(i));
                }
                if (changes.size() > 10) {
                    logger.info("  ... und " + (changes.size() - 10) + " weitere");
                }
                logger.info("Aktualisiere docs.db...");
                if (updateDatabases()) {
                    state.put("last_check", LocalDateTime.now().format(DateTimeFormatter.ISO_LOCAL_DATE_TIME));
                    Map<String, String> currentHashes = new HashMap<>();
                    for (Map<String, Object> doc : scanDocumentations()) {
                        currentHashes.put((String) doc.get("path"), (String) doc.get("hash"));
                    }
                    state.put("file_hashes", currentHashes);
                }
            } else {
                logger.info("Keine Dokumentations-Aenderungen gefunden");
            }

            // 4. Backup
            String lastBackup = (String) state.get("last_backup");
            boolean doBackup = true;
            if (lastBackup != null) {
                try {
                    LocalDateTime lastBackupTime = LocalDateTime.parse(lastBackup);
                    doBackup = LocalDateTime.now().isAfter(lastBackupTime.plusHours(1));
                } catch (Exception e) {
                    logger.warn("Konnte letztes Backup-Datum nicht parsen: " + lastBackup);
                }
            }

            if (doBackup) {
                logger.info("Erstelle stuendliches Backup...");
                createBackup();
                state.put("last_backup", LocalDateTime.now().format(DateTimeFormatter.ISO_LOCAL_DATE_TIME));
                logger.info("Raeume alte Backups auf (3 Tage Retention)...");
                cleanupOldBackups();
            } else {
                logger.info("Backup nicht noetig (letztes < 1h)");
            }

            saveState(state);

            logger.info("=".repeat(60));
            logger.info("DB MAINTAINER CYCLE END");
            logger.info("=".repeat(60));
        }
    }

    // Hilfsmethoden für JSON-Parsing und -Formatierung (ohne externe Bibliotheken)
    private static Map<String, Object> parseJson(String json) {
        Map<String, Object> result = new HashMap<>();
        json = json.trim();
        if (!json.startsWith("{") || !json.endsWith("}")) return result;

        json = json.substring(1, json.length() - 1);
        int depth = 0;
        StringBuilder key = new StringBuilder();
        StringBuilder value = new StringBuilder();
        boolean inKey = true;
        boolean inValue = false;
        boolean inString = false;

        for (int i = 0; i < json.length(); i++) {
            char c = json.charAt(i);
            if (c == '"') {
                inString = !inString;
                if (inString) {
                    if (inKey) key.setLength(0);
                    if (inValue) value.setLength(0);
                } else {
                    if (inKey) {
                        inKey = false;
                        inValue = true;
                    } else if (inValue) {
                        inValue = false;
                        result.put(key.toString(), value.toString());
                    }
                }
            } else if (!inString) {
                if (c == ':') {
                    inKey = false;
                    inValue = true;
                } else if (c == ',') {
                    if (inValue) {
                        result.put(key.toString(), value.toString());
                        inKey = true;
                        inValue = false;
                        key.setLength(0);
                        value.setLength(0);
                    }
                } else if (c == '{' || c == '[') {
                    depth++;
                } else if (c == '}' || c == ']') {
                    depth--;
                }
            } else {
                if (inKey) key.append(c);
                if (inValue) value.append(c);
            }
        }
        return result;
    }

    private static String formatJson(Map<String, Object> map) {
        StringBuilder sb = new StringBuilder("{\n");
        int i = 0;
        for (Map.Entry<String, Object> entry : map.entrySet()) {
            sb.append("  \"").append(entry.getKey()).append("\": ");
            Object value = entry.getValue();
            if (value instanceof Map) {
                sb.append(formatJson((Map<String, Object>) value));
            } else if (value instanceof String) {
                sb.append("\"").append(value).append("\"");
            } else if (value == null) {
                sb.append("null");
            } else {
                sb.append(value);
            }
            if (i < map.size() - 1) sb.append(",");
            sb.append("\n");
            i++;
        }
        sb.append("}");
        return sb.toString();
    }

    public static void main(String[] args) {
        DatabaseMaintainer maintainer = new DatabaseMaintainer();
        try {
            maintainer.runCycle();
        } catch (Exception e) {
            maintainer.logger.error("CRITICAL ERROR: " + e.getMessage());
            System.exit(1);
        }
    }
}
