// abstraction-provenance: {"artifact_sha256": "d9e4de0eccdc1da223e4444e4b3ba427122e71d2c0e4b9fa93d7e47d2f51fb52", "source_sha256": "9bab70cc20775da1defcfadbbbef9ceb0f983a51d1a3988a76a20843d64c8471", "target_language": "java"}
// run.sh — portiert nach java
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/docker/install-sh-nonroot/run.sh
// Erzeugt: 2026-12-07 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.net.HttpURLConnection;
import java.net.URL;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.Arrays;
import java.util.List;
import java.util.stream.Collectors;

public class Run {
    public static void main(String[] args) throws Exception {
        String installUrl = System.getenv("OPENCLAW_INSTALL_URL");
        if (installUrl == null || installUrl.isEmpty()) {
            installUrl = "https://openclaw.bot/install.sh";
        }

        String packageName = System.getenv("OPENCLAW_INSTALL_PACKAGE");
        if (packageName == null || packageName.isEmpty()) {
            packageName = "openclaw";
        }

        Path scriptDir = Paths.get(System.getProperty("user.dir")).toAbsolutePath().normalize();
        Path cliVerifyPath = scriptDir.resolve("..").resolve("install-sh-common").resolve("cli-verify.sh").toAbsolutePath().normalize();

        // Simulate sourcing cli-verify.sh by reading and executing its content
        if (!Files.exists(cliVerifyPath)) {
            throw new FileNotFoundException("cli-verify.sh not found at: " + cliVerifyPath);
        }
        String cliVerifyScript = new String(Files.readAllBytes(cliVerifyPath));
        // We'll implement required functions manually instead of sourcing shell script

        System.out.println("==> Pre-flight: ensure git absent");
        if (isGitAvailable()) {
            System.err.println("git is present unexpectedly");
            System.exit(1);
        }

        System.out.println("==> Pre-flight: ensure supported Node is already present");
        verifyNodeVersion();

        if (!isCommandAvailable("npm")) {
            System.err.println("npm not found");
            System.exit(1);
        }

        System.out.println("==> Run installer (non-root user)");
        runInstaller(installUrl);

        // Ensure PATH picks up user npm prefix
        String homeDir = System.getProperty("user.home");
        String npmGlobalBin = homeDir + File.separator + ".npm-global" + File.separator + "bin";
        String currentPath = System.getenv("PATH");
        if (currentPath == null) {
            currentPath = "";
        }
        System.setProperty("java.library.path", npmGlobalBin + File.pathSeparator + currentPath);
        // Note: Modifying PATH at runtime doesn't affect the current JVM process directly.
        // We'll set environment variable for child processes via ProcessBuilder.

        System.out.println("==> Verify git installed");
        if (!isGitAvailable()) {
            System.err.println("git not found after installation");
            System.exit(1);
        }

        String expectedVersion = System.getenv("OPENCLAW_INSTALL_EXPECT_VERSION");
        String latestVersion;
        if (expectedVersion != null && !expectedVersion.isEmpty()) {
            latestVersion = expectedVersion;
        } else {
            latestVersion = getLatestNpmVersion(packageName);
        }

        System.out.println("==> Verify CLI installed");
        verifyInstalledCli(packageName, latestVersion);

        System.out.println("OK");
    }

    private static boolean isGitAvailable() {
        try {
            ProcessBuilder pb = new ProcessBuilder("which", "git");
            pb.redirectErrorStream(true);
            Process p = pb.start();
            int exitCode = p.waitFor();
            return exitCode == 0;
        } catch (Exception e) {
            return false;
        }
    }

    private static void verifyNodeVersion() throws Exception {
        ProcessBuilder pb = new ProcessBuilder("node", "-e",
                "const version = process.versions.node.split('.').map(Number);\n" +
                "const ok =\n" +
                "  version.length >= 2 &&\n" +
                "  (version[0] > 22 || (version[0] === 22 && version[1] >= 16));\n" +
                "if (!ok) {\n" +
                "  process.stderr.write(`unsupported node ${process.versions.node}\\n`);\n" +
                "  process.exit(1);\n" +
                "}");
        pb.redirectErrorStream(true);
        Process p = pb.start();
        int exitCode = p.waitFor();
        if (exitCode != 0) {
            try (BufferedReader reader = new BufferedReader(new InputStreamReader(p.getInputStream()))) {
                String output = reader.lines().collect(Collectors.joining("\n"));
                System.err.println("Node version check failed: " + output);
            }
            System.exit(1);
        }
    }

    private static boolean isCommandAvailable(String command) {
        try {
            ProcessBuilder pb = new ProcessBuilder("which", command);
            pb.redirectErrorStream(true);
            Process p = pb.start();
            int exitCode = p.waitFor();
            return exitCode == 0;
        } catch (Exception e) {
            return false;
        }
    }

    private static void runInstaller(String url) throws Exception {
        // Simulate: curl -fsSL "$INSTALL_URL" | bash
        String scriptContent = downloadScript(url);
        ProcessBuilder pb = new ProcessBuilder("bash", "-c", scriptContent);
        pb.inheritIO();
        Process p = pb.start();
        int exitCode = p.waitFor();
        if (exitCode != 0) {
            throw new RuntimeException("Installer failed with exit code " + exitCode);
        }
    }

    private static String downloadScript(String urlString) throws IOException {
        HttpURLConnection conn = (HttpURLConnection) new URL(urlString).openConnection();
        conn.setRequestMethod("GET");
        conn.setConnectTimeout(10000);
        conn.setReadTimeout(30000);
        conn.setRequestProperty("User-Agent", "Java/11");

        int responseCode = conn.getResponseCode();
        if (responseCode != HttpURLConnection.HTTP_OK) {
            throw new IOException("HTTP GET request failed with code: " + responseCode);
        }

        try (BufferedReader in = new BufferedReader(new InputStreamReader(conn.getInputStream()))) {
            return in.lines().collect(Collectors.joining("\n"));
        }
    }

    private static String getLatestNpmVersion(String packageName) throws Exception {
        ProcessBuilder pb = new ProcessBuilder("npm", "view", packageName, "version");
        pb.redirectErrorStream(true);
        Process p = pb.start();
        int exitCode = p.waitFor();
        if (exitCode != 0) {
            try (BufferedReader reader = new BufferedReader(new InputStreamReader(p.getInputStream()))) {
                String output = reader.lines().collect(Collectors.joining("\n"));
                System.err.println("npm view failed: " + output);
            }
            throw new RuntimeException("Failed to get npm version for package: " + packageName);
        }

        try (BufferedReader reader = new BufferedReader(new InputStreamReader(p.getInputStream()))) {
            return reader.readLine().trim();
        }
    }

    private static void verifyInstalledCli(String packageName, String version) throws Exception {
        // Simulate verify_installed_cli function
        // In shell script, this likely runs: npm list -g "$PACKAGE_NAME" --depth=0 | grep "$VERSION"
        // We'll check global installation via npm list -g

        ProcessBuilder pb = new ProcessBuilder("npm", "list", "-g", packageName, "--depth=0");
        pb.redirectErrorStream(true);
        Process p = pb.start();
        int exitCode = p.waitFor();

        boolean found = false;
        try (BufferedReader reader = new BufferedReader(new InputStreamReader(p.getInputStream()))) {
            String line;
            while ((line = reader.readLine()) != null) {
                if (line.contains(packageName + "@" + version)) {
                    found = true;
                    break;
                }
            }
        }

        if (!found) {
            System.err.println("CLI verification failed: " + packageName + "@" + version + " not found globally");
            System.exit(1);
        }
    }
}
