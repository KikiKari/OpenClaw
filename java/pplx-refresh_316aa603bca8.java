// abstraction-provenance: {"artifact_sha256": "c3e6b4d1fe16734a5c7622627e646917c9b6590b43f63d399c55062743d45cbf", "source_sha256": "47740d82dac30833751ad7e0c569c7c084b01b1468243a6aebaf3f4a526f0a93", "target_language": "java"}
// pplx-refresh.sh — portiert nach java
// Quelle: shell, OpenClaw@main:scripts/pplx-tools/pplx-refresh.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.nio.file.*;
import java.util.*;
import java.util.concurrent.TimeUnit;

public class PplxRefresh {
    public static void main(String[] args) {
        try {
            String home = System.getProperty("user.home");
            String here = Paths.get("").toAbsolutePath().toString();
            String cfg = System.getenv().getOrDefault("PERPLEXITY_CONFIG_DIR", home + "/.perplexity-mcp");
            String profile = System.getenv().getOrDefault("PERPLEXITY_PROFILE", "codespace");
            String cookieFile = args.length > 0 ? args[0] : home + "/pplx-cookies.txt";

            if (!Files.exists(Paths.get(cookieFile)) || Files.size(Paths.get(cookieFile)) == 0) {
                System.err.println("✗ Cookie file empty/missing: " + cookieFile);
                System.err.println("  Export __Secure-next-auth.session-token from your local browser");
                System.err.println("  (DevTools → Application → Cookies → www.perplexity.ai) into that file.");
                System.exit(1);
            }

            // 1. ensure the extension daemon has a usable browser (idempotent)
            ProcessBuilder setupPb = new ProcessBuilder("bash", here + "/pplx-setup.sh");
            setupPb.inheritIO();
            Process setupProcess = setupPb.start();
            setupProcess.waitFor();

            // 2. daemon pid + vault passphrase (never guessed — read from the live daemon)
            String lock = cfg + "/daemon.lock";
            if (!Files.exists(Paths.get(lock))) {
                System.err.println("✗ no daemon.lock at " + lock + " — is the extension running?");
                System.exit(1);
            }

            String pidLine = Files.lines(Paths.get(lock))
                    .map(line -> line.replaceAll(".*\"pid\"\\s*:\\s*\"?(\\d+).*", "$1"))
                    .findFirst()
                    .orElse(null);

            if (pidLine == null || !isProcessRunning(pidLine)) {
                System.err.println("✗ daemon pid " + pidLine + " not running");
                System.exit(1);
            }

            String pass = getEnvVariableFromProcess(pidLine, "PERPLEXITY_VAULT_PASSPHRASE");
            if (pass == null || pass.isEmpty()) {
                System.err.println("✗ no PERPLEXITY_VAULT_PASSPHRASE in daemon env");
                System.exit(1);
            }

            // 3. locate the perplexity-user-mcp dist (populate npx cache if needed)
            String dist = findDistDirectory(home + "/.npm/_npx");

            if (dist == null || dist.isEmpty()) {
                ProcessBuilder npxPb = new ProcessBuilder("npx", "-y", "perplexity-user-mcp", "--version");
                npxPb.redirectOutput(new File("/dev/null"));
                npxPb.redirectError(new File("/dev/null"));
                Process npxProcess = npxPb.start();
                npxProcess.waitFor();

                dist = findDistDirectory(home + "/.npm/_npx");
            }

            // 4. inject
            ProcessBuilder injectPb = new ProcessBuilder("node", here + "/pplx-inject.mjs", cookieFile);
            Map<String, String> env = injectPb.environment();
            env.put("PERPLEXITY_VAULT_PASSPHRASE", pass);
            env.put("PERPLEXITY_CONFIG_DIR", cfg);
            env.put("PERPLEXITY_PROFILE", profile);
            env.put("PPLX_DIST", dist);
            injectPb.inheritIO();
            Process injectProcess = injectPb.start();
            injectProcess.waitFor();

            // 5. trigger daemon reinit
            String reinitPath = cfg + "/profiles/" + profile + "/.reinit";
            Files.write(Paths.get(reinitPath), String.valueOf(System.currentTimeMillis()).getBytes());
            System.out.println("→ reinit triggered, waiting for daemon...");

            // 6. verify
            String stat = cfg + "/profiles/" + profile + "/daemon-status.json";
            for (int i = 1; i <= 20; i++) {
                Thread.sleep(1500);
                String auth = getJsonValueFromFile(stat, "authenticated");
                String tier = getJsonValueFromFile(stat, "tier");
                if ("true".equals(auth)) {
                    System.out.println("✅ authenticated — tier: " + tier);
                    System.exit(0);
                }
            }
            System.err.println("⚠️  not authenticated yet. Check: tail -20 " + cfg + "/daemon.log");
            System.exit(1);

        } catch (Exception e) {
            e.printStackTrace();
            System.exit(1);
        }
    }

    private static boolean isProcessRunning(String pid) {
        try {
            Process process = new ProcessBuilder("ps", "-p", pid, "-o", "pid=").start();
            return process.waitFor() == 0;
        } catch (Exception e) {
            return false;
        }
    }

    private static String getEnvVariableFromProcess(String pid, String varName) throws IOException {
        Path environPath = Paths.get("/proc/" + pid + "/environ");
        if (!Files.exists(environPath)) {
            return null;
        }

        List<String> lines = Arrays.asList(new String(Files.readAllBytes(environPath)).split("\0"));
        return lines.stream()
                .filter(line -> line.startsWith(varName + "="))
                .map(line -> line.substring((varName + "=").length()))
                .findFirst()
                .orElse(null);
    }

    private static String findDistDirectory(String basePath) throws IOException {
        try (Stream<Path> paths = Files.walk(Paths.get(basePath))) {
            return paths.filter(Files::isDirectory)
                    .filter(path -> path.toString().contains("perplexity-user-mcp/dist"))
                    .map(Path::toString)
                    .findFirst()
                    .orElse(null);
        }
    }

    private static String getJsonValueFromFile(String filePath, String key) {
        try {
            String content = new String(Files.readAllBytes(Paths.get(filePath)));
            String pattern = "\"" + key + "\"\\s*:\\s*(\"[^\"]*\"|[^,}]+)";
            java.util.regex.Pattern regex = java.util.regex.Pattern.compile(pattern);
            java.util.regex.Matcher matcher = regex.matcher(content);
            if (matcher.find()) {
                String value = matcher.group(1).trim();
                if (value.startsWith("\"") && value.endsWith("\"")) {
                    return value.substring(1, value.length() - 1);
                }
                return value;
            }
        } catch (IOException e) {
            // ignore
        }
        return "";
    }
}
