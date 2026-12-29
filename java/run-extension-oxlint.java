// abstraction-provenance: {"artifact_sha256": "bdf2e493ed8bdac6bc94f524266f536171acfe17d8e71c45ee6972ed1c9b79f0", "source_sha256": "12dffdae6f3576ff268694787ca9415cbb1e307cb0b7cb39a0784412c35e1318", "target_language": "java"}
// run-extension-oxlint.mjs — portiert nach java
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/lib/run-extension-oxlint.mjs
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

import java.io.IOException;
import java.math.BigDecimal;
import java.nio.channels.FileChannel;
import java.nio.channels.FileLock;
import java.nio.charset.StandardCharsets;
import java.nio.file.DirectoryStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardOpenOption;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.locks.ReentrantLock;

public final class RunExtensionOxlint {
    private static final Map<String, ReentrantLock> JVM_LOCKS = new ConcurrentHashMap<>();

    private RunExtensionOxlint() {
    }

    public record Params(
            List<String> roots,
            String toolName,
            String lockName,
            String tempDirPrefix,
            String emptyMessage,
            List<String> cliArgs) {
        public Params {
            roots = List.copyOf(roots);
            cliArgs = List.copyOf(cliArgs);
        }
    }

    public static int runExtensionOxlint(Params params) throws IOException, InterruptedException {
        Path repoRoot = Path.of("").toAbsolutePath().normalize();
        Path oxlintPath = repoRoot.resolve("node_modules").resolve(".bin").resolve("oxlint");
        LockHandle releaseLock = acquireLocalHeavyCheckLockSync(
                repoRoot, params.toolName(), params.lockName());

        Path tempDir = null;
        int exitCode = 0;

        try {
            tempDir = Files.createTempDirectory(Path.of(System.getProperty("java.io.tmpdir")),
                    params.tempDirPrefix());
            Path tempConfigPath = tempDir.resolve("oxlint.json");

            prepareExtensionPackageBoundaryArtifacts(repoRoot);

            List<String> extensionFiles = new ArrayList<>();
            for (String root : params.roots()) {
                extensionFiles.addAll(collectTypeScriptFiles(repoRoot.resolve(root).normalize(), repoRoot));
            }

            if (extensionFiles.isEmpty()) {
                System.err.println(params.emptyMessage());
                return 1;
            }

            writeTempOxlintConfig(repoRoot, tempConfigPath);

            List<String> baseArgs = new ArrayList<>();
            baseArgs.add("-c");
            baseArgs.add(tempConfigPath.toString());
            baseArgs.addAll(params.cliArgs());
            baseArgs.addAll(extensionFiles);

            PolicyResult policyResult = applyLocalOxlintPolicy(baseArgs, System.getenv());
            ProcessBuilder builder = createProcessBuilder(oxlintPath.toString(), policyResult.args());
            builder.directory(repoRoot.toFile());
            builder.inheritIO();
            builder.environment().clear();
            builder.environment().putAll(policyResult.env());

            exitCode = runProcess(builder);
            return exitCode;
        } finally {
            if (tempDir != null) {
                deleteRecursively(tempDir);
            }
            releaseLock.release();
        }
    }

    private static void prepareExtensionPackageBoundaryArtifacts(Path repoRoot)
            throws IOException, InterruptedException {
        LockHandle releaseLock = acquireLocalHeavyCheckLockSync(
                repoRoot,
                "extension-package-boundary-artifacts",
                "extension-package-boundary-artifacts");
        int exitCode = 0;

        try {
            Path scriptPath = repoRoot.resolve("scripts")
                    .resolve("prepare-extension-package-boundary-artifacts.mjs");
            String nodeExecutable = System.getenv().getOrDefault("NODE", "node");
            ProcessBuilder builder = new ProcessBuilder(nodeExecutable, scriptPath.toString());
            builder.directory(repoRoot.toFile());
            builder.inheritIO();
            exitCode = runProcess(builder);
        } finally {
            releaseLock.release();
        }

        if (exitCode != 0) {
            System.setProperty("run-extension-oxlint.prepare-exit-code", Integer.toString(exitCode));
        }
    }

    private static int runProcess(ProcessBuilder builder) throws IOException, InterruptedException {
        try {
            return builder.start().waitFor();
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            throw e;
        }
    }

    private static ProcessBuilder createProcessBuilder(String executable, List<String> args) {
        List<String> command = new ArrayList<>();

        if (System.getProperty("os.name", "").toLowerCase().contains("win")) {
            StringBuilder shellCommand = new StringBuilder(quoteWindowsArgument(executable));
            for (String arg : args) {
                shellCommand.append(' ').append(quoteWindowsArgument(arg));
            }
            command.add("cmd.exe");
            command.add("/d");
            command.add("/s");
            command.add("/c");
            command.add(shellCommand.toString());
        } else {
            command.add(executable);
            command.addAll(args);
        }

        return new ProcessBuilder(command);
    }

    private static String quoteWindowsArgument(String value) {
        if (value.isEmpty()) {
            return "\"\"";
        }

        if (!value.matches(".*[\\s\"&|<>^()].*")) {
            return value;
        }

        StringBuilder quoted = new StringBuilder("\"");
        int backslashes = 0;
        for (int i = 0; i < value.length(); i++) {
            char c = value.charAt(i);
            if (c == '\\') {
                backslashes++;
            } else if (c == '"') {
                quoted.append("\\".repeat(backslashes * 2 + 1)).append('"');
                backslashes = 0;
            } else {
                quoted.append("\\".repeat(backslashes)).append(c);
                backslashes = 0;
            }
        }
        quoted.append("\\".repeat(backslashes * 2)).append('"');
        return quoted.toString();
    }

    private static void writeTempOxlintConfig(Path repoRoot, Path configPath) throws IOException {
        Path sourcePath = repoRoot.resolve(".oxlintrc.json");
        Object parsed = new JsonParser(Files.readString(sourcePath, StandardCharsets.UTF_8)).parse();

        if (!(parsed instanceof Map<?, ?> rawConfig)) {
            throw new IOException(".oxlintrc.json must contain a JSON object");
        }

        Map<String, Object> config = new LinkedHashMap<>();
        for (Map.Entry<?, ?> entry : rawConfig.entrySet()) {
            if (entry.getKey() instanceof String key) {
                config.put(key, entry.getValue());
            }
        }

        config.remove("$schema");

        Object ignorePatternsValue = config.get("ignorePatterns");
        if (ignorePatternsValue instanceof List<?> ignorePatterns) {
            for (Object pattern : ignorePatterns) {
                if (pattern instanceof String stringPattern
                        && isTopLevelExtensionsIgnorePattern(stringPattern)) {
                    throw new IOException(
                            "Refusing to run extension oxlint with .oxlintrc.json ignore pattern "
                                    + JsonWriter.stringify(stringPattern)
                                    + ". Remove the top-level extensions ignore so root and focused lint agree.");
                }
            }
        }

        Files.writeString(configPath, JsonWriter.pretty(config) + "\n", StandardCharsets.UTF_8);
    }

    private static boolean isTopLevelExtensionsIgnorePattern(String pattern) {
        String normalized = pattern.trim().replace('\\', '/');
        while (normalized.startsWith("./")) {
            normalized = normalized.substring(2);
        }
        if (normalized.startsWith("/")) {
            normalized = normalized.substring(1);
        }

        return normalized.equals("extensions")
                || normalized.equals("extensions/")
                || normalized.equals("extensions/**");
    }

    private static List<String> collectTypeScriptFiles(Path directoryPath, Path repoRoot)
            throws IOException {
        List<Path> entries = new ArrayList<>();

        try (DirectoryStream<Path> stream = Files.newDirectoryStream(directoryPath)) {
            for (Path entry : stream) {
                entries.add(entry);
            }
        }

        entries.sort(Comparator.comparing(path -> path.getFileName().toString()));
        List<String> files = new ArrayList<>();

        for (Path entry : entries) {
            if (Files.isDirectory(entry) && !Files.isSymbolicLink(entry)) {
                files.addAll(collectTypeScriptFiles(entry, repoRoot));
                continue;
            }

            if (!Files.isRegularFile(entry, java.nio.file.LinkOption.NOFOLLOW_LINKS)) {
                continue;
            }

            String name = entry.getFileName().toString();
            if (!name.endsWith(".ts") && !name.endsWith(".tsx")) {
                continue;
            }

            files.add(repoRoot.relativize(entry.toAbsolutePath().normalize())
                    .toString().replace('\\', '/'));
        }

        return files;
    }

    private static LockHandle acquireLocalHeavyCheckLockSync(
            Path cwd, String toolName, String lockName) throws IOException {
        String key = cwd.toAbsolutePath().normalize() + "\u0000" + lockName;
        ReentrantLock jvmLock = JVM_LOCKS.computeIfAbsent(key, ignored -> new ReentrantLock());
        jvmLock.lock();

        Path lockDirectory = Path.of(System.getProperty("java.io.tmpdir"), "local-heavy-check-locks");
        Files.createDirectories(lockDirectory);
        String fileName = Integer.toHexString(key.hashCode()) + "-"
                + Integer.toHexString(toolName.hashCode()) + ".lock";
        Path lockPath = lockDirectory.resolve(fileName);
        FileChannel channel = null;

        try {
            channel = FileChannel.open(lockPath,
                    StandardOpenOption.CREATE, StandardOpenOption.WRITE);
            FileLock fileLock = channel.lock();
            return new LockHandle(jvmLock, channel, fileLock);
        } catch (IOException | RuntimeException e) {
            if (channel != null) {
                channel.close();
            }
            jvmLock.unlock();
            throw e;
        }
    }

    private static PolicyResult applyLocalOxlintPolicy(
            List<String> baseArgs, Map<String, String> env) {
        return new PolicyResult(new ArrayList<>(baseArgs), new LinkedHashMap<>(env));
    }

    private static void deleteRecursively(Path path) throws IOException {
        if (!Files.exists(path)) {
            return;
        }

        try (var paths = Files.walk(path)) {
            for (Path item : paths.sorted(Comparator.reverseOrder()).toList()) {
                Files.deleteIfExists(item);
            }
        }
    }

    private record PolicyResult(List<String> args, Map<String, String> env) {
    }

    private static final class LockHandle {
        private final ReentrantLock jvmLock;
        private final FileChannel channel;
        private final FileLock fileLock;
        private boolean released;

        private LockHandle(ReentrantLock jvmLock, FileChannel channel, FileLock fileLock) {
            this.jvmLock = jvmLock;
            this.channel = channel;
            this.fileLock = fileLock;
        }

        private synchronized void release() throws IOException {
            if (released) {
                return;
            }
            released = true;
            try {
                fileLock.release();
            } finally {
                try {
                    channel.close();
                } finally {
                    jvmLock.unlock();
                }
            }
        }
    }

    private static final class JsonParser {
        private final String text;
        private int index;

        private JsonParser(String text) {
            this.text = text;
        }

        private Object parse() throws IOException {
            skipWhitespace();
            Object value = parseValue();
            skipWhitespace();
            if (index != text.length()) {
                throw error("Unexpected trailing content");
            }
            return value;
        }

        private Object parseValue() throws IOException {
            skipWhitespace();
            if (index >= text.length()) {
                throw error("Unexpected end of JSON input");
            }

            char c = text.charAt(index);
            return switch (c) {
                case '{' -> parseObject();
                case '[' -> parseArray();
                case '"' -> parseString();
                case 't' -> parseLiteral("true", Boolean.TRUE);
                case 'f' -> parseLiteral("false", Boolean.FALSE);
                case 'n' -> parseLiteral("null", null);
                default -> {
                    if (c == '-' || Character.isDigit(c)) {
                        yield parseNumber();
                    }
                    throw error("Unexpected character");
                }
            };
        }

        private Map<String, Object> parseObject() throws IOException {
            index++;
            skipWhitespace();
            Map<String, Object> object = new LinkedHashMap<>();
            if (consume('}')) {
                return object;
            }

            while (true) {
                skipWhitespace();
                if (index >= text.length() || text.charAt(index) != '"') {
                    throw error("Expected an object key");
                }
                String key = parseString();
                skipWhitespace();
                expect(':');
                Object value = parseValue();
                object.put(key, value);
                skipWhitespace();
                if (consume('}')) {
                    return object;
                }
                expect(',');
            }
        }

        private List<Object> parseArray() throws IOException {
            index++;
            skipWhitespace();
            List<Object> array = new ArrayList<>();
            if (consume(']')) {
                return array;
            }

            while (true) {
                array.add(parseValue());
                skipWhitespace();
                if (consume(']')) {
                    return array;
                }
                expect(',');
            }
        }

        private String parseString() throws IOException {
            expect('"');
            StringBuilder result = new StringBuilder();

            while (index < text.length()) {
                char c = text.charAt(index++);
                if (c == '"') {
                    return result.toString();
                }
                if (c != '\\') {
                    if (c < 0x20) {
                        throw error("Invalid control character in string");
                    }
                    result.append(c);
                    continue;
                }
                if (index >= text.length()) {
                    throw error("Unterminated escape sequence");
                }

                char escape = text.charAt(index++);
                switch (escape) {
                    case '"', '\\', '/' -> result.append(escape);
                    case 'b' -> result.append('\b');
                    case 'f' -> result.append('\f');
                    case 'n' -> result.append('\n');
                    case 'r' -> result.append('\r');
                    case 't' -> result.append('\t');
                    case 'u' -> {
                        if (index + 4 > text.length()) {
                            throw error("Invalid Unicode escape");
                        }
                        try {
                            result.append((char) Integer.parseInt(text.substring(index, index + 4), 16));
                        } catch (NumberFormatException e) {
                            throw error("Invalid Unicode escape");
                        }
                        index += 4;
                    }
                    default -> throw error("Invalid escape sequence");
                }
            }

            throw error("Unterminated string");
        }

        private Object parseNumber() throws IOException {
            int start = index;
            if (consume('-') && index >= text.length()) {
                throw error("Invalid number");
            }

            if (consume('0')) {
                if (index < text.length() && Character.isDigit(text.charAt(index))) {
                    throw error("Invalid number");
                }
            } else {
                consumeDigits();
            }

            if (consume('.')) {
                int before = index;
                consumeDigits();
                if (before == index) {
                    throw error("Invalid number");
                }
            }

            if (consume('e') || consume('E')) {
                if (!consume('+')) {
                    consume('-');
                }
                int before = index;
                consumeDigits();
                if (before == index) {
                    throw error("Invalid number");
                }
            }

            try {
                return new BigDecimal(text.substring(start, index));
            } catch (NumberFormatException e) {
                throw error("Invalid number");
            }
        }

        private void consumeDigits() {
            while (index < text.length() && Character.isDigit(text.charAt(index))) {
                index++;
            }
        }

        private Object parseLiteral(String literal, Object value) throws IOException {
            if (!text.startsWith(literal, index)) {
                throw error("Invalid JSON literal");
            }
            index += literal.length();
            return value;
        }

        private boolean consume(char expected) {
            if (index < text.length() && text.charAt(index) == expected) {
                index++;
                return true;
            }
            return false;
        }

        private void expect(char expected) throws IOException {
            if (!consume(expected)) {
                throw error("Expected '" + expected + "'");
            }
        }

        private void skipWhitespace() {
            while (index < text.length()) {
                char c = text.charAt(index);
                if (c == ' ' || c == '\n' || c == '\r' || c == '\t') {
                    index++;
                } else {
                    return;
                }
            }
        }

        private IOException error(String message) {
            return new IOException(message + " at position " + index);
        }
    }

    private static final class JsonWriter {
        private JsonWriter() {
        }

        private static String stringify(Object value) {
            StringBuilder result = new StringBuilder();
            append(value, result, 0, false);
            return result.toString();
        }

        private static String pretty(Object value) {
            StringBuilder result = new StringBuilder();
            append(value, result, 0, true);
            return result.toString();
        }

        private static void append(Object value, StringBuilder out, int depth, boolean pretty) {
            if (value == null) {
                out.append("null");
            } else if (value instanceof String string) {
                appendString(string, out);
            } else if (value instanceof Boolean bool) {
                out.append(bool);
            } else if (value instanceof BigDecimal number) {
                out.append(number.stripTrailingZeros().toPlainString());
            } else if (value instanceof Number number) {
                out.append(number);
            } else if (value instanceof Map<?, ?> map) {
                appendObject(map, out, depth, pretty);
            } else if (value instanceof List<?> list) {
                appendArray(list, out, depth, pretty);
            } else {
                throw new IllegalArgumentException("Unsupported JSON value");
            }
        }

        private static void appendObject(Map<?, ?> map, StringBuilder out, int depth, boolean pretty) {
            out.append('{');
            boolean first = true;
            for (Map.Entry<?, ?> entry : map.entrySet()) {
                if (!(entry.getKey() instanceof String key)) {
                    continue;
                }
                if (!first) {
                    out.append(',');
                }
                if (pretty) {
                    out.append('\n');
                    indent(out, depth + 1);
                }
                appendString(key, out);
                out.append(pretty ? ": " : ":");
                append(entry.getValue(), out, depth + 1, pretty);
                first = false;
            }
            if (pretty && !first) {
                out.append('\n');
                indent(out, depth);
            }
            out.append('}');
        }

        private static void appendArray(List<?> list, StringBuilder out, int depth, boolean pretty) {
            out.append('[');
            for (int i = 0; i < list.size(); i++) {
                if (i > 0) {
                    out.append(',');
                }
                if (pretty) {
                    out.append('\n');
                    indent(out, depth + 1);
                }
                append(list.get(i), out, depth + 1, pretty);
            }
            if (pretty && !list.isEmpty()) {
                out.append('\n');
                indent(out, depth);
            }
            out.append(']');
        }

        private static void indent(StringBuilder out, int depth) {
            out.append("  ".repeat(depth));
        }

        private static void appendString(String value, StringBuilder out) {
            out.append('"');
            for (int i = 0; i < value.length(); i++) {
                char c = value.charAt(i);
                switch (c) {
                    case '"' -> out.append("\\\"");
                    case '\\' -> out.append("\\\\");
                    case '\b' -> out.append("\\b");
                    case '\f' -> out.append("\\f");
                    case '\n' -> out.append("\\n");
                    case '\r' -> out.append("\\r");
                    case '\t' -> out.append("\\t");
                    default -> {
                        if (c < 0x20) {
                            out.append(String.format("\\u%04x", (int) c));
                        } else {
                            out.append(c);
                        }
                    }
                }
            }
            out.append('"');
        }
    }
}
