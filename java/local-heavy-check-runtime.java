// abstraction-provenance: {"artifact_sha256": "ddfdca8a08dab81d48ca3a725abf4723643a5b16a2baed49b5fb44b50c580b19", "source_sha256": "468c481d81e0f7be811c3a7f96c82b4c75d15e938a323338baaa6232a5d5235f", "target_language": "java"}
// local-heavy-check-runtime.mjs — portiert nach java
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/lib/local-heavy-check-runtime.mjs
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.nio.file.*;
import java.time.Instant;
import java.time.ZoneOffset;
import java.time.format.DateTimeFormatter;
import java.util.*;
import java.util.concurrent.TimeUnit;
import java.util.stream.Stream;

public class LocalHeavyCheckRuntime {
    private static final long GIB = (long) Math.pow(1024, 3);
    private static final String DEFAULT_LOCAL_GO_GC = "30";
    private static final String DEFAULT_LOCAL_GO_MEMORY_LIMIT = "3GiB";
    private static final String DEFAULT_LOCAL_TSGO_BUILD_INFO_FILE = ".artifacts/tsgo-cache/root.tsbuildinfo";
    private static final long DEFAULT_LOCK_TIMEOUT_MS = 10 * 60 * 1000;
    private static final long DEFAULT_LOCK_POLL_MS = 500;
    private static final long DEFAULT_LOCK_PROGRESS_MS = 15 * 1000;
    private static final long DEFAULT_STALE_LOCK_MS = 30 * 1000;
    private static final long DEFAULT_FAST_LOCAL_CHECK_MIN_MEMORY_BYTES = 48 * GIB;
    private static final int DEFAULT_FAST_LOCAL_CHECK_MIN_CPUS = 12;

    public static boolean isLocalCheckEnabled(Map<String, String> env) {
        String raw = getEnv(env, "OPENCLAW_LOCAL_CHECK");
        if (raw == null) return true;
        raw = raw.trim().toLowerCase();
        return !raw.equals("0") && !raw.equals("false");
    }

    public static boolean hasFlag(List<String> args, String name) {
        return args.stream().anyMatch(arg -> arg.equals(name) || arg.startsWith(name + "="));
    }

    public static Map<String, Object> applyLocalTsgoPolicy(List<String> args, Map<String, String> env, Map<String, Object> hostResources) {
        Map<String, String> nextEnv = new HashMap<>(env);
        List<String> nextArgs = new ArrayList<>(args);
        boolean defaultProjectRun = nextArgs.isEmpty();

        if (!hasFlag(nextArgs, "--declaration") && !nextArgs.contains("-d")) {
            insertBeforeSeparator(nextArgs, "--declaration", "false");
        }

        if (!isLocalCheckEnabled(nextEnv)) {
            return Map.of("env", nextEnv, "args", nextArgs);
        }

        if (defaultProjectRun) {
            insertBeforeSeparator(nextArgs, "--incremental");
            insertBeforeSeparator(nextArgs, "--tsBuildInfoFile",
                    nextEnv.getOrDefault("OPENCLAW_TSGO_BUILD_INFO_FILE", DEFAULT_LOCAL_TSGO_BUILD_INFO_FILE));
        }

        if (shouldThrottleLocalHeavyChecks(nextEnv, hostResources)) {
            insertBeforeSeparator(nextArgs, "--singleThreaded");
            insertBeforeSeparator(nextArgs, "--checkers", "1");

            if (!nextEnv.containsKey("GOGC")) {
                nextEnv.put("GOGC", DEFAULT_LOCAL_GO_GC);
            }
            if (!nextEnv.containsKey("GOMEMLIMIT")) {
                nextEnv.put("GOMEMLIMIT", DEFAULT_LOCAL_GO_MEMORY_LIMIT);
            }
        }
        if (nextEnv.containsKey("OPENCLAW_TSGO_PPROF_DIR") && !hasFlag(nextArgs, "--pprofDir")) {
            insertBeforeSeparator(nextArgs, "--pprofDir", nextEnv.get("OPENCLAW_TSGO_PPROF_DIR"));
        }

        return Map.of("env", nextEnv, "args", nextArgs);
    }

    public static Map<String, Object> applyLocalOxlintPolicy(List<String> args, Map<String, String> env, Map<String, Object> hostResources) {
        Map<String, String> nextEnv = new HashMap<>(env);
        List<String> nextArgs = new ArrayList<>(args);

        insertBeforeSeparator(nextArgs, "--type-aware");
        insertBeforeSeparator(nextArgs, "--tsconfig", "tsconfig.oxlint.json");
        if (!hasFlag(nextArgs, "--report-unused-disable-directives") &&
                !hasFlag(nextArgs, "--report-unused-disable-directives-severity")) {
            insertBeforeSeparator(nextArgs, "--report-unused-disable-directives-severity", "error");
        }

        if (shouldThrottleLocalHeavyChecks(nextEnv, hostResources)) {
            insertBeforeSeparator(nextArgs, "--threads=1");
        }

        return Map.of("env", nextEnv, "args", nextArgs);
    }

    public static boolean shouldThrottleLocalHeavyChecks(Map<String, String> env, Map<String, Object> hostResources) {
        if (!isLocalCheckEnabled(env)) {
            return false;
        }

        String mode = readLocalCheckMode(env);
        if ("throttled".equals(mode)) {
            return true;
        }
        if ("full".equals(mode)) {
            return false;
        }

        Map<String, Object> resolvedHostResources = resolveHostResources(hostResources);
        long totalMemoryBytes = (Long) resolvedHostResources.get("totalMemoryBytes");
        int logicalCpuCount = (Integer) resolvedHostResources.get("logicalCpuCount");
        return totalMemoryBytes < DEFAULT_FAST_LOCAL_CHECK_MIN_MEMORY_BYTES ||
                logicalCpuCount < DEFAULT_FAST_LOCAL_CHECK_MIN_CPUS;
    }

    @FunctionalInterface
    public interface LockRelease {
        void release();
    }

    public static LockRelease acquireLocalHeavyCheckLockSync(Map<String, Object> params) {
        @SuppressWarnings("unchecked")
        Map<String, String> env = (Map<String, String>) params.getOrDefault("env", System.getenv());

        if (!isLocalCheckEnabled(env)) {
            return () -> {};
        }

        String cwd = (String) params.get("cwd");
        if (cwd == null) cwd = System.getProperty("user.dir");

        String commonDir = resolveGitCommonDir(cwd);
        String locksDir = Paths.get(commonDir, "openclaw-local-checks").toString();
        String lockName = (String) params.getOrDefault("lockName", "heavy-check");
        String lockDir = Paths.get(locksDir, lockName + ".lock").toString();
        String ownerPath = Paths.get(lockDir, "owner.json").toString();
        long timeoutMs = readPositiveInt(getEnv(env, "OPENCLAW_HEAVY_CHECK_LOCK_TIMEOUT_MS"), DEFAULT_LOCK_TIMEOUT_MS);
        long pollMs = readPositiveInt(getEnv(env, "OPENCLAW_HEAVY_CHECK_LOCK_POLL_MS"), DEFAULT_LOCK_POLL_MS);
        long progressMs = readPositiveInt(getEnv(env, "OPENCLAW_HEAVY_CHECK_LOCK_PROGRESS_MS"), DEFAULT_LOCK_PROGRESS_MS);
        long staleLockMs = readPositiveInt(getEnv(env, "OPENCLAW_HEAVY_CHECK_STALE_LOCK_MS"), DEFAULT_STALE_LOCK_MS);
        long startedAt = System.currentTimeMillis();
        boolean[] waitingLogged = {false};
        long[] lastProgressAt = {0};

        try {
            Files.createDirectories(Paths.get(locksDir));
        } catch (IOException e) {
            throw new RuntimeException(e);
        }

        String toolName = (String) params.get("toolName");

        if (params.get("lockName") == null) {
            cleanupLegacyLockDirs(locksDir, staleLockMs);
        }

        while (true) {
            try {
                Files.createDirectory(Paths.get(lockDir));
                writeOwnerFile(ownerPath, createOwnerJson(toolName, cwd));
                return () -> {
                    try {
                        Files.walkFileTree(Paths.get(lockDir), new SimpleFileVisitor<Path>() {
                            @Override
                            public FileVisitResult visitFile(Path file, BasicFileAttributes attrs) throws IOException {
                                Files.delete(file);
                                return FileVisitResult.CONTINUE;
                            }

                            @Override
                            public FileVisitResult postVisitDirectory(Path dir, IOException exc) throws IOException {
                                Files.delete(dir);
                                return FileVisitResult.CONTINUE;
                            }
                        });
                    } catch (IOException ignored) {
                    }
                };
            } catch (FileAlreadyExistsException ignored) {
                OwnerInfo owner = readOwnerFile(ownerPath);
                if (shouldReclaimLock(owner, lockDir, staleLockMs)) {
                    try {
                        Files.walkFileTree(Paths.get(lockDir), new SimpleFileVisitor<Path>() {
                            @Override
                            public FileVisitResult visitFile(Path file, BasicFileAttributes attrs) throws IOException {
                                Files.delete(file);
                                return FileVisitResult.CONTINUE;
                            }

                            @Override
                            public FileVisitResult postVisitDirectory(Path dir, IOException exc) throws IOException {
                                Files.delete(dir);
                                return FileVisitResult.CONTINUE;
                            }
                        });
                    } catch (IOException ignored2) {
                    }
                    continue;
                }

                long elapsedMs = System.currentTimeMillis() - startedAt;
                if (elapsedMs >= timeoutMs) {
                    String ownerLabel = describeOwner(owner);
                    throw new RuntimeException("[" + toolName + "] timed out waiting for the local heavy-check lock at " + lockDir +
                            (ownerLabel.isEmpty() ? "" : " (" + ownerLabel + ")") +
                            ". If no local heavy checks are still running, remove the stale lock and retry.", new IOException());
                }

                if (!waitingLogged[0]) {
                    String ownerLabel = describeOwner(owner);
                    System.err.println("[" + toolName + "] queued behind the local heavy-check lock" +
                            (ownerLabel.isEmpty() ? "" : " held by " + ownerLabel) + "...");
                    waitingLogged[0] = true;
                    lastProgressAt[0] = System.currentTimeMillis();
                } else if (System.currentTimeMillis() - lastProgressAt[0] >= progressMs) {
                    String ownerLabel = describeOwner(owner);
                    System.err.println("[" + toolName + "] still waiting " + formatElapsedMs(elapsedMs) +
                            " for the local heavy-check lock" +
                            (ownerLabel.isEmpty() ? "" : " held by " + ownerLabel) + "...");
                    lastProgressAt[0] = System.currentTimeMillis();
                }

                sleepSync(pollMs);
            } catch (IOException e) {
                throw new RuntimeException(e);
            }
        }
    }

    public static String resolveGitCommonDir(String cwd) {
        ProcessBuilder pb = new ProcessBuilder("git", "rev-parse", "--git-common-dir");
        pb.directory(new File(cwd));
        pb.redirectOutput(ProcessBuilder.Redirect.PIPE);
        pb.redirectError(ProcessBuilder.Redirect.PIPE);

        try {
            Process p = pb.start();
            StringBuilder output = new StringBuilder();
            try (BufferedReader reader = new BufferedReader(new InputStreamReader(p.getInputStream()))) {
                String line;
                while ((line = reader.readLine()) != null) {
                    output.append(line);
                }
            }
            p.waitFor();

            if (p.exitValue() == 0) {
                String raw = output.toString().trim();
                if (!raw.isEmpty()) {
                    return Paths.get(cwd, raw).toAbsolutePath().toString();
                }
            }
        } catch (IOException | InterruptedException ignored) {
        }
        return Paths.get(cwd, ".git").toString();
    }

    private static void cleanupLegacyLockDirs(String locksDir, long staleLockMs) {
        for (String legacyLockName : Arrays.asList("test")) {
            String legacyLockDir = Paths.get(locksDir, legacyLockName + ".lock").toString();
            Path legacyPath = Paths.get(legacyLockDir);
            if (!Files.exists(legacyPath)) continue;

            OwnerInfo owner = readOwnerFile(Paths.get(legacyLockDir, "owner.json").toString());
            if (shouldReclaimLock(owner, legacyLockDir, staleLockMs)) {
                try {
                    Files.walkFileTree(legacyPath, new SimpleFileVisitor<Path>() {
                        @Override
                        public FileVisitResult visitFile(Path file, BasicFileAttributes attrs) throws IOException {
                            Files.delete(file);
                            return FileVisitResult.CONTINUE;
                        }

                        @Override
                        public FileVisitResult postVisitDirectory(Path dir, IOException exc) throws IOException {
                            Files.delete(dir);
                            return FileVisitResult.CONTINUE;
                        }
                    });
                } catch (IOException ignored) {
                }
            }
        }
    }

    private static void insertBeforeSeparator(List<String> args, String... items) {
        if (items.length > 0 && hasFlag(args, items[0])) {
            return;
        }

        int separatorIndex = args.indexOf("--");
        int insertIndex = separatorIndex == -1 ? args.size() : separatorIndex;
        Collections.addAll(args.subList(insertIndex, insertIndex), items);
    }

    private static String readLocalCheckMode(Map<String, String> env) {
        String raw = getEnv(env, "OPENCLAW_LOCAL_CHECK_MODE");
        if (raw == null) return "throttled";
        raw = raw.trim().toLowerCase();
        if (raw.equals("throttled") || raw.equals("low-memory")) {
            return "throttled";
        }
        if (raw.equals("full") || raw.equals("fast")) {
            return "full";
        }
        return "throttled";
    }

    @SuppressWarnings("unchecked")
    private static Map<String, Object> resolveHostResources(Map<String, Object> hostResources) {
        if (hostResources != null) {
            return hostResources;
        }

        long totalMemoryBytes = Runtime.getRuntime().maxMemory();
        int logicalCpuCount = Runtime.getRuntime().availableProcessors();
        Map<String, Object> result = new HashMap<>();
        result.put("totalMemoryBytes", totalMemoryBytes);
        result.put("logicalCpuCount", logicalCpuCount);
        return result;
    }

    private static long readPositiveInt(String rawValue, long fallback) {
        if (rawValue == null) return fallback;
        try {
            long parsed = Long.parseLong(rawValue.trim());
            return parsed > 0 ? parsed : fallback;
        } catch (NumberFormatException e) {
            return fallback;
        }
    }

    private static void writeOwnerFile(String ownerPath, Map<String, Object> owner) throws IOException {
        String json = toJson(owner);
        Files.write(Paths.get(ownerPath), json.getBytes("UTF-8"));
    }

    private static OwnerInfo readOwnerFile(String ownerPath) {
        try {
            byte[] bytes = Files.readAllBytes(Paths.get(ownerPath));
            String content = new String(bytes, "UTF-8");
            return parseOwnerJson(content);
        } catch (IOException e) {
            return null;
        }
    }

    private static boolean shouldReclaimLock(OwnerInfo owner, String lockDir, long staleLockMs) {
        if (owner != null && owner.pid > 0) {
            return !isProcessAlive(owner.pid);
        }

        try {
            BasicFileAttributes attrs = Files.readAttributes(Paths.get(lockDir), BasicFileAttributes.class);
            long now = System.currentTimeMillis();
            long mtimeMs = attrs.lastModifiedTime().toMillis();
            return now - mtimeMs >= staleLockMs;
        } catch (IOException e) {
            return true;
        }
    }

    private static boolean isProcessAlive(int pid) {
        try {
            Process process = new ProcessBuilder("/bin/kill", "-0", String.valueOf(pid))
                    .redirectOutput(ProcessBuilder.Redirect.DISCARD)
                    .redirectError(ProcessBuilder.Redirect.DISCARD)
                    .start();
            int exitCode = process.waitFor();
            return exitCode == 0;
        } catch (IOException | InterruptedException e) {
            return false;
        }
    }

    private static String describeOwner(OwnerInfo owner) {
        if (owner == null) return "";
        String tool = owner.tool != null ? owner.tool : "unknown-tool";
        String pid = owner.pid > 0 ? "pid " + owner.pid : "unknown pid";
        String cwd = owner.cwd != null ? owner.cwd : "unknown cwd";
        return String.format("%s, %s, cwd %s", tool, pid, cwd);
    }

    private static String formatElapsedMs(long elapsedMs) {
        if (elapsedMs < 1000) {
            return elapsedMs + "ms";
        }
        double seconds = elapsedMs / 1000.0;
        if (seconds < 60) {
            return String.format(seconds >= 10 ? "%.0fs" : "%.1fs", seconds);
        }
        long minutes = (long) (seconds / 60);
        long remainderSeconds = Math.round(seconds % 60);
        return String.format("%dm %ds", minutes, remainderSeconds);
    }

    private static void sleepSync(long ms) {
        try {
            Thread.sleep(ms);
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
        }
    }

    private static String getEnv(Map<String, String> env, String key) {
        return env.getOrDefault(key, System.getenv(key));
    }

    private static Map<String, Object> createOwnerJson(String tool, String cwd) {
        Map<String, Object> owner = new HashMap<>();
        owner.put("pid", ProcessHandle.current().pid());
        owner.put("tool", tool);
        owner.put("cwd", cwd);
        owner.put("hostname", java.net.InetAddress.getLoopbackAddress().getHostName());
        owner.put("createdAt", Instant.now().atOffset(ZoneOffset.UTC).format(DateTimeFormatter.ISO_OFFSET_DATE_TIME));
        return owner;
    }

    private static String toJson(Map<String, Object> map) {
        StringBuilder sb = new StringBuilder();
        sb.append("{\n");
        List<String> entries = new ArrayList<>();
        for (Map.Entry<String, Object> entry : map.entrySet()) {
            entries.add("  \"" + entry.getKey() + "\": " + jsonValue(entry.getValue()));
        }
        sb.append(String.join(",\n", entries));
        sb.append("\n}\n");
        return sb.toString();
    }

    private static String jsonValue(Object value) {
        if (value instanceof String) {
            return "\"" + escapeJson((String) value) + "\"";
        } else if (value instanceof Number || value instanceof Boolean) {
            return value.toString();
        } else if (value == null) {
            return "null";
        } else {
            return "\"" + value.toString() + "\"";
        }
    }

    private static String escapeJson(String s) {
        return s.replace("\\", "\\\\")
                .replace("\"", "\\\"")
                .replace("\b", "\\b")
                .replace("\f", "\\f")
                .replace("\n", "\\n")
                .replace("\r", "\\r")
                .replace("\t", "\\t");
    }

    private static OwnerInfo parseOwnerJson(String content) {
        try {
            Map<String, Object> map = new HashMap<>();
            for (String line : content.split("\n")) {
                line = line.trim();
                if (line.startsWith("//") || line.startsWith("/*")) continue;
                if (line.startsWith("\"") && line.contains(":")) {
                    int colon = line.indexOf(':');
                    String key = unquote(line.substring(0, colon).trim());
                    String val = line.substring(colon + 1).trim();
                    if (val.startsWith("\"")) {
                        map.put(key, unquote(val));
                    } else if (val.equals("null")) {
                        map.put(key, null);
                    } else if (val.equals("true")) {
                        map.put(key, true);
                    } else if (val.equals("false")) {
                        map.put(key, false);
                    } else {
                        try {
                            map.put(key, Long.parseLong(val));
                        } catch (NumberFormatException e) {
                            map.put(key, val);
                        }
                    }
                }
            }
            OwnerInfo info = new OwnerInfo();
            info.pid = map.containsKey("pid") && map.get("pid") instanceof Number ? ((Number) map.get("pid")).intValue() : -1;
            info.tool = map.get("tool") instanceof String ? (String) map.get("tool") : null;
            info.cwd = map.get("cwd") instanceof String ? (String) map.get("cwd") : null;
            return info;
        } catch (Exception e) {
            return null;
        }
    }

    private static String unquote(String s) {
        if (s.length() < 2) return s;
        if (s.startsWith("\"") && s.endsWith("\"")) {
            s = s.substring(1, s.length() - 1);
        }
        return s.replace("\\\"", "\"")
                .replace("\\\\", "\\")
                .replace("\\b", "\b")
                .replace("\\f", "\f")
                .replace("\\n", "\n")
                .replace("\\r", "\r")
                .replace("\\t", "\t");
    }

    private static class OwnerInfo {
        int pid = -1;
        String tool;
        String cwd;
    }
}
