// abstraction-provenance: {"artifact_sha256": "3dfb6ed69570f95c5fa4b99623e4bdc0a99e4019921a299d52e2c5efd6141e40", "source_sha256": "29aab8d3e497ddaa7ec77edf107b153fe17970d064df8a91d7cfcedb7e30a7fd", "target_language": "java"}
// sandbox-browser-entrypoint.sh — portiert nach java
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/sandbox-browser-entrypoint.sh
// Erzeugt: 2026-12-11 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.util.*;
import java.util.concurrent.atomic.AtomicInteger;

public class SandboxBrowserEntryPoint {

    private static final String[] ENV_VARS = {
        "DBUS_SESSION_BUS_ADDRESS",
        "DISPLAY",
        "HOME",
        "XDG_CONFIG_HOME",
        "XDG_CACHE_HOME",
        "CDP_PORT",
        "VNC_PORT",
        "NOVNC_PORT",
        "ENABLE_NOVNC",
        "HEADLESS",
        "ALLOW_NO_SANDBOX",
        "NOVNC_PASSWORD",
        "DISABLE_GRAPHICS_FLAGS",
        "DISABLE_EXTENSIONS",
        "RENDERER_PROCESS_LIMIT",
        "AUTO_START_TIMEOUT_MS"
    };

    public static void main(String[] args) {
        setEnvVars();
        validateUint("CDP_PORT", System.getenv("CDP_PORT"), 1, 65535);
        validateUint("VNC_PORT", System.getenv("VNC_PORT"), 1, 65535);
        validateUint("NOVNC_PORT", System.getenv("NOVNC_PORT"), 1, 65535);
        validateUint("RENDERER_PROCESS_LIMIT", System.getenv("RENDERER_PROCESS_LIMIT"), 0, 65535);
        validateUint("AUTO_START_TIMEOUT_MS", System.getenv("AUTO_START_TIMEOUT_MS"), 0, 65535);

        String home = System.getenv("HOME");
        String cdpPort = System.getenv("CDP_PORT");
        String cdpSourceRange = System.getenv("CDP_SOURCE_RANGE");
        String enableNovnc = System.getenv("ENABLE_NOVNC").equals("1");
        String headless = System.getenv("HEADLESS").equals("1");
        String disableGraphics = System.getenv("DISABLE_GRAPHICS_FLAGS").equals("1");
        String disableExtensions = System.getenv("DISABLE_EXTENSIONS").equals("1");
        String rendererLimit = System.getenv("RENDERER_PROCESS_LIMIT");
        String autoTimeoutMs = System.getenv("AUTO_START_TIMEOUT_MS");

        Process xvfb = startXvfb(home);
        Process chromium = startChromium(home, cdpPort, cdpSourceRange, headless, disableGraphics, disableExtensions, rendererLimit);
        Process socat = null;
        Process x11vnc = null;
        Process websockify = null;

        if (enableNovnc && !headless) {
            String novncPassword = generatePassword();
            String vncPasswordFile = home + "/.vnc/passwd";
            x11vnc = startX11vnc(home, vncPasswordFile, System.getenv("VNC_PORT"));
            websockify = startWebsockify(home, System.getenv("NOVNC_PORT"), System.getenv("VNC_PORT"));
        }

        if (socat != null) {
            socat.start();
        }

        boolean cdpReady = waitForCDP(cdpPort, autoTimeoutMs);
        if (!cdpReady) {
            killProcesses(new ArrayList<>(Arrays.asList(xvfb, chromium, x11vnc, websockify)));
            return;
        }

        if (socat != null) {
            socat.start();
        }

        waitForAll(xvfb, chromium, x11vnc, websockify, socat);
        killProcesses(new ArrayList<>(Arrays.asList(xvfb, chromium, x11vnc, websockify, socat)));
    }

    private static void setEnvVars() {
        for (String var : ENV_VARS) {
            System.setProperty(var, System.getenv(var));
        }
    }

    private static void validateUint(String name, String value, int min, int max) {
        if (value == null || value.isEmpty()) return;
        int v = Integer.parseInt(value);
        if (v < min || v > max) {
            System.err.println(name + " out of range: " + v + " (min=" + min + ", max=" + max + ")");
            System.exit(1);
        }
    }

    private static Process startXvfb(String home) {
        ProcessBuilder pb = new ProcessBuilder("Xvfb", ":1", "-screen", "0", "1280x800x24", "-ac", "-nolisten", "tcp");
        pb.redirectErrorStream(true);
        return pb.start();
    }

    private static Process startChromium(String home, String cdpPort, String cdpSourceRange, boolean headless, boolean disableGraphics, boolean disableExtensions, String rendererLimit) {
        List<String> args = new ArrayList<>();
        args.add("chromium");
        args.add("about:blank");
        if (headless) {
            args.add("--headless");
        }
        if (disableGraphics) {
            args.add("--disable-gpu");
        }
        if (disableExtensions) {
            args.add("--disable-extensions");
        }
        if (rendererLimit != null && !rendererLimit.isEmpty()) {
            args.add("--renderer-process-limit=" + rendererLimit);
        }
        args.add("--remote-debugging-port=" + cdpPort);
        ProcessBuilder pb = new ProcessBuilder(args);
        pb.redirectErrorStream(true);
        return pb.start();
    }

    private static Process startSocat(String cdpPort, String cdpSourceRange) {
        String listenAddr = "TCP-Listen:" + cdpPort + ",fork,reuseaddr,bind=0.0.0.0";
        if (cdpSourceRange != null && !cdpSourceRange.isEmpty()) {
            listenAddr += ",range=" + cdpSourceRange;
        }
        ProcessBuilder pb = new ProcessBuilder("socat", listenAddr, "TCP:127.0.0.1:" + cdpPort);
        pb.redirectErrorStream(true);
        return pb.start();
    }

    private static Process startX11vnc(String home, String passwordFile, int vncPort) {
        List<String> args = new ArrayList<>();
        args.add("x11vnc");
        args.add("-display", ":1");
        args.add("-rfbport", Integer.toString(vncPort));
        args.add("-shared");
        args.add("-forever");
        args.add("-rfbauth", passwordFile);
        args.add("-localhost");
        ProcessBuilder pb = new ProcessBuilder(args);
        pb.redirectErrorStream(true);
        return pb.start();
    }

    private static Process startWebsockify(String home, int novncPort, int vncPort) {
        List<String> args = new ArrayList<>();
        args.add("websockify");
        args.add("--web", "/usr/share/novnc/");
        args.add(String.valueOf(novncPort));
        args.add("localhost:" + vncPort);
        ProcessBuilder pb = new ProcessBuilder(args);
        pb.redirectErrorStream(true);
        return pb.start();
    }

    private static String generatePassword() {
        String uuid = UUID.randomUUID().toString();
        uuid = uuid.replace("-", "");
        return uuid.substring(0, 8);
    }

    private static boolean waitForCDP(String port, int timeoutMs) {
        long startMs = System.currentTimeMillis();
        long deadline = startMs + timeoutMs;
        while (System.currentTimeMillis() < deadline) {
            try {
                if (Runtime.getRuntime().getProcesses().length == 0) {
                    return false;
                }
                Process p = Runtime.getRuntime().getProcesses()[0];
                if (p.getPid() == 0) {
                    return false;
                }
                if (p.getName().contains("chromium") && p.getPid() != 0) {
                    if (isAlive(p)) {
                        String url = "http://127.0.0.1:" + port + "/json/version";
                        try (OutputStream os = new OutputStream() {
                            @Override
                            public void write(int b) throws IOException {}
                        }) {
                            ProcessBuilder pb = new ProcessBuilder("curl", "-fsS", "--max-time", "0.5", url);
                            pb.redirectErrorStream(true);
                            pb.start();
                            return true;
                        }
                    }
                }
            } catch (Exception e) {
                // ignore
            }
            Thread.sleep(200);
        }
        return false;
    }

    private static boolean isAlive(Process p) {
        try {
            return p.isAlive();
        } catch (Exception e) {
            return false;
        }
    }

    private static void waitForAll(Process... p) {
        for (Process proc : p) {
            if (proc != null) {
                proc.waitFor();
            }
        }
    }

    private static void killProcesses(List<Process> p) {
        for (Process proc : p) {
            if (proc != null) {
                proc.destroyForcibly();
            }
        }
    }
}
