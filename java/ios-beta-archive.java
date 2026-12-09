// abstraction-provenance: {"artifact_sha256": "e62d669bbe1033c7f01faea0d8af799d283bb28fa93f517e321d8fe172a85197", "source_sha256": "2cdcdc862375b173b06398d139b611f6f002e0435191f56d26d3e48a3cef02cf", "target_language": "java"}
// ios-beta-archive.sh — portiert nach java
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/ios-beta-archive.sh
// Erzeugt: 2026-12-09 durch ABSTRACTIONS_MANAGER.py

import java.io.BufferedReader;
import java.io.IOException;
import java.io.InputStreamReader;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.HashMap;
import java.util.Map;

public class IosBetaArchive {

    private static final String ROOT_DIR = getRootDirectory();
    private static final Map<String, String> ARGUMENTS = new HashMap<>();

    public static void main(String[] args) {
        if (args.length == 0) {
            usage();
            System.exit(0);
        }

        for (int i = 0; i < args.length; i++) {
            if ("--".equals(args[i])) {
                i++;
                continue;
            }

            if ("--build-number".equals(args[i])) {
                if (i + 1 < args.length) {
                    ARGUMENTS.put("BUILD_NUMBER", args[++i]);
                }
                continue;
            }

            if ("-h".equals(args[i]) || "--help".equals(args[i])) {
                usage();
                System.exit(0);
            }

            System.err.println("Unknown argument: " + args[i]);
            usage();
            System.exit(1);
        }

        executeFastlaneCommand();
    }

    private static void usage() {
        System.out.println("Usage:");
        System.out.println("  scripts/ios-beta-archive.sh [--build-number 7]");
        System.out.println();
        System.out.println("Archives and exports a beta-release IPA locally without uploading.");
    }

    private static String getRootDirectory() {
        Path currentPath = Paths.get("").toAbsolutePath();
        try {
            return currentPath.getParent().toString();
        } catch (Exception e) {
            throw new RuntimeException("Failed to determine root directory", e);
        }
    }

    private static void executeFastlaneCommand() {
        String buildNumber = ARGUMENTS.getOrDefault("BUILD_NUMBER", System.getenv("IOS_BETA_BUILD_NUMBER"));
        String fastlaneCommand = String.format("cd \"%s/apps/ios\" && IOS_BETA_BUILD_NUMBER=\"%s\" fastlane ios beta_archive",
                ROOT_DIR, buildNumber);

        try {
            ProcessBuilder processBuilder = new ProcessBuilder("bash", "-c", fastlaneCommand);
            processBuilder.inheritIO();
            Process process = processBuilder.start();
            int exitCode = process.waitFor();
            System.exit(exitCode);
        } catch (IOException | InterruptedException e) {
            System.err.println("Error executing fastlane command: " + e.getMessage());
            System.exit(1);
        }
    }
}
