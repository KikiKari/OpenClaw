// abstraction-provenance: {"artifact_sha256": "3e3028c279ead081fe615eec8f189eda509afcbfbe5bfc8850d978a79cf4215b", "source_sha256": "fbf046d1988d19407db864ee85d468151b410a1dc1cab4374f1f8119c6fb9897", "target_language": "java"}
// restart-mac.sh — portiert nach java
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/restart-mac.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.nio.file.*;
import java.util.*;
import java.util.concurrent.*;
import java.util.stream.*;

public class RestartMac {
    private static final String ROOT_DIR;
    private static final String APP_BUNDLE;
    private static final String APP_PROCESS_PATTERN = "OpenClaw.app/Contents/MacOS/OpenClaw";
    private static final String DEBUG_PROCESS_PATTERN;
    private static final String LOCAL_PROCESS_PATTERN;
    private static final String RELEASE_PROCESS_PATTERN;
    private static final String LAUNCH_AGENT = System.getProperty("user.home") + "/Library/LaunchAgents/ai.openclaw.mac.plist";
    private static final String LOCK_KEY;
    private static final String LOCK_DIR;
    private static final String LOCK_PID_FILE;
    private static final String LOG_PATH;
    private static final String LAUNCHAGENT_DISABLE_MARKER = System.getProperty("user.home") + "/.openclaw/disable-launchagent";
    private static final int WAIT_FOR_LOCK;
    private static final boolean NO_SIGN;
    private static final boolean SIGN;
    private static final boolean AUTO_DETECT_SIGNING;
    private static final int GATEWAY_WAIT_SECONDS;
    private static final boolean ATTACH_ONLY;

    static {
        // Determine ROOT_DIR: parent of the directory containing this class (assumed to be in scripts/)
        String currentDir = new File(RestartMac.class.getProtectionDomain().getCodeSource().getLocation().getPath()).getParent();
        if (currentDir != null && currentDir.endsWith("/scripts")) {
            ROOT_DIR = new File(currentDir).getParent();
        } else {
            ROOT_DIR = System.getProperty("user.dir");
        }

        APP_BUNDLE = System.getenv("OPENCLAW_APP_BUNDLE");
        DEBUG_PROCESS_PATTERN = ROOT_DIR + "/apps/macos/.build/debug/OpenClaw";
        LOCAL_PROCESS_PATTERN = ROOT_DIR + "/apps/macos/.build-local/debug/OpenClaw";
        RELEASE_PROCESS_PATTERN = ROOT_DIR + "/apps/macos/.build/release/OpenClaw";

        try {
            Process p = Runtime.getRuntime().exec(new String[]{"sh", "-c", "echo -n '" + ROOT_DIR + "' | shasum -a 256 | cut -c1-8"});
            StringBuilder sb = new StringBuilder();
            try (BufferedReader reader = new BufferedReader(new InputStreamReader(p.getInputStream()))) {
                String line;
                while ((line = reader.readLine()) != null) {
                    sb.append(line);
                }
            }
            LOCK_KEY = sb.toString().trim();
        } catch (IOException e) {
            throw new RuntimeException("Failed to compute LOCK_KEY", e);
        }

        String tmpDir = System.getenv("TMPDIR");
        if (tmpDir == null || tmpDir.isEmpty()) {
            tmpDir = "/tmp";
        }
        LOCK_DIR = tmpDir + "/openclaw-restart-" + LOCK_KEY;
        LOCK_PID_FILE = LOCK_DIR + "/pid";

        LOG_PATH = System.getenv("OPENCLAW_RESTART_LOG");
        if (LOG_PATH == null || LOG_PATH.isEmpty()) {
            LOG_PATH = "/tmp/openclaw-restart.log";
        }

        WAIT_FOR_LOCK = 0; // default, not supported in Java version
        NO_SIGN = false;
        SIGN = false;
        AUTO_DETECT_SIGNING = true;
        GATEWAY_WAIT_SECONDS = Integer.parseInt(System.getenv("OPENCLAW_GATEWAY_WAIT_SECONDS") != null ? System.getenv("OPENCLAW_GATEWAY_WAIT_SECONDS") : "0");
        ATTACH_ONLY = true;
    }

    public static void main(String[] args) {
        boolean wait = false;
        boolean noSign = false;
        boolean sign = false;
        boolean attachOnly = true;

        for (String arg : args) {
            switch (arg) {
                case "--wait", "-w" -> wait = true;
                case "--no-sign" -> {
                    noSign = true;
                    AUTO_DETECT_SIGNING = false;
                }
                case "--sign" -> {
                    sign = true;
                    AUTO_DETECT_SIGNING = false;
                }
                case "--attach-only" -> attachOnly = true;
                case "--no-attach-only" -> attachOnly = false;
                case "--help", "-h" -> {
                    printUsage();
                    return;
                }
            }
        }

        if (noSign && sign) {
            fail("Cannot use --sign and --no-sign together");
        }

        try {
            Files.createDirectories(Paths.get(LOG_PATH).getParent());
            Files.deleteIfExists(Paths.get(LOG_PATH));
            PrintStream logStream = new PrintStream(new FileOutputStream(LOG_PATH), true);
            PrintStream originalOut = System.out;
            PrintStream originalErr = System.err;
            PrintStream teeOut = new TeeOutputStream(originalOut, logStream);
            System.setOut(teeOut);
            System.setErr(teeOut);

            log("==> Log: " + LOG_PATH);
            if (noSign) {
                log("==> Using --no-sign (unsigned flow enabled)");
            }
            if (attachOnly) {
                log("==> Using --attach-only (skip launchd install)");
            }

            acquireLock(LOCK_DIR, LOCK_PID_FILE, wait);

            // Kill all running instances
            log("==> Killing existing OpenClaw instances");
            killAllOpenClaw();
            stopLaunchAgent();

            // Bundle canvas a2ui
            runStep("bundle canvas a2ui", "bash", "-lc", "cd '" + ROOT_DIR + "' && pnpm canvas:a2ui:bundle");

            // Clean build cache and rebuild
            runStep("clean build cache", "bash", "-lc", "cd '" + ROOT_DIR + "/apps/macos' && rm -rf .build .build-swift .swiftpm 2>/dev/null || true");
            runStep("swift build", "bash", "-lc", "cd '" + ROOT_DIR + "/apps/macos' && swift build -q --product OpenClaw");

            // Auto-detect signing
            if (AUTO_DETECT_SIGNING) {
                if (checkSigningKeys()) {
                    log("==> Signing keys detected, will code sign");
                    sign = true;
                } else {
                    log("==> No signing keys found, will skip code signing (--no-sign)");
                    noSign = true;
                }
            }

            if (noSign) {
                System.setProperty("ALLOW_ADHOC_SIGNING", "1");
                System.setProperty("SIGN_IDENTITY", "-");
                Files.createDirectories(Paths.get(System.getProperty("user.home") + "/.openclaw"));
                runStep("disable launchagent writes", "touch", LAUNCHAGENT_DISABLE_MARKER);
            } else if (sign) {
                if (!checkSigningKeys()) {
                    fail("No signing identity found. Use --no-sign or install a signing key.");
                }
                System.clearProperty("ALLOW_ADHOC_SIGNING");
                System.clearProperty("SIGN_IDENTITY");
            }

            // Package app
            runStep("package app", "bash", "-lc", "cd '" + ROOT_DIR + "' && SKIP_TSC=${SKIP_TSC:-1} '" + ROOT_DIR + "/scripts/package-mac-app.sh'");

            String appBundle = chooseAppBundle(APP_BUNDLE, ROOT_DIR);
            log("Using app bundle: " + appBundle);

            // Clear launchagent disable marker if signed and not attach-only
            if (!noSign && !attachOnly && Files.exists(Paths.get(LAUNCHAGENT_DISABLE_MARKER))) {
                runStep("clear launchagent disable marker", "rm", "-f", LAUNCHAGENT_DISABLE_MARKER);
            }

            // Unsigned gateway setup
            if (noSign && !attachOnly) {
                runStep("install gateway launch agent (unsigned)", "bash", "-lc", "cd '" + ROOT_DIR + "' && node openclaw.mjs daemon install --force --runtime node");
                runStep("restart gateway daemon (unsigned)", "bash", "-lc", "cd '" + ROOT_DIR + "' && node openclaw.mjs daemon restart");
                if (GATEWAY_WAIT_SECONDS > 0) {
                    runStep("wait for gateway (unsigned)", "sleep", String.valueOf(GATEWAY_WAIT_SECONDS));
                }

                int gatewayPort = getGatewayPort();
                runStep("verify gateway port " + gatewayPort + " (unsigned)", "bash", "-lc", "lsof -iTCP:" + gatewayPort + " -sTCP:LISTEN | head -n 5 || true");
            }

            List<String> launchArgs = new ArrayList<>();
            if (attachOnly) {
                launchArgs.addAll(Arrays.asList("--args", "--attach-only"));
            }

            // Launch app
            runStep("launch app", "env", "-i",
                    "HOME=" + System.getProperty("user.home"),
                    "USER=" + System.getProperty("user.name"),
                    "LOGNAME=" + System.getProperty("user.name"),
                    "TMPDIR=" + (System.getenv("TMPDIR") != null ? System.getenv("TMPDIR") : "/tmp"),
                    "PATH=/usr/bin:/bin:/usr/sbin:/sbin",
                    "LANG=" + (System.getenv("LANG") != null ? System.getenv("LANG") : "en_US.UTF-8"),
                    "/usr/bin/open", appBundle
            );

            // Verify app is alive
            try {
                Thread.sleep(1500);
            } catch (InterruptedException e) {
                Thread.currentThread().interrupt();
            }

            if (isProcessRunning(APP_PROCESS_PATTERN)) {
                log("OK: OpenClaw is running.");
            } else {
                fail("App exited immediately. Check " + LOG_PATH + " or Console.app (User Reports).");
            }

            if (noSign && !attachOnly) {
                runStep("show gateway launch agent args (unsigned)", "bash", "-lc", "/usr/bin/plutil -p '" + System.getProperty("user.home") + "/Library/LaunchAgents/ai.openclaw.gateway.plist' | head -n 40 || true");
            }

        } catch (Exception e) {
            fail("Exception: " + e.getMessage());
        } finally {
            cleanupLock(LOCK_DIR);
        }
    }

    private static void log(String msg) {
        System.out.println(msg);
    }

    private static void fail(String msg) {
        System.err.println("ERROR: " + msg);
        System.exit(1);
    }

    private static void printUsage() {
        System.out.println("Usage: RestartMac [--wait] [--no-sign] [--sign] [--attach-only|--no-attach-only]");
        System.out.println("  --wait    Wait for other restart to complete instead of exiting");
        System.out.println("  --no-sign Force no code signing (fastest for development)");
        System.out.println("  --sign    Force code signing (will fail if no signing key available)");
        System.out.println("  --attach-only    Launch app with --attach-only (skip launchd install)");
        System.out.println("  --no-attach-only Launch app without attach-only override");
        System.out.println();
        System.out.println("Env:");
        System.out.println("  OPENCLAW_GATEWAY_WAIT_SECONDS=0  Wait time before gateway port check (unsigned only)");
        System.out.println();
        System.out.println("Unsigned recovery:");
        System.out.println("  node openclaw.mjs daemon install --force --runtime node");
        System.out.println("  node openclaw.mjs daemon restart");
        System.out.println();
        System.out.println("Reset unsigned overrides:");
        System.out.println("  rm ~/.openclaw/disable-launchagent");
        System.out.println();
        System.out.println("Default behavior: Auto-detect signing keys, fallback to --no-sign if none found");
    }

    private static void acquireLock(String lockDir, String lockPidFile, boolean wait) throws IOException {
        while (true) {
            try {
                Files.createDirectories(Paths.get(lockDir));
                Files.write(Paths.get(lockPidFile), String.valueOf(ProcessHandle.current().pid()).getBytes());
                return;
            } catch (FileAlreadyExistsException e) {
                // Lock exists, check if it's still active
                try {
                    String existingPid = new String(Files.readAllBytes(Paths.get(lockPidFile))).trim();
                    if (!existingPid.isEmpty()) {
                        try {
                            int pid = Integer.parseInt(existingPid);
                            ProcessHandle.of(pid).ifPresent(h -> {
                                // process is alive
                            });
                            if (ProcessHandle.of(pid).isPresent()) {
                                if (wait) {
                                    log("==> Another restart is running (pid " + pid + "); waiting...");
                                    while (ProcessHandle.of(pid).isPresent()) {
                                        try {
                                            Thread.sleep(1000);
                                        } catch (InterruptedException ie) {
                                            Thread.currentThread().interrupt();
                                            return;
                                        }
                                    }
                                    continue;
                                } else {
                                    log("==> Another restart is running (pid " + pid + "); re-run with --wait.");
                                    System.exit(0);
                                }
                            }
                        } catch (NumberFormatException ignored) {
                        }
                    }
                } catch (Exception ignored) {
                }
                // Remove stale lock
                deleteRecursively(Paths.get(lockDir));
            }
        }
    }

    private static void deleteRecursively(Path path) throws IOException {
        if (Files.exists(path)) {
            Files.walk(path)
                    .sorted(Comparator.reverseOrder())
                    .forEach(p -> {
                        try {
                            Files.deleteIfExists(p);
                        } catch (IOException e) {
                            // ignore
                        }
                    });
        }
    }

    private static void cleanupLock(String lockDir) {
        try {
            deleteRecursively(Paths.get(lockDir));
        } catch (IOException ignored) {
        }
    }

    private static void killAllOpenClaw() {
        for (int attempt = 0; attempt < 10; attempt++) {
            runCommand("pkill", "-f", APP_PROCESS_PATTERN);
            runCommand("pkill", "-f", DEBUG_PROCESS_PATTERN);
            runCommand("pkill", "-f", LOCAL_PROCESS_PATTERN);
            runCommand("pkill", "-f", RELEASE_PROCESS_PATTERN);
            runCommand("pkill", "-x", "OpenClaw");

            if (!isProcessRunning(APP_PROCESS_PATTERN) &&
                !isProcessRunning(DEBUG_PROCESS_PATTERN) &&
                !isProcessRunning(LOCAL_PROCESS_PATTERN) &&
                !isProcessRunning(RELEASE_PROCESS_PATTERN) &&
                !isProcessRunning("OpenClaw")) {
                return;
            }
            try {
                Thread.sleep(300);
            } catch (InterruptedException e) {
                Thread.currentThread().interrupt();
                return;
            }
        }
    }

    private static void stopLaunchAgent() {
        runCommand("launchctl", "bootout", "gui/" + System.getProperty("user.id") + "/ai.openclaw.mac");
    }

    private static boolean checkSigningKeys() {
        try {
            Process p = Runtime.getRuntime().exec(new String[]{"security", "find-identity", "-p", "codesigning", "-v"});
            try (BufferedReader reader = new BufferedReader(new InputStreamReader(p.getInputStream()))) {
                String line;
                while ((line = reader.readLine()) != null) {
                    if (line.matches(".*(Developer ID Application|Apple Distribution|Apple Development).*")) {
                        return true;
                    }
                }
            }
        } catch (IOException ignored) {
        }
        return false;
    }

    private static String chooseAppBundle(String appBundle, String rootDir) {
        if (appBundle != null && !appBundle.isEmpty() && Files.exists(Paths.get(appBundle))) {
            return appBundle;
        }

        if (Files.exists(Paths.get("/Applications/OpenClaw.app"))) {
            return "/Applications/OpenClaw.app";
        }

        String distPath = rootDir + "/dist/OpenClaw.app";
        if (Files.exists(Paths.get(distPath))) {
            if (!Files.exists(Paths.get(distPath + "/Contents/Frameworks/Sparkle.framework"))) {
                fail("dist/OpenClaw.app missing Sparkle after packaging");
            }
            return distPath;
        }

        fail("App bundle not found. Set OPENCLAW_APP_BUNDLE to your installed OpenClaw.app");
        return null;
    }

    private static void runStep(String label, String... command) {
        log("==> " + label);
        if (!runCommand(command)) {
            fail(label + " failed");
        }
    }

    private static boolean runCommand(String... command) {
        try {
            ProcessBuilder pb = new ProcessBuilder(command);
            pb.redirectErrorStream(true);
            Process p = pb.start();
            try (BufferedReader reader = new BufferedReader(new InputStreamReader(p.getInputStream()))) {
                String line;
                while ((line = reader.readLine()) != null) {
                    log(line);
                }
            }
            int exitCode = p.waitFor();
            return exitCode == 0;
        } catch (Exception e) {
            log("Command failed: " + String.join(" ", command) + ": " + e.getMessage());
            return false;
        }
    }

    private static boolean isProcessRunning(String pattern) {
        try {
            Process p = Runtime.getRuntime().exec(new String[]{"pgrep", "-f", pattern});
            return p.waitFor() == 0;
        } catch (Exception e) {
            return false;
        }
    }

    private static int getGatewayPort() {
        try {
            Process p = Runtime.getRuntime().exec(new String[]{
                "node", "-e",
                "const fs = require(\"node:fs\"); " +
                "const path = require(\"node:path\"); " +
                "try { " +
                "  const raw = fs.readFileSync(path.join(process.env.HOME, \".openclaw\", \"openclaw.json\"), \"utf8\"); " +
                "  const cfg = JSON.parse(raw); " +
                "  const port = cfg && cfg.gateway && typeof cfg.gateway.port === \"number\" ? cfg.gateway.port : 18789; " +
                "  process.stdout.write(String(port)); " +
                "} catch { " +
                "  process.stdout.write(\"18789\"); " +
                "}"
            });
            try (BufferedReader reader = new BufferedReader(new InputStreamReader(p.getInputStream()))) {
                String line = reader.readLine();
                return Integer.parseInt(line != null ? line.trim() : "18789");
            }
        } catch (Exception e) {
            return 18789;
        }
    }

    private static class TeeOutputStream extends OutputStream {
        private final OutputStream out1;
        private final OutputStream out2;

        TeeOutputStream(OutputStream out1, OutputStream out2) {
            this.out1 = out1;
            this.out2 = out2;
        }

        @Override
        public void write(int b) throws IOException {
            out1.write(b);
            out2.write(b);
        }

        @Override
        public void write(byte[] b) throws IOException {
            out1.write(b);
            out2.write(b);
        }

        @Override
        public void write(byte[] b, int off, int len) throws IOException {
            out1.write(b, off, len);
            out2.write(b, off, len);
        }

        @Override
        public void flush() throws IOException {
            out1.flush();
            out2.flush();
        }

        @Override
        public void close() throws IOException {
            out1.close();
            out2.close();
        }
    }
}
