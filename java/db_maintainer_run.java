// abstraction-provenance: {"artifact_sha256": "e75702880cf4b843ec74af4dda6b25c93e437fa921c535e63774f0ff9a5230b4", "source_sha256": "ab1e01c1ba8a3bc17989c7fa2bce58de35ce163fc74567481397e2689adf3ba6", "target_language": "java"}
// db_maintainer_run.py — portiert nach java
// Quelle: python, OpenClaw@gateway2:tmp/db_maintainer_run.py
// Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.nio.file.*;
import java.time.*;
import java.time.format.DateTimeFormatter;
import java.time.temporal.ChronoUnit;
import java.util.*;
import java.util.stream.Collectors;

public class DbMaintainerRun {

    // Paths
    private static final Path WORKSPACE = Paths.get(System.getProperty("user.dir")).toAbsolutePath().getParent();
    private static final Path DB_DIR = WORKSPACE.resolve("db");
    private static final Path BACKUP_DIR = DB_DIR.resolve("backups");
    private static final Path LOG_DIR = WORKSPACE.resolve("logs").resolve("db-maintainer");
    private static final Path IMPORTANT_DIR = WORKSPACE.resolve("important");
    private static final Path STATE_FILE = DB_DIR.resolve("maintainer_state.json");

    private static final Logger logger = new Logger();

    public static void main(String[] args) {
        logger.info("=== DB Maintainer run start ===");
        Map<String, Object> state = loadState();

        // Tree snapshot
        if (writeTreeFile()) {
            state.put("last_tree_update", LocalDateTime.now().toString());
        }

        // Backups
        boolean backedUp = false;
        for (String db : Arrays.asList("docs.db", "tree.db")) {
            if (backupDb(db)) {
                backedUp = true;
            }
        }
        if (backedUp) {
            state.put("last_backup", LocalDateTime.now().toString());
        }

        // Cleanup old backups
        cleanupBackups(3);

        // Update last_check timestamp
        state.put("last_check", LocalDateTime.now().toString());

        saveState(state);
        logger.info("=== DB Maintainer run end ===");
    }

    private static class Logger {
        private final Path logPath;

        public Logger() {
            String today = LocalDateTime.now().format(DateTimeFormatter.ofPattern("yyyy-MM-dd"));
            logPath = LOG_DIR.resolve(today + ".log");
        }

        private void log(String level, String msg) {
            String ts = LocalDateTime.now().format(DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm:ss"));
            String line = String.format("[%s] [%s] %s", ts, level, msg);
            System.out.println(line);
            try {
                Files.createDirectories(logPath.getParent());
                try (BufferedWriter writer = Files.newBufferedWriter(logPath, StandardOpenOption.CREATE, StandardOpenOption.APPEND)) {
                    writer.write(line);
                    writer.newLine();
                }
            } catch (IOException e) {
                System.err.println("Failed to write log: " + e.getMessage());
            }
        }

        public void info(String msg) { log("INFO", msg); }
        public void warn(String msg) { log("WARN", msg); }
        public void error(String msg) { log("ERROR", msg); }
    }

    private static String generateTree(int maxDepth) {
        List<String> lines = new ArrayList<>();
        walk(WORKSPACE.toString(), "", 0, maxDepth, lines);
        return String.join("\n", lines);
    }

    private static void walk(String path, String prefix, int depth, int maxDepth, List<String> lines) {
        if (depth > maxDepth) {
            return;
        }

        File dir = new File(path);
        if (!dir.isDirectory()) {
            return;
        }

        File[] entries;
        try {
            entries = dir.listFiles((d, name) -> !name.startsWith("."));
        } catch (Exception e) {
            logger.error("Failed to list " + path + ": " + e.getMessage());
            return;
        }

        if (entries == null) {
            return;
        }

        List<File> sortedEntries = Arrays.stream(entries)
                .sorted(Comparator.comparing(File::getName))
                .collect(Collectors.toList());

        for (int i = 0; i < sortedEntries.size(); i++) {
            File entry = sortedEntries.get(i);
            String connector = (i < sortedEntries.size() - 1) ? "├─ " : "└─ ";
            lines.add(prefix + connector + entry.getName());

            if (entry.isDirectory()) {
                String newPrefix = prefix + ((i < sortedEntries.size() - 1) ? "│   " : "    ");
                walk(entry.getAbsolutePath(), newPrefix, depth + 1, maxDepth, lines);
            }
        }
    }

    private static boolean writeTreeFile() {
        String treeContent = generateTree(8);
        if (treeContent == null || treeContent.isEmpty()) {
            logger.warn("Tree content is empty, not writing file.");
            return false;
        }

        String header = String.format(
                "# OpenClaw Workspace Tree\n# Generated: %s\n# Command: generated by db_maintainer_run\n\n",
                LocalDateTime.now().toString()
        );

        Path outPath = IMPORTANT_DIR.resolve("openclaw-tree.txt");
        try {
            Files.createDirectories(outPath.getParent());
            try (BufferedWriter writer = Files.newBufferedWriter(outPath, StandardOpenOption.CREATE, StandardOpenOption.TRUNCATE_EXISTING)) {
                writer.write(header);
                writer.write(treeContent);
            }
            logger.info("Wrote tree snapshot to " + outPath);
            return true;
        } catch (IOException e) {
            logger.error("Failed to write tree file: " + e.getMessage());
            return false;
        }
    }

    private static boolean backupDb(String dbName) {
        Path src = DB_DIR.resolve(dbName);
        if (!Files.exists(src)) {
            logger.warn(dbName + " not found, skipping backup.");
            return false;
        }

        String timestamp = LocalDateTime.now().format(DateTimeFormatter.ofPattern("yyyy-MM-dd_HH-mm"));
        String backupName = timestamp + "_" + dbName + ".bak";
        Path dest = BACKUP_DIR.resolve(backupName);

        try {
            Files.createDirectories(dest.getParent());
            Files.copy(src, dest, StandardCopyOption.COPY_ATTRIBUTES, StandardCopyOption.REPLACE_EXISTING);
            logger.info("Backup created: " + dest.getFileName());
            return true;
        } catch (IOException e) {
            logger.error("Failed to backup " + dbName + ": " + e.getMessage());
            return false;
        }
    }

    private static void cleanupBackups(int retentionDays) {
        LocalDate cutoff = LocalDate.now().minusDays(retentionDays);
        int removed = 0;

        try (DirectoryStream<Path> stream = Files.newDirectoryStream(BACKUP_DIR)) {
            for (Path file : stream) {
                if (!Files.isRegularFile(file)) {
                    continue;
                }

                String fileName = file.getFileName().toString();
                String[] parts = fileName.split("_");
                if (parts.length < 3) {
                    continue;
                }

                try {
                    String datePart = parts[0];
                    String timePart = parts[1];
                    LocalDateTime fileDateTime = LocalDateTime.parse(datePart + "_" + timePart,
                            DateTimeFormatter.ofPattern("yyyy-MM-dd_HH-mm"));
                    if (fileDateTime.toLocalDate().isBefore(cutoff)) {
                        Files.delete(file);
                        removed++;
                        logger.info("Old backup removed: " + fileName);
                    }
                } catch (Exception e) {
                    // Skip unparsable names
                }
            }
        } catch (IOException e) {
            logger.error("Failed to iterate backup directory: " + e.getMessage());
        }

        if (removed == 0) {
            logger.info("No old backups to remove.");
        }
    }

    private static Map<String, Object> loadState() {
        if (Files.exists(STATE_FILE)) {
            try {
                String content = new String(Files.readAllBytes(STATE_FILE));
                Map<String, Object> state = new HashMap<>();
                // Simple JSON parsing without external library
                // Expected format: {"last_check": "...", "last_backup": "...", "last_tree_update": "...", "file_hashes": {}}
                // We'll use a basic regex-based approach for the known keys
                String lastCheck = extractJsonString(content, "last_check");
                String lastBackup = extractJsonString(content, "last_backup");
                String lastTreeUpdate = extractJsonString(content, "last_tree_update");

                if (lastCheck != null) state.put("last_check", lastCheck);
                if (lastBackup != null) state.put("last_backup", lastBackup);
                if (lastTreeUpdate != null) state.put("last_tree_update", lastTreeUpdate);

                // file_hashes is expected to be an empty object {}
                if (content.contains("\"file_hashes\"")) {
                    state.put("file_hashes", new HashMap<>());
                }

                return state;
            } catch (IOException e) {
                logger.error("Failed to load state file: " + e.getMessage());
            }
        }

        // Default state structure
        Map<String, Object> state = new HashMap<>();
        state.put("last_check", null);
        state.put("last_backup", null);
        state.put("last_tree_update", null);
        state.put("file_hashes", new HashMap<>());
        return state;
    }

    private static String extractJsonString(String json, String key) {
        String pattern = "\"" + key + "\"\\s*:\\s*\"([^\"]*)\"";
        java.util.regex.Pattern r = java.util.regex.Pattern.compile(pattern);
        java.util.regex.Matcher m = r.matcher(json);
        if (m.find()) {
            return m.group(1);
        }
        return null;
    }

    private static void saveState(Map<String, Object> state) {
        try {
            Files.createDirectories(STATE_FILE.getParent());
            try (BufferedWriter writer = Files.newBufferedWriter(STATE_FILE, StandardOpenOption.CREATE, StandardOpenOption.TRUNCATE_EXISTING)) {
                writer.write("{\n");
                writer.write("  \"last_check\": " + wrapWithQuotes(state.get("last_check")) + ",\n");
                writer.write("  \"last_backup\": " + wrapWithQuotes(state.get("last_backup")) + ",\n");
                writer.write("  \"last_tree_update\": " + wrapWithQuotes(state.get("last_tree_update")) + ",\n");
                writer.write("  \"file_hashes\": {}\n");
                writer.write("}\n");
            }
            logger.info("State file updated.");
        } catch (IOException e) {
            logger.error("Failed to write state file: " + e.getMessage());
        }
    }

    private static String wrapWithQuotes(Object value) {
        if (value == null) {
            return "null";
        }
        return "\"" + value.toString() + "\"";
    }
}
