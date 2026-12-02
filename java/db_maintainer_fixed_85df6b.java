// abstraction-provenance: {"artifact_sha256": "43660fdc4cb2a01045d2853015e3a3cbb0b148fedfe50eeb1cb0097dce5c4798", "source_sha256": "85df6bc74a52c2dd1977cbff1fc1709e56dd7f91c0d7a8ca8ab566fe4e2759ca", "target_language": "java"}
// db_maintainer_fixed.py — portiert nach java
// Quelle: python, OpenClaw@gateway2: .openclaw/tmp/db_maintainer_fixed.py
// Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.nio.file.*;
import java.nio.file.attribute.BasicFileAttributes;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.time.*;
import java.time.format.DateTimeFormatter;
import java.time.temporal.ChronoUnit;
import java.util.*;
import java.util.stream.Collectors;
import java.util.stream.Stream;

public class DbMaintainerFixed {

    // Use OPENCLAW_WORKSPACE env variable if set, otherwise default to /workspace
    private static final Path WORKSPACE = Paths.get(System.getenv().getOrDefault("OPENCLAW_WORKSPACE", "/workspace"));
    private static final Path DB_DIR = WORKSPACE.resolve("db");
    private static final Path BACKUP_DIR = DB_DIR.resolve("backups");
    private static final Path LOG_DIR = WORKSPACE.resolve("logs").resolve("db-maintainer");
    private static final Path IMPORTANT_DIR = WORKSPACE.resolve("important");

    static {
        // Ensure directories exist (create if missing)
        try {
            Files.createDirectories(BACKUP_DIR);
            Files.createDirectories(LOG_DIR);
        } catch (IOException e) {
            System.err.println("Failed to create directories: " + e.getMessage());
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
                System.err.println("Failed to write to log file: " + e.getMessage());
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
                    logger.error("Failed to load state file: " + e.getMessage());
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
                Files.write(stateFile, json.getBytes("UTF-8"));
            } catch (IOException e) {
                logger.error("Failed to save state file: " + e.getMessage());
            }
        }

        private String getFileHash(Path filepath) {
            try {
                byte[] bytes = Files.readAllBytes(filepath);
                MessageDigest md = MessageDigest.getInstance("MD5");
                byte[] digest = md.digest(bytes);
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
            // Try 'tree' command first
            ProcessBuilder treeBuilder = new ProcessBuilder("tree", "-a", "-L", "6", WORKSPACE.toString());
            treeBuilder.redirectErrorStream(true);
            try {
                Process process = treeBuilder.start();
                String output = readProcessOutput(process);
                int exitCode = process.waitFor();
                if (exitCode == 0) {
                    logger.info("tree command succeeded");
                    return output;
                } else {
                    logger.warn("tree command failed (code " + exitCode + "): " + output);
                }
            } catch (IOException | InterruptedException e) {
                logger.warn("tree binary not found or error occurred, falling back to find");
            }

            // Fallback using find to list up to depth 6
            ProcessBuilder findBuilder = new ProcessBuilder("find", WORKSPACE.toString(), "-maxdepth", "6", "-print");
            findBuilder.redirectErrorStream(true);
            try {
                Process process = findBuilder.start();
                String output = readProcessOutput(process);
                int exitCode = process.waitFor();
                if (exitCode == 0) {
                    logger.info("fallback find command succeeded");
                    return output;
                } else {
                    logger.error("fallback find failed: " + output);
                }
            } catch (IOException | InterruptedException e) {
                logger.error("fallback find exception: " + e.getMessage());
            }
            return null;
        }

        private String readProcessOutput(Process process) throws IOException {
            StringBuilder output = new StringBuilder();
            try (BufferedReader reader = new BufferedReader(new InputStreamReader(process.getInputStream()))) {
                String line;
                while ((line = reader.readLine()) != null) {
                    output.append(line).append("\n");
                }
            }
            return output.toString();
        }

        private boolean updateTreeFile(String treeOutput) {
            if (treeOutput == null) {
                return false;
            }
            Path treeFile = IMPORTANT_DIR.resolve("openclaw-tree.txt");
            String header = String.format(
                "# OpenClaw Workspace Tree\n# Generated: %s\n# Command: tree -a -L 6 %s\n# This file is auto‑generated by db‑maintainer\n\n",
                LocalDateTime.now().toString(), WORKSPACE
            );
            try {
                Files.write(treeFile, (header + treeOutput).getBytes("UTF-8"));
                logger.info("openclaw-tree.txt updated: " + treeFile);
                return true;
            } catch (IOException e) {
                logger.error("Failed to write openclaw-tree.txt: " + e.getMessage());
                return false;
            }
        }

        private List<Map<String, Object>> scanDocumentations() {
            List<Map<String, Object>> docs = new ArrayList<>();
            try {
                // Match *.md and **/*.md, excluding db/backups and node_modules
                List<Path> allFiles = new ArrayList<>();
                Files.walkFileTree(WORKSPACE, new SimpleFileVisitor<Path>() {
                    @Override
                    public FileVisitResult visitFile(Path file, BasicFileAttributes attrs) {
                        if (file.toString().endsWith(".md") && !Files.isSymbolicLink(file)) {
                            String pathStr = file.toString();
                            if (!pathStr.contains("db/backups") && !pathStr.contains("node_modules")) {
                                allFiles.add(file);
                            }
                        }
                        return FileVisitResult.CONTINUE;
                    }
                });

                for (Path mdFile : allFiles) {
                    String relativePath = WORKSPACE.relativize(mdFile).toString();
                    String hash = getFileHash(mdFile);
                    long mtime = Files.getLastModifiedTime(mdFile).toMillis();
                    Map<String, Object> doc = new HashMap<>();
                    doc.put("path", relativePath);
                    doc.put("hash", hash);
                    doc.put("mtime", mtime);
                    docs.add(doc);
                }
            } catch (IOException e) {
                logger.error("Error scanning documentation files: " + e.getMessage());
            }
            return docs;
        }

        private Map<String, Object> checkForChanges() {
            Map<String, Object> state = loadState();
            List<Map<String, Object>> currentDocs = scanDocumentations();
            List<String> changes = new ArrayList<>();
            Map<String, String> currentHashes = new HashMap<>();

            for (Map<String, Object> doc : currentDocs) {
                String path = (String) doc.get("path");
                String hash = (String) doc.get("hash");
                currentHashes.put(path, hash);
                Map<String, String> fileHashes = (Map<String, String>) state.getOrDefault("file_hashes", new HashMap<>());
                if (!fileHashes.containsKey(path)) {
                    changes.add("NEW: " + path);
                } else if (!fileHashes.get(path).equals(hash)) {
                    changes.add("CHANGED: " + path);
                }
            }

            Map<String, String> oldHashes = (Map<String, String>) state.getOrDefault("file_hashes", new HashMap<>());
            for (String oldPath : oldHashes.keySet()) {
                if (!currentHashes.containsKey(oldPath)) {
                    changes.add("DELETED: " + oldPath);
                }
            }

            Map<String, Object> result = new HashMap<>();
            result.put("changes", changes);
            result.put("current_hashes", currentHashes);
            return result;
        }

        private boolean updateDatabases() {
            List<Path> scripts = Arrays.asList(
                WORKSPACE.resolve("scripts").resolve("update_docs_db.py"),
                WORKSPACE.resolve("scripts").resolve("tree_indexer_v2.py")
            );
            for (Path script : scripts) {
                ProcessBuilder pb = new ProcessBuilder("python3", script.toString());
                pb.redirectErrorStream(true);
                try {
                    Process process = pb.start();
                    String output = readProcessOutput(process);
                    int exitCode = process.waitFor();
                    if (exitCode == 0) {
                        logger.info(script.getFileName() + " succeeded");
                    } else {
                        logger.error(script.getFileName() + " failed: " + output);
                        return false;
                    }
                } catch (IOException | InterruptedException e) {
                    logger.error("Exception running " + script.getFileName() + ": " + e.getMessage());
                    return false;
                }
            }
            return true;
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
                        logger.info("Backup created: " + backupName);
                    } catch (IOException e) {
                        logger.error("Failed to create backup " + backupName + ": " + e.getMessage());
                    }
                }
            }
            return LocalDateTime.now().format(DateTimeFormatter.ofPattern("yyyy-MM-dd_HH-mm"));
        }

        private void cleanupOldBackups() {
            LocalDate cutoff = LocalDate.now().minusDays(retentionDays);
            int deleted = 0;
            try (Stream<Path> stream = Files.list(BACKUP_DIR)) {
                stream.filter(p -> p.toString().endsWith(".bak"))
                      .forEach(backup -> {
                          try {
                              String name = backup.getFileName().toString();
                              String[] parts = name.split("_");
                              if (parts.length >= 2) {
                                  String datePart = parts[0];
                                  String timePart = parts[1].replace(".bak", "");
                                  try {
                                      LocalDateTime backupTime = LocalDateTime.parse(datePart + "_" + timePart,
                                          DateTimeFormatter.ofPattern("yyyy-MM-dd_HH-mm"));
                                      if (backupTime.toLocalDate().isBefore(cutoff)) {
                                          Files.delete(backup);
                                          deleted++;
                                          logger.info("Deleted old backup: " + name);
                                      }
                                  } catch (Exception e) {
                                      logger.warn("Could not parse backup date: " + name);
                                  }
                              } else {
                                  logger.warn("Could not parse backup date: " + name);
                              }
                          } catch (IOException e) {
                              logger.warn("Could not delete backup: " + backup.getFileName());
                          }
                      });
            } catch (IOException e) {
                logger.error("Error listing backup directory: " + e.getMessage());
            }
            if (deleted == 0) {
                logger.info("No old backups to delete");
            } else {
                logger.info("Deleted " + deleted + " old backups (> " + retentionDays + " days)");
            }
        }

        public void runCycle() {
            logger.info("============================================================");
            logger.info("DB Maintenance cycle start");
            logger.info("============================================================");

            Map<String, Object> state = loadState();

            // Tree command and update file
            logger.info("Running tree command (depth 6)...");
            String treeOutput = runTreeCommand();
            if (treeOutput != null) {
                updateTreeFile(treeOutput);
                state.put("last_tree_update", LocalDateTime.now().toString());
            }

            // DB updates
            logger.info("Updating docs.db and tree.db...");
            if (updateDatabases()) {
                logger.info("Databases updated");
            }

            // Check for docs changes and maybe trigger DB update (already done above)
            Map<String, Object> changeResult = checkForChanges();
            List<String> changes = (List<String>) changeResult.get("changes");
            if (!changes.isEmpty()) {
                logger.info("Found " + changes.size() + " docs changes");
                for (int i = 0; i < Math.min(10, changes.size()); i++) {
                    logger.info(changes.get(i));
                }
            }

            // Save updated hashes to state
            Map<String, String> currentHashes = (Map<String, String>) changeResult.get("current_hashes");
            Map<String, Object> updatedState = new HashMap<>(state);
            updatedState.put("file_hashes", currentHashes);
            saveState(updatedState);
        }
    }

    // Simple JSON parser and serializer (sufficient for this use case)
    private static Map<String, Object> parseJson(String json) {
        Map<String, Object> map = new HashMap<>();
        json = json.trim();
        if (json.startsWith("{") && json.endsWith("}")) {
            json = json.substring(1, json.length() - 1);
            String[] pairs = json.split(",(?=(?:[^\"]*\"[^\"]*\")*[^\"]*$)");
            for (String pair : pairs) {
                String[] keyValue = pair.split(":", 2);
                if (keyValue.length == 2) {
                    String key = keyValue[0].trim().replace("\"", "");
                    String value = keyValue[1].trim();
                    if (value.startsWith("\"") && value.endsWith("\"")) {
                        map.put(key, value.substring(1, value.length() - 1));
                    } else if (value.equals("null")) {
                        map.put(key, null);
                    } else if (value.startsWith("{") && value.endsWith("}")) {
                        // Nested object (e.g., file_hashes)
                        map.put(key, parseJson(value));
                    } else {
                        // Try to parse as number
                        try {
                            if (value.contains(".")) {
                                map.put(key, Double.parseDouble(value));
                            } else {
                                map.put(key, Long.parseLong(value));
                            }
                        } catch (NumberFormatException e) {
                            map.put(key, value);
                        }
                    }
                }
            }
        }
        return map;
    }

    private static String toJson(Map<String, Object> map) {
        StringBuilder sb = new StringBuilder("{");
        boolean first = true;
        for (Map.Entry<String, Object> entry : map.entrySet()) {
            if (!first) sb.append(",");
            first = false;
            sb.append("\"").append(entry.getKey()).append("\":");
            Object value = entry.getValue();
            if (value == null) {
                sb.append("null");
            } else if (value instanceof String) {
                sb.append("\"").append(escapeJson((String) value)).append("\"");
            } else if (value instanceof Map) {
                sb.append(toJson((Map<String, Object>) value));
            } else if (value instanceof Number) {
                sb.append(value);
            } else if (value instanceof List) {
                sb.append(toJsonList((List<?>) value));
            } else {
                sb.append("\"").append(escapeJson(value.toString())).append("\"");
            }
        }
        sb.append("}");
        return sb.toString();
    }

    private static String toJsonList(List<?> list) {
        StringBuilder sb = new StringBuilder("[");
        boolean first = true;
        for (Object item : list) {
            if (!first) sb.append(",");
            first = false;
            if (item == null) {
                sb.append("null");
            } else if (item instanceof String) {
                sb.append("\"").append(escapeJson((String) item)).append("\"");
            } else if (item instanceof Map) {
                sb.append(toJson((Map<String, Object>) item));
            } else if (item instanceof Number) {
                sb.append(item);
            } else {
                sb.append("\"").append(escapeJson(item.toString())).append("\"");
            }
        }
        sb.append("]");
        return sb.toString();
    }

    private static String escapeJson(String s) {
        return s.replace("\\", "\\\\")
                .replace("\"", "\\\"")
                .replace("\n", "\\n")
                .replace("\r", "\\r")
                .replace("\t", "\\t");
    }

    public static void main(String[] args) {
        DatabaseMaintainer maintainer = new DatabaseMaintainer();
        maintainer.runCycle();
    }
}
