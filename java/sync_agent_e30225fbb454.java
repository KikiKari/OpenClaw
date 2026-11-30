// abstraction-provenance: {"artifact_sha256": "ececd594a275ac4f4280acad9767c692dff1c5dfa6c0d65677ced8e3210cc7a1", "source_sha256": "b32d66307e1a3da0f8c6d75edd5baa6dc5d44def64694504db90e3150bc4ac19", "target_language": "java"}
// sync_agent.py — portiert nach java
// Quelle: python, OpenClaw@gateway1:skills/clawhub-git-sync-agent/scripts/sync_agent.py
// Erzeugt: 2026-11-30 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.nio.file.*;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;
import java.util.*;
import java.util.stream.Collectors;
import java.util.zip.GZIPOutputStream;

public class SyncAgent {
    private static final Path CLAWHUB_DIR = Paths.get("/home/openclaw/.openclaw/workspace/skills");
    private static final Path GIT_DIR = Paths.get("/home/openclaw/.openclaw/workspace/git/skills");
    private static final Path STATE_FILE = Paths.get("/home/openclaw/.openclaw/workspace/db/sync_state.json");
    private static final Path BACKUP_ROOT = Paths.get("/home/openclaw/.openclaw/workspace/backups/sync_agent");

    private static final String[] IMPORT_PATHS = {"/home/openclaw/.openclaw/workspace/scripts"};
    private static final DateTimeFormatter TIMESTAMP_FORMAT = DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm:ss");
    private static final DateTimeFormatter BACKUP_TIMESTAMP_FORMAT = DateTimeFormatter.ofPattern("yyyyMMddHHmmss");

    // Placeholder for imported functions from sync_clawhub_git
    // In practice, these would be implemented in a separate class or as native calls
    private static boolean syncToGit(String skillName, boolean dryRun) {
        // Simulate sync to git (replace with actual implementation)
        log("sync_to_git called for " + skillName);
        return true;
    }

    private static boolean syncToClawhub(String skillName, boolean dryRun) {
        // Simulate sync to clawhub (replace with actual implementation)
        log("sync_to_clawhub called for " + skillName);
        return true;
    }

    private static void log(String message) {
        System.out.println(LocalDateTime.now().format(TIMESTAMP_FORMAT) + " - " + message);
    }

    private static void log(String message, String level) {
        System.out.println(LocalDateTime.now().format(TIMESTAMP_FORMAT) + " - " + level + " - " + message);
    }

    private static boolean validateSkill(Path skillPath) {
        // Simulate validation
        return Files.exists(skillPath.resolve("SKILL.md"));
    }

    private static String getFileHash(Path file) {
        try {
            MessageDigest digest = MessageDigest.getInstance("SHA-256");
            byte[] encoded = Files.readAllBytes(file);
            byte[] hash = digest.digest(encoded);
            return bytesToHex(hash);
        } catch (Exception e) {
            log("Error hashing file " + file + ": " + e.getMessage(), "ERROR");
            return "";
        }
    }

    private static String bytesToHex(byte[] bytes) {
        StringBuilder sb = new StringBuilder();
        for (byte b : bytes) {
            sb.append(String.format("%02x", b));
        }
        return sb.toString();
    }

    private static Map<String, String> loadState() {
        if (Files.exists(STATE_FILE)) {
            try (Reader reader = Files.newBufferedReader(STATE_FILE)) {
                Gson gson = new GsonBuilder().setPrettyPrinting().create();
                return gson.fromJson(reader, Map.class);
            } catch (Exception e) {
                log("Error loading state: " + e.getMessage(), "ERROR");
            }
        }
        Map<String, Object> state = new HashMap<>();
        state.put("sync_history", new ArrayList<>());
        state.put("pending", new ArrayList<>());
        return state;
    }

    private static void saveState(Map<String, Object> state) {
        try {
            Files.createDirectories(STATE_FILE.getParent());
            Gson gson = new GsonBuilder().setPrettyPrinting().create();
            String json = gson.toJson(state);
            Files.write(STATE_FILE, json.getBytes(), StandardOpenOption.CREATE, StandardOpenOption.WRITE, StandardOpenOption.TRUNCATE_EXISTING);
        } catch (Exception e) {
            log("Error saving state: " + e.getMessage(), "ERROR");
        }
    }

    private static Set<String> getAllSkills() {
        Set<String> clawhubSkills = new HashSet<>();
        Set<String> gitSkills = new HashSet<>();

        try {
            if (Files.exists(CLAWHUB_DIR)) {
                try (Stream<Path> stream = Files.list(CLAWHUB_DIR)) {
                    clawhubSkills = stream
                            .filter(Files::isDirectory)
                            .map(Path::getFileName)
                            .map(Path::toString)
                            .filter(name -> !name.startsWith(".") && !name.startsWith("_"))
                            .filter(name -> Files.exists(CLAWHUB_DIR.resolve(name).resolve("SKILL.md")))
                            .collect(Collectors.toSet());
                }
            }

            if (Files.exists(GIT_DIR)) {
                try (Stream<Path> stream = Files.list(GIT_DIR)) {
                    gitSkills = stream
                            .filter(Files::isDirectory)
                            .map(Path::getFileName)
                            .map(Path::toString)
                            .filter(name -> !name.startsWith(".") && !name.startsWith("_"))
                            .filter(name -> Files.exists(GIT_DIR.resolve(name).resolve("SKILL.md")))
                            .collect(Collectors.toSet());
                }
            }
        } catch (IOException e) {
            log("Error scanning skill directories: " + e.getMessage(), "ERROR");
        }

        Set<String> all = new HashSet<>(clawhubSkills);
        all.addAll(gitSkills);
        return all;
    }

    private static void initGitRepo(Path skillPath, String skillName) {
        Path gitDir = skillPath.resolve(".git");
        if (!Files.exists(gitDir)) {
            try {
                ProcessBuilder pb = new ProcessBuilder("git", "init");
                pb.directory(skillPath.toFile());
                pb.redirectErrorStream(true);
                Process p = pb.start();
                p.waitFor();

                pb = new ProcessBuilder("git", "add", ".");
                pb.directory(skillPath.toFile());
                pb.redirectErrorStream(true);
                p = pb.start();
                p.waitFor();

                pb = new ProcessBuilder("git", "commit", "-m", "Initial commit: " + skillName + " skill");
                pb.directory(skillPath.toFile());
                pb.redirectErrorStream(true);
                p = pb.start();
                p.waitFor();

                log("Git initialized for " + skillName);
            } catch (Exception e) {
                log("Error initializing git repo: " + e.getMessage(), "ERROR");
            }
        }
    }

    private static void backupSkillDir(Path skillPath, String skillName) {
        if (!Files.exists(skillPath)) {
            return;
        }
        try {
            String timestamp = LocalDateTime.now().format(BACKUP_TIMESTAMP_FORMAT);
            Path backupDir = BACKUP_ROOT.resolve(timestamp);
            Files.createDirectories(backupDir);
            String archiveName = skillName + "_" + timestamp + ".tar.gz";
            Path archivePath = backupDir.resolve(archiveName);
            createTarGzArchive(skillPath, archivePath);
            log("Backup created for " + skillName + " at " + archivePath);
        } catch (Exception e) {
            log("Error creating backup: " + e.getMessage(), "ERROR");
        }
    }

    private static void createTarGzArchive(Path sourceDir, Path destArchive) throws IOException {
        try (FileOutputStream fos = new FileOutputStream(destArchive.toFile());
             GZIPOutputStream gos = new GZIPOutputStream(fos);
             TarArchiveOutputStream taos = new TarArchiveOutputStream(gos)) {

            taos.setLongFileMode(TarArchiveOutputStream.LONGFILE_GNU);

            Files.walk(sourceDir)
                    .filter(path -> !Files.isDirectory(path) && !path.toString().contains(".git"))
                    .forEach(path -> {
                        try {
                            String entryName = sourceDir.relativize(path).toString().replace("\\", "/");
                            TarArchiveEntry tarEntry = new TarArchiveEntry(path.toFile(), entryName);
                            taos.putArchiveEntry(tarEntry);
                            Files.copy(path, taos);
                            taos.closeArchiveEntry();
                        } catch (IOException e) {
                            log("Error adding file to archive: " + e.getMessage(), "ERROR");
                        }
                    });
        }
    }

    private static Map<String, String> getHashes(Path skillDir) {
        Map<String, String> hashes = new HashMap<>();
        try {
            Files.walk(skillDir)
                    .filter(Files::isRegularFile)
                    .filter(path -> !path.toString().contains(".git"))
                    .forEach(path -> {
                        String relativePath = skillDir.relativize(path).toString().replace("\\", "/");
                        hashes.put(relativePath, getFileHash(path));
                    });
        } catch (IOException e) {
            log("Error computing hashes: " + e.getMessage(), "ERROR");
        }
        return hashes;
    }

    private static String syncSkillBidirectional(String skillName, boolean dryRun) {
        Path clawhubPath = CLAWHUB_DIR.resolve(skillName);
        Path gitPath = GIT_DIR.resolve(skillName);

        if (Files.exists(clawhubPath) && !Files.exists(gitPath)) {
            log("NEW in ClawHub: " + skillName + " → syncing to Git");
            if (!dryRun) {
                backupSkillDir(clawhubPath, skillName + "_clawhub");
            }
            if (syncToGit(skillName, dryRun)) {
                if (!dryRun) {
                    initGitRepo(gitPath, skillName);
                }
                return "synced_to_git";
            }
        } else if (Files.exists(gitPath) && !Files.exists(clawhubPath)) {
            log("NEW in Git: " + skillName + " → syncing to ClawHub");
            if (!dryRun) {
                backupSkillDir(gitPath, skillName + "_git");
            }
            if (syncToClawhub(skillName, dryRun)) {
                return "synced_to_clawhub";
            }
        } else if (Files.exists(clawhubPath) && Files.exists(gitPath)) {
            if (!validateSkill(clawhubPath)) {
                log("Validation failed for ClawHub skill: " + skillName, "ERROR");
                return "error";
            }
            if (!validateSkill(gitPath)) {
                log("Validation failed for Git skill: " + skillName, "ERROR");
                return "error";
            }

            Map<String, String> clawhubHashes = getHashes(clawhubPath);
            Map<String, String> gitHashes = getHashes(gitPath);

            if (!clawhubHashes.equals(gitHashes)) {
                log("Content difference detected for: " + skillName);

                long clawhubTime = clawhubPath.toFile().lastModified();
                long gitTime = gitPath.toFile().lastModified();
                String direction = clawhubTime >= gitTime ? "to-git" : "to-clawhub";
                log("UPDATE: " + skillName + " → syncing " + direction);

                if (!dryRun) {
                    backupSkillDir(clawhubPath, skillName + "_clawhub");
                    backupSkillDir(gitPath, skillName + "_git");
                }

                boolean success;
                if (direction.equals("to-git")) {
                    success = syncToGit(skillName, dryRun);
                    if (success && !dryRun) {
                        try {
                            ProcessBuilder pb = new ProcessBuilder("git", "add", ".");
                            pb.directory(gitPath.toFile());
                            pb.redirectErrorStream(true);
                            Process p = pb.start();
                            p.waitFor();

                            String commitMsg = "Sync from ClawHub content diff: " + LocalDateTime.now().format(DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm"));
                            pb = new ProcessBuilder("git", "commit", "-m", commitMsg);
                            pb.directory(gitPath.toFile());
                            pb.redirectErrorStream(true);
                            p = pb.start();
                            p.waitFor();
                        } catch (Exception e) {
                            log("Error committing to git: " + e.getMessage(), "ERROR");
                            success = false;
                        }
                    }
                } else {
                    success = syncToClawhub(skillName, dryRun);
                }

                if (success) {
                    return direction.equals("to-git") ? "updated_git" : "updated_clawhub";
                } else {
                    log("Failed to sync " + skillName + " to Git after content diff", "ERROR");
                    return "error";
                }
            } else {
                log("Content is identical for: " + skillName);
                return "no_change";
            }
        }
        return "no_change";
    }

    public static void main(String[] args) {
        boolean dryRun = false;
        for (String arg : args) {
            if (arg.equals("--dry-run")) {
                dryRun = true;
            }
        }

        log("=== ClawHub ↔ Git Sync Agent gestartet ===");

        Map<String, Object> state = loadState();
        Set<String> allSkills = getAllSkills();
        log("Gefundene Skills: " + allSkills.size());

        Map<String, List<String>> results = new HashMap<>();
        results.put("synced_to_git", new ArrayList<>());
        results.put("synced_to_clawhub", new ArrayList<>());
        results.put("updated_git", new ArrayList<>());
        results.put("updated_clawhub", new ArrayList<>());
        results.put("no_change", new ArrayList<>());
        results.put("errors", new ArrayList<>());

        List<String> sortedSkills = new ArrayList<>(allSkills);
        Collections.sort(sortedSkills);

        for (String skill : sortedSkills) {
            try {
                String result = syncSkillBidirectional(skill, dryRun);
                results.get(result).add(skill);
            } catch (Exception e) {
                log("ERROR syncing " + skill + ": " + e.getMessage(), "ERROR");
                results.get("errors").add(skill);
            }
        }

        log("\n=== SYNC ZUSAMMENFASSUNG ===");
        log("Neu in Git: " + results.get("synced_to_git").size() + " - " + results.get("synced_to_git"));
        log("Neu in ClawHub: " + results.get("synced_to_clawhub").size() + " - " + results.get("synced_to_clawhub"));
        log("Git aktualisiert: " + results.get("updated_git").size() + " - " + results.get("updated_git"));
        log("ClawHub aktualisiert: " + results.get("updated_clawhub").size() + " - " + results.get("updated_clawhub"));
        log("Keine Änderung: " + results.get("no_change").size());
        log("Fehler: " + results.get("errors").size() + " - " + results.get("errors"));

        if (!dryRun) {
            List<Map<String, Object>> history = (List<Map<String, Object>>) state.get("sync_history");
            if (history == null) {
                history = new ArrayList<>();
                state.put("sync_history", history);
            }
            Map<String, Object> entry = new HashMap<>();
            entry.put("timestamp", LocalDateTime.now().toString());
            entry.put("results", results);
            history.add(entry);

            while (history.size() > 100) {
                history.remove(0);
            }

            saveState(state);
        }

        log("=== Sync Agent beendet ===\n");
    }
}
