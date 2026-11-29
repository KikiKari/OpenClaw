// abstraction-provenance: {"artifact_sha256": "4295f902d77d08acbce31e761326edf862d0f98942a031863477f4bb690ba151", "source_sha256": "4c10c6b6fd911cb95da119f761f402073d1a836cab6b40a9f3b989536d5df5ec", "target_language": "java"}
// git_publish.py — portiert nach java
// Quelle: python, OpenClaw@gateway1:skills/git-publish-agent/scripts/git_publish.py
// auch in: OpenClaw@gateway2:skills/git-publish-agent/scripts/git_publish.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

import java.io.BufferedReader;
import java.io.IOException;
import java.io.InputStreamReader;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;
import java.util.ArrayList;
import java.util.List;

/**
 * Git Publish Agent - Automatisierte Skill-Veröffentlichung
 */
public class GitPublish {

    private static final Path SKILLS_DIR = Paths.get(System.getProperty("user.home"), ".openclaw", "workspace", "skills");

    /**
     * Commit skill changes.
     */
    private static boolean gitCommit(Path skillPath, String message) {
        if (message == null || message.isEmpty()) {
            message = "[skill] Auto-update " + skillPath.getFileName().toString() + " - " + 
                     LocalDateTime.now().format(DateTimeFormatter.ISO_LOCAL_DATE_TIME);
        }

        try {
            // git add
            Process addProcess = new ProcessBuilder("git", "add", skillPath.toString())
                    .directory(SKILLS_DIR.getParent().toFile())
                    .start();
            addProcess.waitFor();

            // git commit
            Process commitProcess = new ProcessBuilder("git", "commit", "-m", message)
                    .directory(SKILLS_DIR.getParent().toFile())
                    .start();
            commitProcess.waitFor();
            
            return commitProcess.exitValue() == 0;
        } catch (IOException | InterruptedException e) {
            e.printStackTrace();
            return false;
        }
    }

    /**
     * Publish to ClawHub.
     */
    private static class ClawHubResult {
        boolean success;
        String output;
        
        ClawHubResult(boolean success, String output) {
            this.success = success;
            this.output = output;
        }
    }
    
    private static ClawHubResult clawhubPublish(String skillName) {
        Path skillPath = SKILLS_DIR.resolve(skillName);
        try {
            Process process = new ProcessBuilder(
                "clawhub", "publish", skillPath.toString(),
                "--slug", skillName,
                "--version", "1.0.0"
            ).start();
            
            process.waitFor();
            
            StringBuilder output = new StringBuilder();
            try (BufferedReader reader = new BufferedReader(new InputStreamReader(process.getInputStream()))) {
                String line;
                while ((line = reader.readLine()) != null) {
                    output.append(line).append("\n");
                }
            }
            
            return new ClawHubResult(process.exitValue() == 0, output.toString());
        } catch (IOException | InterruptedException e) {
            e.printStackTrace();
            return new ClawHubResult(false, e.getMessage());
        }
    }

    /**
     * Publish all changed skills with rate limiting.
     */
    private static void batchPublish() {
        try {
            // Check git status
            Process statusProcess = new ProcessBuilder("git", "status", "--short", SKILLS_DIR.toString())
                    .start();
            statusProcess.waitFor();

            List<String> changed = new ArrayList<>();
            try (BufferedReader reader = new BufferedReader(new InputStreamReader(statusProcess.getInputStream()))) {
                String line;
                while ((line = reader.readLine()) != null) {
                    line = line.trim();
                    if (!line.isEmpty() && line.contains("skills/")) {
                        String skill = line.split("skills/")[1].split("/")[0];
                        if (!changed.contains(skill)) {
                            changed.add(skill);
                        }
                    }
                }
            }

            System.out.println("Changed skills: " + changed);

            // Publish with delay (max 5 per batch)
            int count = 0;
            for (String skill : changed) {
                if (count >= 5) break;
                
                if (count > 0) {
                    System.out.println("Waiting 15min for rate limit...");
                    // In real: Thread.sleep(900000);
                }

                System.out.println("Publishing " + skill + "...");
                boolean commitOk = gitCommit(SKILLS_DIR.resolve(skill), null);
                if (commitOk) {
                    ClawHubResult result = clawhubPublish(skill);
                    System.out.println("  " + (result.success ? "✓" : "✗") + " " + result.output);
                }
                count++;
            }
        } catch (IOException | InterruptedException e) {
            e.printStackTrace();
        }
    }

    public static void main(String[] args) {
        String skill = null;
        boolean publishAll = false;
        boolean noPublish = false;
        String message = null;

        // Simple argument parsing
        for (int i = 0; i < args.length; i++) {
            switch (args[i]) {
                case "--skill":
                    if (i + 1 < args.length) {
                        skill = args[++i];
                    }
                    break;
                case "--all":
                    publishAll = true;
                    break;
                case "--no-publish":
                    noPublish = true;
                    break;
                case "--message":
                    if (i + 1 < args.length) {
                        message = args[++i];
                    }
                    break;
            }
        }

        if (skill != null) {
            Path skillPath = SKILLS_DIR.resolve(skill);
            if (noPublish) {
                gitCommit(skillPath, message);
            } else {
                gitCommit(skillPath, message);
                clawhubPublish(skill);
            }
        } else if (publishAll) {
            batchPublish();
        } else {
            System.out.println("Use --skill <name> or --all");
        }
    }
}
