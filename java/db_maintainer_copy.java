// abstraction-provenance: {"artifact_sha256": "03f5a66c56ad24904870a79103508db1118a38c0c8bb4a25fd55061c006774d2", "source_sha256": "0e331fcce8e53114bd811a13976aac289aa7bb7dfc0cd5e0656ade58fb6555c7", "target_language": "java"}
// db_maintainer_copy.py — portiert nach java
// Quelle: python, OpenClaw@gateway2:db_maintainer_copy.py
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

public class DbMaintainerCopy {

    // Verzeichnisse
    private static final Path WORKSPACE = Paths.get(".");
    private static final Path DB_DIR = WORKSPACE.resolve("db");
    private static final Path BACKUP_DIR = DB_DIR.resolve("backups");
    private static final Path LOG_DIR = WORKSPACE.resolve("logs").resolve("db-maintainer");
    private static final Path IMPORTANT_DIR = WORKSPACE.resolve("important");

    // Konstanten
    private static final int RETENTION_DAYS = 3;

    static {
        // Verzeichnisse erstellen
        try {
            Files.createDirectories(BACKUP_DIR);
            Files.createDirectories(LOG_DIR);
        } catch (IOException e) {
            System.err.println("Fehler beim Erstellen der Verzeichnisse: " + e.getMessage());
        }
    }

    // Logger-Klasse
    static class Logger {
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

    // Hauptklasse
    public static class DatabaseMaintainer {
        private final Logger logger;
        private final Path stateFile;
        private final int retentionDays;

        public DatabaseMaintainer() {
            this.logger = new Logger();
            this.stateFile = DB_DIR.resolve("maintainer_state.json");
            this.retentionDays = RETENTION_DAYS;
        }

        private Map<String, Object> loadState() {
            if (Files.exists(stateFile)) {
                try {
                    String content = new String(Files.readAllBytes(stateFile));
                    return parseJson(content);
                } catch (IOException e) {
                    logger.error("Fehler beim Laden des Status: " + e.getMessage());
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
                String json = toJson(state);
                Files.write(stateFile, json.getBytes());
            } catch (IOException e) {
                logger.error("Fehler beim Speichern des Status: " + e.getMessage());
            }
        }

        private String getFileHash(Path filepath) {
            try {
                byte[] fileContent = Files.readAllBytes(filepath);
                MessageDigest md = MessageDigest.getInstance("MD5");
                byte[] hashBytes = md.digest(fileContent);
                StringBuilder hexString = new StringBuilder();
                for (byte b : hashBytes) {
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
                    return output.toString().trim();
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
            if (treeOutput == null) {
                return false;
            }

            Path treeFile = IMPORTANT_DIR.resolve("openclaw-tree.txt");
            String header = "# OpenClaw Workspace Tree\n" +
                    "# Generiert: " + LocalDateTime.now().format(DateTimeFormatter.ISO_LOCAL_DATE_TIME) + "\n" +
                    "# Befehl: tree -a -L 6 " + WORKSPACE + "\n" +
                    "# Diese Datei wird automatisch von db-maintainer aktualisiert\n" +
                    "\n";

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
                                doc.put("mtime", file.toFile().lastModified());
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

        private Map<String, Object> checkForChanges(Map<String, Object> state) {
            List<Map<String, Object>> currentDocs = scanDocumentations();
            List<String> changes = new ArrayList<>();
            Map<String, String> currentHashes = new HashMap<>();

            @SuppressWarnings("unchecked")
            Map<String, String> oldHashes = (Map<String, String>) state.getOrDefault("file_hashes", new HashMap<>());

            for (Map<String, Object> doc : currentDocs) {
                String path = (String) doc.get("path");
                String hash = (String) doc.get("hash");
                currentHashes.put(path, hash);

                if (!oldHashes.containsKey(path)) {
                    changes.add("NEW: " + path);
                } else if (!hash.equals(oldHashes.get(path))) {
                    changes.add("CHANGED: " + path);
                }
            }

            // Prüfe auf gelöschte Dateien
            for (String oldPath : oldHashes.keySet()) {
                if (!currentHashes.containsKey(oldPath)) {
                    changes.add("DELETED: " + oldPath);
                }
            }

            if (!changes.isEmpty()) {
                logger.info(changes.size() + " Änderungen gefunden:");
                for (int i = 0; i < Math.min(10, changes.size()); i++) {
                    logger.info("  - " + changes.get(i));
                }
                if (changes.size() > 10) {
                    logger.info("  ... und " + (changes.size() - 10) + " weitere");
                }
            } else {
                logger.info("Keine Dokumentations-Änderungen gefunden");
            }

            Map<String, Object> result = new HashMap<>();
            result.put("changes", changes);
            result.put("currentHashes", currentHashes);
            return result;
        }

        private boolean updateDatabases() {
            try {
                ProcessBuilder pb = new ProcessBuilder("python3", WORKSPACE.resolve("scripts").resolve("update_docs_db.py").toString());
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
                ProcessBuilder pb = new ProcessBuilder("python3", WORKSPACE.resolve("scripts").resolve("tree_indexer_v2.py").toString());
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

            for (String dbName : Arrays.asList("docs.db", "tree.db")) {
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
            LocalDate cutoff = LocalDate.now().minusDays(retentionDays);
            int deleted = 0;

            for (String dbName : Arrays.asList("docs.db", "tree.db")) {
                try {
                    List<Path> backups = Files.list(BACKUP_DIR)
                            .filter(p -> p.toString().endsWith("_" + dbName + ".bak"))
                            .collect(Collectors.toList());

                    for (Path backup : backups) {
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

            Map<String, Object> state = loadState();

            // 1. Tree-Befehl ausführen und in openclaw-tree.txt schreiben
            logger.info("Führe tree -a -L 8 aus...");
            String treeOutput = runTreeCommand();
            if (treeOutput != null) {
                if (updateTreeFile(treeOutput)) {
                    state.put("last_tree_update", LocalDateTime.now().format(DateTimeFormatter.ISO_LOCAL_DATE_TIME));
                }
            }

            // 2. tree.db aktualisieren (intern v2)
            logger.info("Aktualisiere tree.db v2...");
            updateTreeDbV2();

            // 3. Änderungen prüfen
            logger.info("Prüfe auf Dokumentations-Änderungen...");
            Map<String, Object> changeResult = checkForChanges(state);
            List<String> changes = (List<String>) changeResult.get("changes");
            @SuppressWarnings("unchecked")
            Map<String, String> currentHashes = (Map<String, String>) changeResult.get("currentHashes");

            if (!changes.isEmpty()) {
                // 4. docs.db aktualisieren
                logger.info("Aktualisiere docs.db...");
                if (updateDatabases()) {
                    state.put("last_check", LocalDateTime.now().format(DateTimeFormatter.ISO_LOCAL_DATE_TIME));
                    state.put("file_hashes", currentHashes);
                }
            }

            // 5. Prüfe ob Backup fällig (stündlich)
            String lastBackup = (String) state.get("last_backup");
            boolean doBackup = true;

            if (lastBackup != null) {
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
                state.put("last_backup", LocalDateTime.now().format(DateTimeFormatter.ISO_LOCAL_DATE_TIME));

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
    }

    // Hilfsmethoden für JSON
    private static String toJson(Map<String, Object> map) {
        StringBuilder sb = new StringBuilder();
        sb.append("{");
        boolean first = true;
        for (Map.Entry<String, Object> entry : map.entrySet()) {
            if (!first) sb.append(",");
            first = false;
            sb.append("\"").append(entry.getKey()).append("\":");
            Object value = entry.getValue();
            if (value instanceof String) {
                sb.append("\"").append(escapeJson((String) value)).append("\"");
            } else if (value instanceof Map) {
                sb.append(toJson((Map<String, Object>) value));
            } else if (value instanceof List) {
                sb.append(toJson((List<?>) value));
            } else if (value == null) {
                sb.append("null");
            } else {
                sb.append(value);
            }
        }
        sb.append("}");
        return sb.toString();
    }

    private static String toJson(List<?> list) {
        StringBuilder sb = new StringBuilder();
        sb.append("[");
        boolean first = true;
        for (Object item : list) {
            if (!first) sb.append(",");
            first = false;
            if (item instanceof String) {
                sb.append("\"").append(escapeJson((String) item)).append("\"");
            } else if (item instanceof Map) {
                sb.append(toJson((Map<String, Object>) item));
            } else if (item instanceof List) {
                sb.append(toJson((List<?>) item));
            } else if (item == null) {
                sb.append("null");
            } else {
                sb.append(item);
            }
        }
        sb.append("]");
        return sb.toString();
    }

    private static String escapeJson(String s) {
        if (s == null) return "";
        return s.replace("\\", "\\\\")
                .replace("\"", "\\\"")
                .replace("\n", "\\n")
                .replace("\r", "\\r")
                .replace("\t", "\\t");
    }

    private static Map<String, Object> parseJson(String json) {
        // Einfacher JSON-Parser für den spezifischen Fall
        Map<String, Object> result = new HashMap<>();
        json = json.trim();
        if (json.startsWith("{") && json.endsWith("}")) {
            json = json.substring(1, json.length() - 1);
            String[] pairs = json.split(",");
            for (String pair : pairs) {
                String[] keyValue = pair.split(":", 2);
                if (keyValue.length == 2) {
                    String key = keyValue[0].trim().replace("\"", "");
                    String valueStr = keyValue[1].trim();
                    if (valueStr.startsWith("\"") && valueStr.endsWith("\"")) {
                        result.put(key, valueStr.substring(1, valueStr.length() - 1));
                    } else if (valueStr.equals("null")) {
                        result.put(key, null);
                    } else if (valueStr.startsWith("{")) {
                        // Rekursiv für verschachtelte Maps
                        result.put(key, parseJson(valueStr));
                    } else if (valueStr.startsWith("[")) {
                        // Rekursiv für Listen
                        result.put(key, parseJsonList(valueStr));
                    } else {
                        // Versuche als Zahl zu parsen
                        try {
                            if (valueStr.contains(".")) {
                                result.put(key, Double.parseDouble(valueStr));
                            } else {
                                result.put(key, Long.parseLong(valueStr));
                            }
                        } catch (NumberFormatException e) {
                            result.put(key, valueStr);
                        }
                    }
                }
            }
        }
        return result;
    }

    private static List<Object> parseJsonList(String json) {
        List<Object> result = new ArrayList<>();
        json = json.trim();
        if (json.startsWith("[") && json.endsWith("]")) {
            json = json.substring(1, json.length() - 1);
            String[] items = json.split(",");
            for (String item : items) {
                item = item.trim();
                if (item.startsWith("\"")) {
                    result.add(item.substring(1, item.length() - 1));
                } else if (item.startsWith("{")) {
                    result.add(parseJson(item));
                } else if (item.startsWith("[")) {
                    result.add(parseJsonList(item));
                } else if (item.equals("null")) {
                    result.add(null);
                } else {
                    try {
                        if (item.contains(".")) {
                            result.add(Double.parseDouble(item));
                        } else {
                            result.add(Long.parseLong(item));
                        }
                    } catch (NumberFormatException e) {
                        result.add(item);
                    }
                }
            }
        }
        return result;
    }

    // Hauptfunktion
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
