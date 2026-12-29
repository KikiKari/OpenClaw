// abstraction-provenance: {"artifact_sha256": "670586efa30adacf64e6d506688fa705a54f4a2808d65ac73155b6ada5725981", "source_sha256": "9b573d1d5f5751c3fe5bb1eb243725ffb174987da9e458632a295c541458b2a0", "target_language": "java"}
// run-openclaw-podman.sh — portiert nach java
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/run-openclaw-podman.sh
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.nio.file.*;
import java.security.SecureRandom;
import java.util.*;
import java.util.stream.*;

public class RunOpenClawPodman {

    public static void main(String[] args) throws Exception {
        // Parse command line arguments
        List<String> argList = new ArrayList<>(Arrays.asList(args));
        boolean runSetup = false;
        List<String> setupArgs = new ArrayList<>();

        if (!argList.isEmpty()) {
            String firstArg = argList.get(0);
            if (firstArg.equals("setup-host")) {
                // Legacy: setup-host -> run the Podman setup script
                argList.remove(0);
                String repoRoot = resolveRepoRoot();
                String setupPodman = repoRoot + "/scripts/podman/setup.sh";
                if (new File(setupPodman).isFile()) {
                    runExternalScript(setupPodman, argList.toArray(new String[0]));
                    return;
                }
                setupPodman = repoRoot + "/setup-podman.sh";
                if (new File(setupPodman).isFile()) {
                    runExternalScript(setupPodman, argList.toArray(new String[0]));
                    return;
                }
                System.err.println("Podman setup script not found. Run from repo root: ./scripts/podman/setup.sh");
                System.exit(1);
            } else if (firstArg.equals("launch")) {
                argList.remove(0);
            }
        }

        if (!argList.isEmpty() && (argList.get(0).equals("setup") || argList.get(0).equals("onboard"))) {
            runSetup = true;
            setupArgs.addAll(argList.subList(1, argList.size()));
            argList.clear();
        }

        // Determine effective user and home
        String effectiveUser = System.getProperty("user.name");
        String effectiveHome = System.getenv("HOME");
        if (effectiveHome == null || effectiveHome.isEmpty()) {
            effectiveHome = resolveUserHome(effectiveUser);
        }
        if (effectiveHome == null || effectiveHome.isEmpty()) {
            effectiveHome = "/tmp";
        }

        // Validate effective home
        if (!effectiveHome.startsWith("/")) {
            fail("Invalid effective home: expected an absolute path.");
        }
        if (effectiveHome.contains("//")) {
            fail("Invalid effective home: repeated slashes are not allowed.");
        }
        if (effectiveHome.contains("/./") || effectiveHome.endsWith("/.") || effectiveHome.contains("/../") || effectiveHome.endsWith("/..")) {
            fail("Invalid effective home: dot path segments are not allowed.");
        }

        // Determine config and env paths
        String configDir = System.getenv("OPENCLAW_CONFIG_DIR");
        if (configDir == null || configDir.isEmpty()) {
            configDir = effectiveHome + "/.openclaw";
        }
        String envFile = System.getenv("OPENCLAW_PODMAN_ENV");
        if (envFile == null || envFile.isEmpty()) {
            envFile = configDir + "/.env";
        }
        String workspaceDir = System.getenv("OPENCLAW_WORKSPACE_DIR");
        if (workspaceDir == null || workspaceDir.isEmpty()) {
            workspaceDir = configDir + "/workspace";
        }

        // Load env file if exists
        Map<String, String> envMap = new HashMap<>();
        if (new File(envFile).isFile()) {
            loadPodmanEnvFile(envFile, envMap);
        }

        // Override with environment variables (from parent process)
        envMap.putIfAbsent("OPENCLAW_CONFIG_DIR", configDir);
        envMap.putIfAbsent("OPENCLAW_PODMAN_ENV", envFile);
        envMap.putIfAbsent("OPENCLAW_WORKSPACE_DIR", workspaceDir);

        configDir = envMap.getOrDefault("OPENCLAW_CONFIG_DIR", configDir);
        envFile = envMap.getOrDefault("OPENCLAW_PODMAN_ENV", envFile);
        workspaceDir = envMap.getOrDefault("OPENCLAW_WORKSPACE_DIR", workspaceDir);

        String containerName = envMap.getOrDefault("OPENCLAW_PODMAN_CONTAINER", "openclaw");
        String openclawImage = envMap.getOrDefault("OPENCLAW_PODMAN_IMAGE", envMap.getOrDefault("OPENCLAW_IMAGE", "openclaw:local"));
        String podmanPull = envMap.getOrDefault("OPENCLAW_PODMAN_PULL", "never");
        String hostGatewayPortStr = envMap.getOrDefault("OPENCLAW_PODMAN_GATEWAY_HOST_PORT", envMap.getOrDefault("OPENCLAW_GATEWAY_PORT", "18789"));
        String hostBridgePortStr = envMap.getOrDefault("OPENCLAW_PODMAN_BRIDGE_HOST_PORT", envMap.getOrDefault("OPENCLAW_BRIDGE_PORT", "18790"));
        String publishHost = envMap.getOrDefault("OPENCLAW_PODMAN_PUBLISH_HOST", "127.0.0.1");
        String gatewayBind = envMap.getOrDefault("OPENCLAW_GATEWAY_BIND", resolveConfigGatewayBind(configDir));
        if (gatewayBind == null || gatewayBind.isEmpty()) {
            gatewayBind = "lan";
        }
        String podmanUserns = envMap.getOrDefault("OPENCLAW_PODMAN_USERNS", "keep-id");
        String bindMountOptions = envMap.getOrDefault("OPENCLAW_BIND_MOUNT_OPTIONS", "");

        // Validate values
        validateSingleLineValue("container name", containerName);
        validateSingleLineValue("image name", openclawImage);
        validateSingleLineValue("publish host", publishHost);
        validateMountSourcePath("config directory", configDir);
        validateMountSourcePath("workspace directory", workspaceDir);
        validateAbsolutePath("env file path", envFile);
        validatePort("gateway host port", hostGatewayPortStr);
        validatePort("bridge host port", hostBridgePortStr);

        int hostGatewayPort = Integer.parseInt(hostGatewayPortStr);
        int hostBridgePort = Integer.parseInt(hostBridgePortStr);

        // Create directories
        new File(configDir).mkdirs();
        new File(workspaceDir).mkdirs();
        new File(configDir + "/canvas").mkdirs();
        new File(configDir + "/cron").mkdirs();
        setDirPermissions(configDir, 0700);
        setDirPermissions(workspaceDir, 0700);
        ensurePrivateExistingDirOwnedByUser("config directory", configDir);
        ensurePrivateExistingDirOwnedByUser("workspace directory", workspaceDir);

        // Generate token if not present
        String gatewayToken = envMap.get("OPENCLAW_GATEWAY_TOKEN");
        if (gatewayToken == null || gatewayToken.isEmpty()) {
            gatewayToken = generateTokenHex32();
            new File(envFile).getParentFile().mkdirs();
            ensureSafeExistingDir("env file directory", new File(envFile).getParent());
            upsertEnvVar(envFile, "OPENCLAW_GATEWAY_TOKEN", gatewayToken);
            System.err.println("Generated OPENCLAW_GATEWAY_TOKEN and wrote it to " + envFile + ".");
        }

        // Create config JSON if not present
        String configJson = configDir + "/openclaw.json";
        if (!new File(configJson).isFile()) {
            try (BufferedWriter writer = new BufferedWriter(new FileWriter(configJson))) {
                writer.write("{ \"gateway\": { \"mode\": \"local\" } }");
            }
            setFilePermissions(configJson, 0600);
            System.err.println("Created " + configJson + " (minimal gateway.mode=local).");
        }
        syncLocalControlUiOrigins(configJson, hostGatewayPort);

        // Determine user namespace and user args
        List<String> userNsArgs = new ArrayList<>();
        List<String> runUserArgs = new ArrayList<>();
        switch (podmanUserns) {
            case "":
            case "auto":
                break;
            case "keep-id":
                userNsArgs.add("--userns=keep-id");
                runUserArgs.add("--user");
                runUserArgs.add(getUid() + ":" + getGid());
                break;
            case "host":
                userNsArgs.add("--userns=host");
                break;
            default:
                System.err.println("Unsupported OPENCLAW_PODMAN_USERNS=" + podmanUserns + " (expected: keep-id, auto, host).");
                System.exit(2);
        }

        // Determine SELinux mount options
        String selinuxMountOpts = "";
        if (bindMountOptions.isEmpty()) {
            String platform = System.getProperty("os.name");
            if (platform.toLowerCase().contains("linux")) {
                try {
                    String selinuxMode = executeCommand("getenforce");
                    if (selinuxMode != null && (selinuxMode.contains("Enforcing") || selinuxMode.contains("Permissive"))) {
                        selinuxMountOpts = ",Z";
                    }
                } catch (Exception ignored) {
                }
            }
        } else {
            selinuxMountOpts = ":" + bindMountOptions;
            if (!selinuxMountOpts.isEmpty()) {
                selinuxMountOpts = "," + selinuxMountOpts;
            }
        }

        // Create token env file
        String tokenEnvFile = createTokenEnvFile(envFile, gatewayToken);

        // Cleanup token env file on exit
        Runtime.getRuntime().addShutdownHook(new Thread(() -> {
            if (tokenEnvFile != null && new File(tokenEnvFile).isFile()) {
                new File(tokenEnvFile).delete();
            }
        }));

        try {
            if (runSetup) {
                // Run setup (onboard)
                List<String> cmd = new ArrayList<>();
                cmd.add("podman");
                cmd.add("run");
                cmd.add("--pull=" + podmanPull);
                cmd.add("--rm");
                cmd.add("-it");
                cmd.add("--init");
                cmd.addAll(userNsArgs);
                cmd.addAll(runUserArgs);
                cmd.add("-e");
                cmd.add("HOME=/home/node");
                cmd.add("-e");
                cmd.add("TERM=xterm-256color");
                cmd.add("-e");
                cmd.add("BROWSER=echo");
                cmd.add("-e");
                cmd.add("NPM_CONFIG_CACHE=/home/node/.openclaw/.npm");
                cmd.add("-e");
                cmd.add("OPENCLAW_NO_RESPAWN=1");
                cmd.add("--env-file");
                cmd.add(tokenEnvFile);
                cmd.add("-v");
                cmd.add(configDir + ":/home/node/.openclaw:rw" + selinuxMountOpts);
                cmd.add("-v");
                cmd.add(workspaceDir + ":/home/node/.openclaw/workspace:rw" + selinuxMountOpts);
                cmd.add(openclawImage);
                cmd.add("node");
                cmd.add("dist/index.js");
                cmd.add("onboard");
                cmd.addAll(setupArgs);

                ProcessBuilder pb = new ProcessBuilder(cmd);
                pb.inheritIO();
                Process p = pb.start();
                p.waitFor();
                System.exit(p.exitValue());
            } else {
                // Run gateway
                List<String> cmd = new ArrayList<>();
                cmd.add("podman");
                cmd.add("run");
                cmd.add("--pull=" + podmanPull);
                cmd.add("-d");
                cmd.add("--replace");
                cmd.add("--name");
                cmd.add(containerName);
                cmd.add("--init");
                cmd.addAll(userNsArgs);
                cmd.addAll(runUserArgs);
                cmd.add("-e");
                cmd.add("HOME=/home/node");
                cmd.add("-e");
                cmd.add("TERM=xterm-256color");
                cmd.add("-e");
                cmd.add("NPM_CONFIG_CACHE=/home/node/.openclaw/.npm");
                cmd.add("-e");
                cmd.add("OPENCLAW_NO_RESPAWN=1");
                cmd.add("--env-file");
                cmd.add(tokenEnvFile);
                cmd.add("-v");
                cmd.add(configDir + ":/home/node/.openclaw:rw" + selinuxMountOpts);
                cmd.add("-v");
                cmd.add(workspaceDir + ":/home/node/.openclaw/workspace:rw" + selinuxMountOpts);
                cmd.add("-p");
                cmd.add(publishHost + ":" + hostGatewayPort + ":18789");
                cmd.add("-p");
                cmd.add(publishHost + ":" + hostBridgePort + ":18790");
                cmd.add(openclawImage);
                cmd.add("node");
                cmd.add("dist/index.js");
                cmd.add("gateway");
                cmd.add("--bind");
                cmd.add(gatewayBind);
                cmd.add("--port");
                cmd.add("18789");

                ProcessBuilder pb = new ProcessBuilder(cmd);
                pb.redirectErrorStream(true);
                Process p = pb.start();
                // Read output to avoid blocking
                new Thread(() -> {
                    try (BufferedReader reader = new BufferedReader(new InputStreamReader(p.getInputStream()))) {
                        String line;
                        while ((line = reader.readLine()) != null) {
                            // Discard output as per original script
                        }
                    } catch (IOException ignored) {
                    }
                }).start();
                p.waitFor();

                System.out.println("Container " + containerName + " started: http://127.0.0.1:" + hostGatewayPort + "/");
                System.out.println("podman exec -it " + containerName + " openclaw dashboard --no-open");
                System.out.println("podman exec -it " + containerName + " openclaw devices approve --latest  # if pairing required");
                System.out.println("podman logs -f " + containerName);
                String platform = System.getProperty("os.name");
                if (platform.toLowerCase().contains("linux")) {
                    System.out.println("For auto-start/restarts, use: ./scripts/podman/setup.sh --quadlet (Quadlet + systemd user service).");
                }
            }
        } finally {
            // Cleanup token env file
            if (tokenEnvFile != null && new File(tokenEnvFile).isFile()) {
                new File(tokenEnvFile).delete();
            }
        }
    }

    // Helper methods

    private static void fail(String msg) {
        System.err.println(msg);
        System.exit(1);
    }

    private static void validateSingleLineValue(String label, String value) {
        if (value.contains("\n") || value.contains("\r")) {
            fail("Invalid " + label + ": control characters are not allowed.");
        }
    }

    private static void validateAbsolutePath(String label, String value) {
        validateSingleLineValue(label, value);
        if (!value.startsWith("/")) {
            fail("Invalid " + label + ": expected an absolute path.");
        }
        if (value.contains("//")) {
            fail("Invalid " + label + ": repeated slashes are not allowed.");
        }
        if (value.contains("/./") || value.endsWith("/.") || value.contains("/../") || value.endsWith("/..")) {
            fail("Invalid " + label + ": dot path segments are not allowed.");
        }
    }

    private static void validateMountSourcePath(String label, String value) {
        validateAbsolutePath(label, value);
        if (value.contains(":")) {
            fail("Invalid " + label + ": ':' is not allowed in Podman bind-mount source paths.");
        }
    }

    private static void validatePort(String label, String value) {
        if (!value.matches("^[0-9]{1,5}$")) {
            fail("Invalid " + label + ": must be numeric.");
        }
        int port = Integer.parseInt(value);
        if (port < 1 || port > 65535) {
            fail("Invalid " + label + ": out of range.");
        }
    }

    private static String resolveUserHome(String user) {
        String home = null;
        try {
            // Try getent
            ProcessBuilder pb = new ProcessBuilder("getent", "passwd", user);
            pb.redirectErrorStream(true);
            Process p = pb.start();
            try (BufferedReader reader = new BufferedReader(new InputStreamReader(p.getInputStream()))) {
                String line = reader.readLine();
                if (line != null) {
                    String[] parts = line.split(":");
                    if (parts.length >= 6) {
                        home = parts[5];
                    }
                }
            }
            p.waitFor();
        } catch (Exception ignored) {
        }

        if (home == null || home.isEmpty()) {
            try {
                // Try /etc/passwd
                Path passwd = Paths.get("/etc/passwd");
                if (Files.exists(passwd)) {
                    List<String> lines = Files.readAllLines(passwd);
                    for (String line : lines) {
                        String[] parts = line.split(":");
                        if (parts.length >= 6 && parts[0].equals(user)) {
                            home = parts[5];
                            break;
                        }
                    }
                }
            } catch (IOException ignored) {
            }
        }

        if (home == null || home.isEmpty()) {
            home = "/home/" + user;
        }
        return home;
    }

    private static String resolveRepoRoot() {
        // Try to find repo root by looking for scripts/podman/setup.sh
        String currentDir = new File("").getAbsolutePath();
        String[] parts = currentDir.split("/");
        StringBuilder path = new StringBuilder();
        for (int i = 0; i < parts.length - 1; i++) {
            path.append("/").append(parts[i]);
            File setupScript = new File(path.toString() + "/scripts/podman/setup.sh");
            if (setupScript.isFile()) {
                return path.toString();
            }
        }
        return currentDir;
    }

    private static void runExternalScript(String script, String[] args) throws Exception {
        List<String> cmd = new ArrayList<>();
        cmd.add("bash");
        cmd.add(script);
        cmd.addAll(Arrays.asList(args));
        ProcessBuilder pb = new ProcessBuilder(cmd);
        pb.inheritIO();
        Process p = pb.start();
        p.waitFor();
        System.exit(p.exitValue());
    }

    private static void loadPodmanEnvFile(String file, Map<String, String> envMap) throws IOException {
        ensurePrivateExistingRegularFileOwnedByUser("Podman env file", file);
        String dir = new File(file).getParent();
        ensurePrivateExistingDirOwnedByUser("Podman env directory", dir);

        try (BufferedReader reader = new BufferedReader(new FileReader(file))) {
            String line;
            while ((line = reader.readLine()) != null) {
                String trimmed = line.trim();
                if (trimmed.isEmpty() || trimmed.startsWith("#")) {
                    continue;
                }
                int idx = line.indexOf('=');
                if (idx < 0) {
                    continue;
                }
                String key = line.substring(0, idx).trim();
                String value = line.substring(idx + 1).trim();
                // Remove quotes
                if ((value.startsWith("\"") && value.endsWith("\"")) || (value.startsWith("'") && value.endsWith("'"))) {
                    value = value.substring(1, value.length() - 1);
                }
                // Validate key
                if (!key.matches("^[A-Za-z_][A-Za-z0-9_]*$")) {
                    continue;
                }
                // Only allow specific keys
                Set<String> allowedKeys = new HashSet<>(Arrays.asList(
                        "OPENCLAW_GATEWAY_TOKEN", "OPENCLAW_PODMAN_CONTAINER", "OPENCLAW_PODMAN_IMAGE",
                        "OPENCLAW_IMAGE", "OPENCLAW_PODMAN_PULL", "OPENCLAW_PODMAN_GATEWAY_HOST_PORT",
                        "OPENCLAW_GATEWAY_PORT", "OPENCLAW_PODMAN_BRIDGE_HOST_PORT", "OPENCLAW_BRIDGE_PORT",
                        "OPENCLAW_GATEWAY_BIND", "OPENCLAW_PODMAN_USERNS", "OPENCLAW_BIND_MOUNT_OPTIONS",
                        "OPENCLAW_PODMAN_PUBLISH_HOST"
                ));
                if (!allowedKeys.contains(key)) {
                    continue;
                }
                envMap.put(key, value);
            }
        }
    }

    private static void ensureSafeExistingRegularFile(String label, String file) {
        validateAbsolutePath(label, file);
        File f = new File(file);
        if (!f.exists()) {
            fail("Missing " + label + ": " + file);
        }
        if (f.isDirectory()) {
            fail("Unsafe " + label + ": expected a regular file (" + file + ")");
        }
        if (f.isFile()) {
            try {
                if (Files.isSymbolicLink(f.toPath())) {
                    fail("Unsafe " + label + ": symlinks are not allowed (" + file + ")");
                }
            } catch (IOException e) {
                fail("Unsafe " + label + ": " + e.getMessage());
            }
        }
    }

    private static void ensureSafeExistingDir(String label, String dir) {
        validateAbsolutePath(label, dir);
        File d = new File(dir);
        if (!d.exists()) {
            fail("Missing " + label + ": " + dir);
        }
        if (d.isFile()) {
            fail("Unsafe " + label + ": expected a directory (" + dir + ")");
        }
        if (d.isDirectory()) {
            try {
                if (Files.isSymbolicLink(d.toPath())) {
                    fail("Unsafe " + label + ": symlinks are not allowed (" + dir + ")");
                }
            } catch (IOException e) {
                fail("Unsafe " + label + ": " + e.getMessage());
            }
        }
    }

    private static void ensurePrivateExistingDirOwnedByUser(String label, String dir) {
        ensureSafeExistingDir(label, dir);
        long uid = getUid();
        try {
            long fileUid = Files.getOwner(Paths.get(dir)).getName().equals("root") ? 0 : getUid(dir);
            if (fileUid != uid) {
                fail("Unsafe " + label + ": not owned by current user (" + dir + ")");
            }
            int mode = getMode(dir);
            if ((mode & 0022) != 0) {
                fail("Unsafe " + label + ": group/other writable (" + dir + ")");
            }
        } catch (IOException e) {
            fail("Unsafe " + label + ": " + e.getMessage());
        }
    }

    private static void ensurePrivateExistingRegularFileOwnedByUser(String label, String file) {
        ensureSafeExistingRegularFile(label, file);
        long uid = getUid();
        try {
            long fileUid = Files.getOwner(Paths.get(file)).getName().equals("root") ? 0 : getUid(file);
            if (fileUid != uid) {
                fail("Unsafe " + label + ": not owned by current user (" + file + ")");
            }
            int mode = getMode(file);
            if ((mode & 0077) != 0) {
                fail("Unsafe " + label + ": expected owner-only permissions (" + file + ")");
            }
        } catch (IOException e) {
            fail("Unsafe " + label + ": " + e.getMessage());
        }
    }

    private static void ensureSafeWriteFilePath(String label, String file) {
        validateAbsolutePath(label, file);
        File f = new File(file);
        if (f.exists()) {
            try {
                if (Files.isSymbolicLink(f.toPath())) {
                    fail("Unsafe " + label + ": symlinks are not allowed (" + file + ")");
                }
                if (!f.isFile()) {
                    fail("Unsafe " + label + ": expected a regular file (" + file + ")");
                }
            } catch (IOException e) {
                fail("Unsafe " + label + ": " + e.getMessage());
            }
        }
        String dir = new File(file).getParent();
        ensureSafeExistingDir(label + " parent directory", dir);
    }

    private static void writeFileAtomically(String file, String content) throws IOException {
        ensureSafeWriteFilePath("output file", file);
        File dir = new File(file).getParentFile();
        File tmp = File.createTempFile(".tmp.", ".XXXXXX", dir);
        try (BufferedWriter writer = new BufferedWriter(new FileWriter(tmp))) {
            writer.write(content);
        }
        setFilePermissions(tmp.getAbsolutePath(), 0600);
        Files.move(tmp.toPath(), Paths.get(file), StandardCopyOption.REPLACE_EXISTING);
    }

    private static void setDirPermissions(String path, int mode) {
        try {
            Files.setPosixFilePermissions(Paths.get(path), PosixFilePermissions.fromString(modeToPosix(mode)));
        } catch (UnsupportedOperationException | IOException ignored) {
            // Ignore if not supported
        }
    }

    private static void setFilePermissions(String path, int mode) {
        try {
            Files.setPosixFilePermissions(Paths.get(path), PosixFilePermissions.fromString(modeToPosix(mode)));
        } catch (UnsupportedOperationException | IOException ignored) {
            // Ignore if not supported
        }
    }

    private static String modeToPosix(int mode) {
        StringBuilder sb = new StringBuilder();
        sb.append((mode & 0400) != 0 ? "r" : "-");
        sb.append((mode & 0200) != 0 ? "w" : "-");
        sb.append((mode & 0100) != 0 ? "x" : "-");
        sb.append((mode & 0040) != 0 ? "r" : "-");
        sb.append((mode & 0020) != 0 ? "w" : "-");
        sb.append((mode & 0010) != 0 ? "x" : "-");
        sb.append((mode & 0004) != 0 ? "r" : "-");
        sb.append((mode & 0002) != 0 ? "w" : "-");
        sb.append((mode & 0001) != 0 ? "x" : "-");
        return sb.toString();
    }

    private static long getUid() {
        try {
            return Files.getOwner(Paths.get(".")).getName().equals("root") ? 0 : getUid(".");
        } catch (IOException e) {
            return 0;
        }
    }

    private static long getUid(String path) {
        try {
            return Files.getAttribute(Paths.get(path), "unix:uid");
        } catch (IOException | UnsupportedOperationException e) {
            return 0;
        }
    }

    private static int getMode(String path) {
        try {
            return Files.getAttribute(Paths.get(path), "unix:mode");
        } catch (IOException | UnsupportedOperationException e) {
            return 0755;
        }
    }

    private static String resolveConfigGatewayBind(String configDir) {
        try {
            if (new File(configDir + "/openclaw.json").isFile()) {
                // Try to read gateway.bind from config
                String content = new String(Files.readAllBytes(Paths.get(configDir + "/openclaw.json")));
                // Simple JSON parsing
                int idx = content.indexOf("\"gateway\"");
                if (idx >= 0) {
                    int idx2 = content.indexOf("\"bind\"", idx);
                    if (idx2 >= 0) {
                        int idx3 = content.indexOf(":", idx2);
                        if (idx3 >= 0) {
                            int idx4 = content.indexOf("\"", idx3 + 1);
                            if (idx4 >= 0) {
                                int idx5 = content.indexOf("\"", idx4 + 1);
                                if (idx5 >= 0) {
                                    return content.substring(idx4 + 1, idx5);
                                }
                            }
                        }
                    }
                }
            }
        } catch (IOException ignored) {
        }
        return null;
    }

    private static void upsertEnvVar(String file, String key, String value) throws IOException {
        ensureSafeWriteFilePath("env file", file);
        File dir = new File(file).getParentFile();
        File tmp = File.createTempFile(".env.tmp.", ".XXXXXX", dir);
        boolean found = false;
        try (BufferedWriter writer = new BufferedWriter(new FileWriter(tmp))) {
            if (new File(file).isFile()) {
                try (BufferedReader reader = new BufferedReader(new FileReader(file))) {
                    String line;
                    while ((line = reader.readLine()) != null) {
                        if (line.startsWith(key + "=")) {
                            writer.write(key + "=" + value);
                            writer.newLine();
                            found = true;
                        } else {
                            writer.write(line);
                            writer.newLine();
                        }
                    }
                }
            }
            if (!found) {
                writer.write(key + "=" + value);
                writer.newLine();
            }
        }
        setFilePermissions(tmp.getAbsolutePath(), 0600);
        Files.move(tmp.toPath(), Paths.get(file), StandardCopyOption.REPLACE_EXISTING);
    }

    private static String generateTokenHex32() {
        try {
            SecureRandom random = new SecureRandom();
            byte[] bytes = new byte[32];
            random.nextBytes(bytes);
            StringBuilder sb = new StringBuilder();
            for (byte b : bytes) {
                sb.append(String.format("%02x", b));
            }
            return sb.toString();
        } catch (Exception e) {
            fail("Missing dependency: need openssl or python3 (or od) to generate OPENCLAW_GATEWAY_TOKEN.");
            return null;
        }
    }

    private static String createTokenEnvFile(String envFile, String token) throws IOException {
        String dir = new File(envFile).getParent();
        ensurePrivateExistingDirOwnedByUser("token env directory", dir);
        File tmp = File.createTempFile(".token.env.", ".XXXXXX", new File(dir));
        setFilePermissions(tmp.getAbsolutePath(), 0600);
        try (BufferedWriter writer = new BufferedWriter(new FileWriter(tmp))) {
            writer.write("OPENCLAW_GATEWAY_TOKEN=" + token);
            writer.newLine();
        }
        return tmp.getAbsolutePath();
    }

    private static void syncLocalControlUiOrigins(String configJson, int port) {
        try {
            // Try to use Python if available
            if (isCommandAvailable("python3")) {
                syncLocalControlUiOriginsPython(configJson, port);
            } else {
                syncLocalControlUiOriginsViaCli(configJson, port);
            }
        } catch (Exception e) {
            System.err.println("Warning: unable to sync gateway.controlUi.allowedOrigins in " + configJson + ": " + e.getMessage());
        }
    }

    private static void syncLocalControlUiOriginsPython(String configJson, int port) throws IOException {
        String script = "import json\n" +
                "import sys\n" +
                "\n" +
                "path = sys.argv[1]\n" +
                "port = sys.argv[2]\n" +
                "tmp = sys.argv[3]\n" +
                "try:\n" +
                "    with open(path, \"r\", encoding=\"utf-8\") as fh:\n" +
                "        data = json.load(fh)\n" +
                "except json.JSONDecodeError as exc:\n" +
                "    print(\n" +
                "        f\"Warning: unable to sync gateway.controlUi.allowedOrigins in {path}: existing config is not strict JSON ({exc}). Leaving file unchanged.\",\n" +
                "        file=sys.stderr,\n" +
                "    )\n" +
                "    raise SystemExit(1)\n" +
                "if not isinstance(data, dict):\n" +
                "    raise SystemExit(f\"{path}: expected top-level object\")\n" +
                "gateway = data.setdefault(\"gateway\", {})\n" +
                "if not isinstance(gateway, dict):\n" +
                "    raise SystemExit(f\"{path}: expected gateway object\")\n" +
                "gateway.setdefault(\"mode\", \"local\")\n" +
                "control_ui = gateway.setdefault(\"controlUi\", {})\n" +
                "if not isinstance(control_ui, dict):\n" +
                "    raise SystemExit(f\"{path}: expected gateway.controlUi object\")\n" +
                "allowed = control_ui.get(\"allowedOrigins\")\n" +
                "desired = [\n" +
                "    f\"http://127.0.0.1:{port}\",\n" +
                "    f\"http://localhost:{port}\",\n" +
                "]\n" +
                "if not isinstance(allowed, list):\n" +
                "    allowed = []\n" +
                "cleaned = []\n" +
                "seen = set()\n" +
                "for origin in allowed:\n" +
                "    if not isinstance(origin, str):\n" +
                "        continue\n" +
                "    normalized = origin.strip()\n" +
                "    if not normalized or normalized in seen:\n" +
                "        continue\n" +
                "    cleaned.append(normalized)\n" +
                "    seen.add(normalized)\n" +
                "for origin in desired:\n" +
                "    if origin not in seen:\n" +
                "        cleaned.append(origin)\n" +
                "        seen.add(origin)\n" +
                "control_ui[\"allowedOrigins\"] = cleaned\n" +
                "with open(tmp, \"w\", encoding=\"utf-8\") as fh:\n" +
                "    json.dump(data, fh, indent=2)\n" +
                "    fh.write(\"\\n\")\n";

        File tmp = File.createTempFile(".config.tmp.", ".XXXXXX", new File(configJson).getParentFile());
        try {
            // Write script to temp file
            File scriptFile = File.createTempFile("sync_origins.", ".py");
            try (BufferedWriter writer = new BufferedWriter(new FileWriter(scriptFile))) {
                writer.write(script);
            }

            // Run Python script
            ProcessBuilder pb = new ProcessBuilder("python3", scriptFile.getAbsolutePath(), configJson, String.valueOf(port), tmp.getAbsolutePath());
            pb.redirectErrorStream(true);
            Process p = pb.start();
            int exitCode = p.waitFor();

            // Clean up script file
            scriptFile.delete();

            if (exitCode == 0 && new File(tmp).isFile()) {
                setFilePermissions(tmp.getAbsolutePath(), 0600);
                Files.move(tmp.toPath(), Paths.get(configJson), StandardCopyOption.REPLACE_EXISTING);
            } else {
                tmp.delete();
                syncLocalControlUiOriginsViaCli(configJson, port);
            }
        } catch (Exception e) {
            tmp.delete();
            syncLocalControlUiOriginsViaCli(configJson, port);
        }
    }

    private static void syncLocalControlUiOriginsViaCli(String configJson, int port) {
        try {
            // Use openclaw CLI if available
            if (isCommandAvailable("openclaw")) {
                ProcessBuilder pb = new ProcessBuilder("openclaw", "config", "set", "gateway.controlUi.allowedOrigins",
                        "[\"http://127.0.0.1:" + port + "\",\"http://localhost:" + port + "\"]", "--strict-json");
                pb.redirectErrorStream(true);
                Process p = pb.start();
                p.waitFor();
            }
        } catch (Exception ignored) {
        }
    }

    private static boolean isCommandAvailable(String command) {
        try {
            ProcessBuilder pb = new ProcessBuilder("which", command);
            pb.redirectErrorStream(true);
            Process p = pb.start();
            return p.waitFor() == 0;
        } catch (Exception ignored) {
            return false;
        }
    }

    private static String executeCommand(String... cmd) throws IOException, InterruptedException {
        ProcessBuilder pb = new ProcessBuilder(cmd);
        pb.redirectErrorStream(true);
        Process p = pb.start();
        StringBuilder output = new StringBuilder();
        try (BufferedReader reader = new BufferedReader(new InputStreamReader(p.getInputStream()))) {
            String line;
            while ((line = reader.readLine()) != null) {
                output.append(line).append("\n");
            }
        }
        p.waitFor();
        return output.toString().trim();
    }
}
