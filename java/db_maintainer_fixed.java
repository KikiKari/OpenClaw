// abstraction-provenance: {"artifact_sha256": "35e18300b7db8d4450b73d407694d08b116bd56c83593560db2162491b104a26", "source_sha256": "099880ca3659e8eed309414d8fe92794760659c816c830a403caac4d126b7766", "target_language": "java"}
// db_maintainer_fixed.py — portiert nach java
// Quelle: python, OpenClaw@gateway2:tmp/db_maintainer_fixed.py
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

public class DatabaseMaintainerFixed {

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

    private static class MaintainerState {
        public String last_check;
        public String last_backup;
        public String last_tree_update;
        public Map<String, String> file_hashes = new HashMap<>();
    }

    private static class DocumentInfo {
        public String path;
        public String hash;
        public long mtime;
    }

    private final Logger logger;
    private final Path stateFile;
    private final int retentionDays = 3;

    public DatabaseMaintainerFixed() {
        this.logger = new Logger();
        this.stateFile = DB_DIR.resolve("maintainer_state.json");
    }

    private MaintainerState loadState() {
        if (Files.exists(stateFile)) {
            try {
                String content = new String(Files.readAllBytes(stateFile));
                return new Gson().fromJson(content, MaintainerState.class);
            } catch (IOException e) {
                logger.error("Fehler beim Laden des Zustands: " + e.getMessage());
            }
        }
        MaintainerState state = new MaintainerState();
        state.last_check = null;
        state.last_backup = null;
        state.last_tree_update = null;
        state.file_hashes = new HashMap<>();
        return state;
    }

    private void saveState(MaintainerState state) {
        try (BufferedWriter writer = Files.newBufferedWriter(stateFile, StandardOpenOption.CREATE, StandardOpenOption.TRUNCATE_EXISTING)) {
            Gson gson = new GsonBuilder().setPrettyPrinting().create();
            writer.write(gson.toJson(state));
        } catch (IOException e) {
            logger.error("Fehler beim Speichern des Zustands: " + e.getMessage());
        }
    }

    private String getFileHash(Path filepath) {
        try {
            MessageDigest md = MessageDigest.getInstance("MD5");
            byte[] data = Files.readAllBytes(filepath);
            byte[] digest = md.digest(data);
            StringBuilder sb = new StringBuilder();
            for (byte b : digest) {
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
        if (treeOutput == null) {
            return false;
        }

        Path treeFile = IMPORTANT_DIR.resolve("openclaw-tree.txt");
        String header = "# OpenClaw Workspace Tree\n" +
                "# Generiert: " + LocalDateTime.now().format(DateTimeFormatter.ISO_LOCAL_DATE_TIME) + "\n" +
                "# Befehl: tree -a -L 6 " + WORKSPACE + "\n" +
                "# Diese Datei wird automatisch von db-maintainer aktualisiert\n" +
                "\n";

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

    private List<DocumentInfo> scanDocumentations() {
        List<DocumentInfo> docs = new ArrayList<>();

        try {
            Files.walkFileTree(WORKSPACE, new SimpleFileVisitor<Path>() {
                @Override
                public FileVisitResult visitFile(Path file, BasicFileAttributes attrs) {
                    String fileName = file.getFileName().toString();
                    if (fileName.endsWith(".md") && !Files.isSymbolicLink(file)) {
                        String relativePath = WORKSPACE.relativize(file).toString();
                        if (!relativePath.contains("db/backups") && !relativePath.contains("node_modules")) {
                            DocumentInfo doc = new DocumentInfo();
                            doc.path = relativePath;
                            doc.hash = getFileHash(file);
                            doc.mtime = file.toFile().lastModified();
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
        List<DocumentInfo> currentDocs = scanDocumentations();
        Map<String, String> currentHashes = new HashMap<>();

        for (DocumentInfo doc : currentDocs) {
            currentHashes.put(doc.path, doc.hash);
        }

        // Prüfe auf Änderungen und neue Dateien
        for (Map.Entry<String, String> entry : currentHashes.entrySet()) {
            String path = entry.getKey();
            String currentHash = entry.getValue();

            if (!state.file_hashes.containsKey(path)) {
                logger.info("NEW: " + path);
            } else if (!state.file_hashes.get(path).equals(currentHash)) {
                logger.info("CHANGED: " + path);
            }
        }

        // Prüfe auf gelöschte Dateien
        for (String oldPath : state.file_hashes.keySet()) {
            if (!currentHashes.containsKey(oldPath)) {
                logger.info("DELETED: " + oldPath);
            }
        }

        return currentHashes;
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

    private void createBackup() {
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
    }

    private void cleanupOldBackups() {
        LocalDate cutoffDate = LocalDate.now().minusDays(retentionDays);
        int deleted = 0;

        for (String dbName : Arrays.asList("docs.db", "tree.db")) {
            try {
                List<Path> backups = Files.list(BACKUP_DIR)
                        .filter(p -> p.toString().endsWith("_" + dbName + ".bak"))
                        .collect(Collectors.toList());

                for (Path backup : backups) {
                    String fileName = backup.getFileName().toString();
                    String[] parts = fileName.split("_");
                    if (parts.length >= 2) {
                        try {
                            String dateStr = parts[0];
                            String timeStr = parts[1].replace(".bak", "");
                            String datetimeStr = dateStr + "_" + timeStr;
                            LocalDateTime backupTime = LocalDateTime.parse(datetimeStr, DateTimeFormatter.ofPattern("yyyy-MM-dd_HH-mm"));

                            if (backupTime.toLocalDate().isBefore(cutoffDate)) {
                                Files.delete(backup);
                                deleted++;
                                logger.info("Altes Backup gelöscht: " + fileName);
                            }
                        } catch (Exception e) {
                            logger.warn("Konnte Backup-Datum nicht parsen: " + fileName);
                        }
                    } else {
                        logger.warn("Konnte Backup-Datum nicht parsen (ungültiger Dateiname): " + fileName);
                    }
                }
            } catch (IOException e) {
                logger.error("Fehler beim Aufräumen der Backups für " + dbName + ": " + e.getMessage());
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
        logger.info("Führe tree -a -L 8 aus...");
        String treeOutput = runTreeCommand();
        if (treeOutput != null) {
            updateTreeFile(treeOutput);
            state.last_tree_update = LocalDateTime.now().format(DateTimeFormatter.ISO_LOCAL_DATE_TIME);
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
            state.last_check = LocalDateTime.now().format(DateTimeFormatter.ISO_LOCAL_DATE_TIME);
            state.file_hashes = currentHashes;
        } else {
            logger.info("Keine Dokumentations-Änderungen gefunden");
        }

        // 5. Prüfe ob Backup fällig (stündlich)
        String lastBackup = state.last_backup;
        boolean doBackup = true;
        if (lastBackup != null) {
            try {
                LocalDateTime lastBackupTime = LocalDateTime.parse(lastBackup, DateTimeFormatter.ISO_LOCAL_DATE_TIME);
                doBackup = LocalDateTime.now().isAfter(lastBackupTime.plusHours(1));
            } catch (Exception e) {
                logger.warn("Konnte letzten Backup-Zeitpunkt nicht parsen: " + lastBackup);
            }
        }

        if (doBackup) {
            logger.info("Erstelle stündliches Backup...");
            createBackup();
            state.last_backup = LocalDateTime.now().format(DateTimeFormatter.ISO_LOCAL_DATE_TIME);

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
        DatabaseMaintainerFixed maintainer = new DatabaseMaintainerFixed();

        try {
            maintainer.runCycle();
        } catch (Exception e) {
            System.err.println("CRITICAL ERROR: " + e.getMessage());
            e.printStackTrace();
            System.exit(1);
        }
    }
}
