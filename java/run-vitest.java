// abstraction-provenance: {"artifact_sha256": "43dfc6c464baecd5133c48313743a3395f7575ca8c7f8573991b6b28dca06df5", "source_sha256": "2516612af0a0435eb92af19fa6d322dbf03b3c95168e1f623ea14087f9e79413", "target_language": "java"}
// run-vitest.mjs — portiert nach java
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/run-vitest.mjs
// Erzeugt: 2026-12-14 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.nio.charset.StandardCharsets;
import java.util.*;
import java.util.concurrent.atomic.AtomicBoolean;

public class RunVitest {

    private static final Set<String> TRUTHY_ENV_VALUES = new HashSet<>(Arrays.asList("1", "true", "yes", "on"));
    private static final List<String> SUPPRESSED_VITEST_STDERR_PATTERNS = Collections.singletonList("[PLUGIN_TIMINGS] Warning:");

    public static boolean isTruthyEnvValue(String value) {
        if (value == null) return false;
        return TRUTHY_ENV_VALUES.contains(value.trim().toLowerCase());
    }

    public static List<String> resolveVitestNodeArgs(Map<String, String> env) {
        if (isTruthyEnvValue(env.get("OPENCLAW_VITEST_ENABLE_MAGLEV"))) {
            return Collections.emptyList();
        }
        return Collections.singletonList("--no-maglev");
    }

    public static String resolveVitestCliEntry() {
        try {
            // Simulate require.resolve("vitest/package.json")
            // In Java, we can't directly resolve npm packages, so we assume vitest is installed
            // and provide a fallback path. In real usage, this would need proper integration
            // with the project's build system or a way to locate node_modules.
            // For now, we use a placeholder that mimics the behavior.
            String vitestPackageJsonPath = findVitestPackageJson();
            if (vitestPackageJsonPath == null) {
                throw new RuntimeException("Could not locate vitest/package.json");
            }
            File vitestPackageJsonFile = new File(vitestPackageJsonPath);
            return new File(vitestPackageJsonFile.getParent(), "vitest.mjs").getAbsolutePath();
        } catch (Exception e) {
            throw new RuntimeException("Failed to resolve vitest CLI entry", e);
        }
    }

    private static String findVitestPackageJson() {
        // Naive implementation: search upward from current directory for node_modules/vitest/package.json
        File currentDir = new File(".").getAbsoluteFile();
        while (currentDir != null) {
            File vitestPkg = new File(new File(currentDir, "node_modules"), "vitest/package.json");
            if (vitestPkg.exists()) {
                return vitestPkg.getAbsolutePath();
            }
            File parent = currentDir.getParentFile();
            if (parent == null || parent.equals(currentDir)) break;
            currentDir = parent;
        }
        return null;
    }

    public static Map<String, String> resolveVitestSpawnParams(Map<String, String> env, String platform) {
        Map<String, String> result = new HashMap<>(env);
        boolean detached = shouldUseDetachedVitestProcessGroup(platform);
        // Note: Java ProcessBuilder does not support 'detached' directly.
        // We'll handle it via ProcessBuilder.start() and process group management if needed.
        // For simplicity, we store the flag in the returned map for later use.
        result.put("__VITEST_DETACHED__", String.valueOf(detached));
        return result;
    }

    public static boolean shouldUseDetachedVitestProcessGroup(String platform) {
        // Mimic behavior: on POSIX systems, detach; on Windows, do not.
        return !platform.toLowerCase().startsWith("win");
    }

    public static boolean shouldSuppressVitestStderrLine(String line) {
        return SUPPRESSED_VITEST_STDERR_PATTERNS.stream().anyMatch(line::contains);
    }

    public static void forwardVitestOutput(InputStream stream, OutputStream target, java.util.function.Predicate<String> shouldSuppressLine) {
        if (stream == null) return;

        Thread thread = new Thread(() -> {
            BufferedReader reader = new BufferedReader(new InputStreamReader(stream, StandardCharsets.UTF_8));
            StringBuilder buffer = new StringBuilder();
            try {
                char[] buf = new char[1024];
                int len;
                while ((len = reader.read(buf)) != -1) {
                    buffer.append(buf, 0, len);
                    int pos = 0;
                    while (true) {
                        int newlineIndex = buffer.indexOf("\n", pos);
                        if (newlineIndex == -1) break;
                        String line = buffer.substring(0, newlineIndex + 1);
                        buffer.delete(0, newlineIndex + 1);
                        pos = 0;
                        if (!shouldSuppressLine.test(line)) {
                            target.write(line.getBytes(StandardCharsets.UTF_8));
                            target.flush();
                        }
                    }
                }
                // Handle remaining buffer
                if (buffer.length() > 0 && !shouldSuppressLine.test(buffer.toString())) {
                    target.write(buffer.toString().getBytes(StandardCharsets.UTF_8));
                    target.flush();
                }
            } catch (IOException e) {
                // Ignore or log
            }
        });
        thread.setDaemon(true);
        thread.start();
    }

    public static void main(String[] args) {
        Map<String, String> env = System.getenv();
        String platform = System.getProperty("os.name").toLowerCase();

        if (args.length == 0) {
            System.err.println("usage: java RunVitest <vitest args...>");
            System.exit(1);
        }

        Map<String, String> spawnParams = resolveVitestSpawnParams(env, platform);
        boolean detached = Boolean.parseBoolean(spawnParams.getOrDefault("__VITEST_DETACHED__", "false"));

        List<String> pnpmArgs = new ArrayList<>();
        pnpmArgs.add("exec");
        pnpmArgs.add("node");
        pnpmArgs.addAll(resolveVitestNodeArgs(env));
        pnpmArgs.add(resolveVitestCliEntry());
        Collections.addAll(pnpmArgs, args);

        try {
            // Attempt to run via pnpm
            ProcessBuilder pb = new ProcessBuilder("pnpm", pnpmArgs);
            pb.environment().putAll(env);
            pb.redirectErrorStream(false);

            Process child = pb.start();

            // Forward stdout/stderr
            forwardVitestOutput(child.getInputStream(), System.out, s -> false);
            forwardVitestOutput(child.getErrorStream(), System.err, RunVitest::shouldSuppressVitestStderrLine);

            // Wait for exit
            int code = child.waitFor();

            // Cleanup (no-op in Java unless we manage process groups explicitly)
            // In real usage, you'd need to implement process group teardown for POSIX systems.

            if (code != 0) {
                System.exit(code);
            }
        } catch (IOException e) {
            System.err.println("Failed to spawn pnpm runner: " + e.getMessage());
            System.exit(1);
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            System.err.println("Process interrupted: " + e.getMessage());
            System.exit(1);
        }
    }
}
