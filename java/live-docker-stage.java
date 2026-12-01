// abstraction-provenance: {"artifact_sha256": "0c9f83c23b51d71d385c701c8289d5e5b8601c92a7b9e5be052ddec31a0b9d0a", "source_sha256": "f80a900286765830dfb91de220857506ed88663a8668786b6365aaac97d1846b", "target_language": "java"}
// live-docker-stage.sh — portiert nach java
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/lib/live-docker-stage.sh
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.nio.file.*;
import java.util.*;
import java.util.stream.Stream;

public class LiveDockerStage {

    /**
     * Stages the source tree by archiving from /src and extracting to the destination directory,
     * excluding specified paths.
     */
    public static void openclawLiveStageSourceTree(String destDir) throws IOException {
        if (destDir == null || destDir.trim().isEmpty()) {
            throw new IllegalArgumentException("destination directory required");
        }

        Path destPath = Paths.get(destDir);
        Files.createDirectories(destPath);

        // Build tar command to archive /src with exclusions
        List<String> tarArgs = new ArrayList<>();
        tarArgs.add("tar");
        tarArgs.add("-C");
        tarArgs.add("/src");
        tarArgs.add("--warning=no-file-changed");
        tarArgs.add("--ignore-failed-read");
        tarArgs.addAll(Arrays.asList(
            "--exclude=.git",
            "--exclude=node_modules",
            "--exclude=dist",
            "--exclude=ui/dist",
            "--exclude=ui/node_modules",
            "--exclude=.pnpm-store",
            "--exclude=.tmp",
            "--exclude=.tmp-precommit-venv",
            "--exclude=.worktrees",
            "--exclude=__openclaw_vitest__",
            "--exclude=relay.sock",
            "--exclude=*.sock",
            "--exclude=*/*.sock",
            "--exclude=apps/*/.build",
            "--exclude=apps/*/*.bun-build",
            "--exclude=apps/*/.gradle",
            "--exclude=apps/*/.kotlin",
            "--exclude=apps/*/build"
        ));
        tarArgs.add("-cf");
        tarArgs.add("-");
        tarArgs.add(".");

        ProcessBuilder pb = new ProcessBuilder(tarArgs);
        pb.redirectErrorStream(true);
        Process proc = pb.start();

        // Pipe output of tar to input of second tar command
        ProcessBuilder pb2 = new ProcessBuilder("tar", "-C", destDir, "-xf", "-");
        pb2.redirectErrorStream(true);
        Process proc2 = pb2.start();

        // Stream output from first process to input of second
        Thread pipeThread = new Thread(() -> {
            try (InputStream is = proc.getInputStream();
                 OutputStream os = proc2.getOutputStream()) {
                is.transferTo(os);
            } catch (IOException e) {
                // Ignore, let process handle failure
            }
        });
        pipeThread.start();

        try {
            proc.waitFor();
            pipeThread.join();
            proc2.waitFor();
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            throw new IOException("Process interrupted", e);
        }

        int status = proc.exitValue();
        if (status > 1) {
            throw new IOException("tar command failed with status: " + status);
        }

        int status2 = proc2.exitValue();
        if (status2 != 0) {
            throw new IOException("second tar command failed with status: " + status2);
        }
    }

    /**
     * Creates symbolic links in the destination directory to runtime artifacts in /app.
     * Sets OPENCLAW_BUNDLED_PLUGINS_DIR if applicable.
     */
    public static void openclawLiveLinkRuntimeTree(String destDir) throws IOException {
        if (destDir == null || destDir.trim().isEmpty()) {
            throw new IllegalArgumentException("destination directory required");
        }

        Path destPath = Paths.get(destDir);

        // Link node_modules
        Path nodeModulesSrc = Paths.get("/app/node_modules");
        Path nodeModulesDest = destPath.resolve("node_modules");
        if (Files.exists(nodeModulesDest)) {
            Files.deleteIfExists(nodeModulesDest);
        }
        if (Files.exists(nodeModulesSrc)) {
            Files.createSymbolicLink(nodeModulesDest, nodeModulesSrc);
        }

        // Link dist
        Path distSrc = Paths.get("/app/dist");
        Path distDest = destPath.resolve("dist");
        if (Files.exists(distDest)) {
            Files.deleteIfExists(distDest);
        }
        if (Files.exists(distSrc)) {
            Files.createSymbolicLink(distDest, distSrc);
        }

        // Set OPENCLAW_BUNDLED_PLUGINS_DIR
        Path ext1 = Paths.get("/app/dist-runtime/extensions");
        Path ext2 = Paths.get("/app/dist/extensions");
        if (Files.isDirectory(ext1)) {
            System.setProperty("OPENCLAW_BUNDLED_PLUGINS_DIR", ext1.toString());
        } else if (Files.isDirectory(ext2)) {
            System.setProperty("OPENCLAW_BUNDLED_PLUGINS_DIR", ext2.toString());
        }
    }

    /**
     * Stages the user's OpenClaw state directory to the destination,
     * excluding certain subdirectories and creating a symlink for workspace.
     */
    public static void openclawLiveStageStateDir(String destDir) throws IOException {
        if (destDir == null || destDir.trim().isEmpty()) {
            throw new IllegalArgumentException("destination directory required");
        }

        String home = System.getProperty("user.home");
        if (home == null) {
            throw new IllegalStateException("user.home system property not set");
        }
        Path sourceDir = Paths.get(home, ".openclaw");
        Path destPath = Paths.get(destDir);

        Files.createDirectories(destPath);

        if (Files.isDirectory(sourceDir)) {
            // Build tar command with exclusions
            List<String> tarArgs = new ArrayList<>();
            tarArgs.add("tar");
            tarArgs.add("-C");
            tarArgs.add(sourceDir.toString());
            tarArgs.add("--warning=no-file-changed");
            tarArgs.add("--ignore-failed-read");
            tarArgs.addAll(Arrays.asList(
                "--exclude=workspace",
                "--exclude=sandboxes",
                "--exclude=relay.sock",
                "--exclude=*.sock",
                "--exclude=*/*.sock"
            ));
            tarArgs.add("-cf");
            tarArgs.add("-");
            tarArgs.add(".");

            ProcessBuilder pb = new ProcessBuilder(tarArgs);
            pb.redirectErrorStream(true);
            Process proc = pb.start();

            ProcessBuilder pb2 = new ProcessBuilder("tar", "-C", destDir, "-xf", "-");
            pb2.redirectErrorStream(true);
            Process proc2 = pb2.start();

            Thread pipeThread = new Thread(() -> {
                try (InputStream is = proc.getInputStream();
                     OutputStream os = proc2.getOutputStream()) {
                    is.transferTo(os);
                } catch (IOException e) {
                    // Ignore
                }
            });
            pipeThread.start();

            try {
                proc.waitFor();
                pipeThread.join();
                proc2.waitFor();
            } catch (InterruptedException e) {
                Thread.currentThread().interrupt();
                throw new IOException("Process interrupted", e);
            }

            int status = proc.exitValue();
            if (status > 1) {
                throw new IOException("tar command failed with status: " + status);
            }

            int status2 = proc2.exitValue();
            if (status2 != 0) {
                throw new IOException("second tar command failed with status: " + status2);
            }

            // Ensure write permissions
            try {
                Process chmodProc = new ProcessBuilder("chmod", "-R", "u+rwX", destDir).start();
                chmodProc.waitFor();
            } catch (InterruptedException e) {
                Thread.currentThread().interrupt();
            }

            // Create symlink for workspace if source exists and dest does not
            Path srcWorkspace = sourceDir.resolve("workspace");
            Path destWorkspace = destPath.resolve("workspace");
            if (Files.isDirectory(srcWorkspace) && !Files.exists(destWorkspace)) {
                Files.createSymbolicLink(destWorkspace, srcWorkspace);
            }
        }

        System.setProperty("OPENCLAW_STATE_DIR", destDir);
        System.setProperty("OPENCLAW_CONFIG_PATH", destDir + "/openclaw.json");
    }

    /**
     * Runs the config normalization script if the config file exists.
     */
    public static void openclawLivePrepareStagedConfig() throws IOException {
        String configPath = System.getProperty("OPENCLAW_CONFIG_PATH");
        if (configPath == null || configPath.isEmpty()) {
            return;
        }

        Path config = Paths.get(configPath);
        if (!Files.isRegularFile(config)) {
            return;
        }

        ProcessBuilder pb = new ProcessBuilder(
            "node", "--import", "tsx", "/src/scripts/live-docker-normalize-config.ts"
        );
        pb.directory(new File("/app"));
        try {
            Process proc = pb.start();
            int exitCode = proc.waitFor();
            if (exitCode != 0) {
                throw new IOException("Config normalization script failed with exit code: " + exitCode);
            }
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            throw new IOException("Process interrupted", e);
        }
    }

    // Example usage (not required, but for demonstration)
    public static void main(String[] args) throws IOException {
        if (args.length < 1) {
            System.err.println("Usage: java LiveDockerStage <dest-dir>");
            System.exit(1);
        }

        String destDir = args[0];

        openclawLiveStageSourceTree(destDir);
        openclawLiveLinkRuntimeTree(destDir);
        openclawLiveStageStateDir(destDir);
        openclawLivePrepareStagedConfig();
    }
}
