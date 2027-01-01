// abstraction-provenance: {"artifact_sha256": "2ced505aca8e7a0ef429f276bb2107e9b650d9af5a05a9b3b34718168a28aa3a", "source_sha256": "cd0bfcd0719418f4f0877e7488a8136ca9e8ba296aaaf669b43c7da1dca0f581", "target_language": "java"}
// test-built-bundled-channel-entry-smoke.mjs — portiert nach java
// Quelle: javascript, Manager: test-built-bundled-channel-entry-smoke.mjs
// Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

import java.io.IOException;
import java.net.URISyntaxException;
import java.nio.charset.StandardCharsets;
import java.nio.file.DirectoryStream;
import java.nio.file.Files;
import java.nio.file.LinkOption;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

public final class TestBuiltBundledChannelEntrySmoke {
    private static final String NODE_SMOKE_SCRIPT = """
        import assert from "node:assert/strict";
        import { pathToFileURL } from "node:url";

        const [absolutePath, id, kind] = process.argv.slice(1);
        const entry = (await import(pathToFileURL(absolutePath).href)).default;

        function assertSecretContractShape(secrets, context) {
          assert.ok(secrets && typeof secrets === "object", `${context}: missing secrets contract`);
          assert.equal(
            typeof secrets.collectRuntimeConfigAssignments,
            "function",
            `${context}: collectRuntimeConfigAssignments must be a function`,
          );
          assert.ok(
            Array.isArray(secrets.secretTargetRegistryEntries),
            `${context}: secretTargetRegistryEntries must be an array`,
          );
        }

        if (kind === "channel") {
          assert.equal(entry.kind, "bundled-channel-entry", `${id} channel entry kind mismatch`);
          assert.equal(
            typeof entry.loadChannelPlugin,
            "function",
            `${id} channel entry missing loadChannelPlugin`,
          );
          const plugin = entry.loadChannelPlugin();
          assert.equal(plugin?.id, id, `${id} channel plugin failed to load`);
          if (entry.loadChannelSecrets) {
            assertSecretContractShape(
              entry.loadChannelSecrets(),
              `${id} channel entry packaged secrets`,
            );
          }
        } else if (entry?.kind === "bundled-channel-setup-entry") {
          assert.equal(
            entry.kind,
            "bundled-channel-setup-entry",
            `${id} setup entry kind mismatch`,
          );
          assert.equal(
            typeof entry.loadSetupPlugin,
            "function",
            `${id} setup entry missing loadSetupPlugin`,
          );
          const plugin = entry.loadSetupPlugin();
          assert.equal(plugin?.id, id, `${id} setup plugin failed to load`);
          if (entry.loadSetupSecrets) {
            assertSecretContractShape(
              entry.loadSetupSecrets(),
              `${id} setup entry packaged secrets`,
            );
          }
        } else {
          process.exitCode = 2;
        }
        """;

    private record EntryFile(String id, String kind, Path path) {}

    public static void main(String[] args) throws Exception {
        Map<String, String> environment = System.getenv();
        String packageRootArgument = environment.get("OPENCLAW_BUNDLED_CHANNEL_SMOKE_ROOT");

        for (int index = 0; index < args.length; index++) {
            String arg = args[index];
            if ("--package-root".equals(arg)) {
                if (index + 1 >= args.length) {
                    throw new IllegalArgumentException("unknown argument: " + arg);
                }
                packageRootArgument = args[++index];
            } else if (arg.startsWith("--package-root=")) {
                packageRootArgument = arg.substring("--package-root=".length());
            } else {
                throw new IllegalArgumentException("unknown argument: " + arg);
            }
        }

        Path packageRoot;
        if (packageRootArgument != null) {
            packageRoot = Paths.get(packageRootArgument).toAbsolutePath().normalize();
        } else {
            packageRoot = defaultPackageRoot();
        }

        Path distExtensionsRoot = packageRoot.resolve("dist").resolve("extensions");
        List<EntryFile> entryFiles = collectBundledChannelEntryFiles(distExtensionsRoot);

        int channelCount = 0;
        int setupCount = 0;
        int legacySetupCount = 0;

        for (EntryFile entryFile : entryFiles) {
            if ("channel".equals(entryFile.kind())) {
                assertEntryFileExists(entryFile);
                runNodeSmoke(entryFile);
                channelCount++;
            } else if (smokeSetupEntry(entryFile)) {
                setupCount++;
            } else {
                legacySetupCount++;
            }
        }

        if (channelCount <= 0) {
            throw new AssertionError("no bundled channel entries found");
        }

        System.out.printf(
            "[build-smoke] bundled channel entry smoke passed packageRoot=%s channel=%d setup=%d legacySetup=%d%n",
            packageRoot,
            channelCount,
            setupCount,
            legacySetupCount
        );
    }

    private static Path defaultPackageRoot() throws URISyntaxException {
        Path location = Paths.get(
            TestBuiltBundledChannelEntrySmoke.class.getProtectionDomain()
                .getCodeSource().getLocation().toURI()
        ).toAbsolutePath().normalize();

        Path containingDirectory = Files.isDirectory(location) ? location : location.getParent();
        if (containingDirectory == null || containingDirectory.getParent() == null) {
            return Paths.get("").toAbsolutePath().normalize();
        }
        return containingDirectory.getParent().toAbsolutePath().normalize();
    }

    private static List<EntryFile> collectBundledChannelEntryFiles(Path distExtensionsRoot)
        throws IOException {
        List<EntryFile> files = new ArrayList<>();

        if (!Files.isDirectory(distExtensionsRoot)) {
            return files;
        }

        try (DirectoryStream<Path> directories = Files.newDirectoryStream(distExtensionsRoot)) {
            for (Path extensionRoot : directories) {
                if (!Files.isDirectory(extensionRoot, LinkOption.NOFOLLOW_LINKS)) {
                    continue;
                }

                String extensionId = extensionRoot.getFileName().toString();
                Path packageJsonPath = extensionRoot.resolve("package.json");
                if (!Files.exists(packageJsonPath)) {
                    continue;
                }

                Object parsed = readJson(packageJsonPath);
                if (!(parsed instanceof Map<?, ?> packageJson)) {
                    continue;
                }

                Object openclawValue = packageJson.get("openclaw");
                if (!(openclawValue instanceof Map<?, ?> openclaw)
                    || !isTruthy(openclaw.get("channel"))) {
                    continue;
                }

                Object extensionsValue = openclaw.get("extensions");
                List<?> extensionEntries;
                if (extensionsValue instanceof List<?> list && !list.isEmpty()) {
                    extensionEntries = list;
                } else {
                    extensionEntries = List.of("./index.ts");
                }

                for (Object entry : extensionEntries) {
                    if (!(entry instanceof String stringEntry) || stringEntry.trim().isEmpty()) {
                        continue;
                    }
                    files.add(new EntryFile(
                        extensionId,
                        "channel",
                        joinPath(extensionRoot, extensionEntryToDistFilename(stringEntry))
                    ));
                }

                Object setupEntry = openclaw.get("setupEntry");
                if (setupEntry instanceof String stringSetupEntry
                    && !stringSetupEntry.trim().isEmpty()) {
                    files.add(new EntryFile(
                        extensionId,
                        "setup",
                        joinPath(extensionRoot, extensionEntryToDistFilename(stringSetupEntry))
                    ));
                }

                Path channelEntryPath = extensionRoot.resolve("channel-entry.js");
                if (Files.exists(channelEntryPath)) {
                    files.add(new EntryFile(extensionId, "channel", channelEntryPath));
                }
            }
        }

        files.sort(Comparator.comparing(
            entry -> entry.id() + ":" + entry.kind() + ":" + entry.path()
        ));
        return files;
    }

    private static Object readJson(Path pathname) throws IOException {
        String contents = Files.readString(pathname, StandardCharsets.UTF_8);
        return new JsonParser(contents).parse();
    }

    private static String extensionEntryToDistFilename(String entry) {
        String result = entry.replaceFirst("^\\./", "");
        return result.replaceFirst("\\.[^.]+$", ".js");
    }

    private static Path joinPath(Path root, String child) {
        return Paths.get(root.toString() + java.io.File.separator + child).normalize();
    }

    private static boolean isTruthy(Object value) {
        if (value == null || Boolean.FALSE.equals(value)) {
            return false;
        }
        if (value instanceof Number number) {
            return number.doubleValue() != 0.0 && !Double.isNaN(number.doubleValue());
        }
        if (value instanceof String string) {
            return !string.isEmpty();
        }
        return true;
    }

    private static void assertEntryFileExists(EntryFile entry) {
        if (!Files.exists(entry.path())) {
            throw new AssertionError(
                entry.id() + " " + entry.kind()
                    + " entry missing from packed dist: " + entry.path()
            );
        }
    }

    private static boolean smokeSetupEntry(EntryFile entry) throws Exception {
        assertEntryFileExists(entry);
        return runNodeSmoke(entry);
    }

    private static boolean runNodeSmoke(EntryFile entry) throws Exception {
        ProcessBuilder processBuilder = new ProcessBuilder(
            "node",
            "--input-type=module",
            "-e",
            NODE_SMOKE_SCRIPT,
            entry.path().toString(),
            entry.id(),
            entry.kind()
        );
        Map<String, String> childEnvironment = processBuilder.environment();
        childEnvironment.putIfAbsent("OPENCLAW_DISABLE_BUNDLED_ENTRY_SOURCE_FALLBACK", "1");
        processBuilder.inheritIO();

        int exitCode = processBuilder.start().waitFor();
        if (exitCode == 2 && "setup".equals(entry.kind())) {
            return false;
        }
        if (exitCode != 0) {
            throw new IllegalStateException(
                "Node smoke check failed for " + entry.id() + " " + entry.kind()
                    + " entry with exit code " + exitCode
            );
        }
        return true;
    }

    private static final class JsonParser {
        private final String input;
        private int position;

        private JsonParser(String input) {
            this.input = input;
        }

        private Object parse() {
            Object value = parseValue();
            skipWhitespace();
            if (position != input.length()) {
                throw error("Unexpected trailing data");
            }
            return value;
        }

        private Object parseValue() {
            skipWhitespace();
            if (position >= input.length()) {
                throw error("Unexpected end of input");
            }

            return switch (input.charAt(position)) {
                case '{' -> parseObject();
                case '[' -> parseArray();
                case '"' -> parseString();
                case 't' -> parseLiteral("true", Boolean.TRUE);
                case 'f' -> parseLiteral("false", Boolean.FALSE);
                case 'n' -> parseLiteral("null", null);
                default -> parseNumber();
            };
        }

        private Map<String, Object> parseObject() {
            position++;
            skipWhitespace();
            Map<String, Object> object = new HashMap<>();
            if (consume('}')) {
                return object;
            }

            while (true) {
                skipWhitespace();
                if (position >= input.length() || input.charAt(position) != '"') {
                    throw error("Expected an object key");
                }
                String key = parseString();
                skipWhitespace();
                expect(':');
                object.put(key, parseValue());
                skipWhitespace();
                if (consume('}')) {
                    return object;
                }
                expect(',');
            }
        }

        private List<Object> parseArray() {
            position++;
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

        private String parseString() {
            expect('"');
            StringBuilder result = new StringBuilder();
            while (position < input.length()) {
                char current = input.charAt(position++);
                if (current == '"') {
                    return result.toString();
                }
                if (current != '\\') {
                    if (current < 0x20) {
                        throw error("Invalid control character in string");
                    }
                    result.append(current);
                    continue;
                }
                if (position >= input.length()) {
                    throw error("Unterminated escape sequence");
                }

                char escaped = input.charAt(position++);
                switch (escaped) {
                    case '"', '\\', '/' -> result.append(escaped);
                    case 'b' -> result.append('\b');
                    case 'f' -> result.append('\f');
                    case 'n' -> result.append('\n');
                    case 'r' -> result.append('\r');
                    case 't' -> result.append('\t');
                    case 'u' -> result.append(parseUnicodeEscape());
                    default -> throw error("Invalid escape sequence");
                }
            }
            throw error("Unterminated string");
        }

        private char parseUnicodeEscape() {
            if (position + 4 > input.length()) {
                throw error("Incomplete Unicode escape");
            }
            int value = 0;
            for (int i = 0; i < 4; i++) {
                int digit = Character.digit(input.charAt(position++), 16);
                if (digit < 0) {
                    throw error("Invalid Unicode escape");
                }
                value = (value << 4) | digit;
            }
            return (char) value;
        }

        private Object parseNumber() {
            int start = position;
            if (consume('-') && position >= input.length()) {
                throw error("Invalid number");
            }

            if (consume('0')) {
                if (position < input.length() && Character.isDigit(input.charAt(position))) {
                    throw error("Leading zero in number");
                }
            } else {
                requireDigits();
            }

            if (consume('.')) {
                requireDigits();
            }

            if (consume('e') || consume('E')) {
                if (!consume('+')) {
                    consume('-');
                }
                requireDigits();
            }

            try {
                return Double.parseDouble(input.substring(start, position));
            } catch (NumberFormatException exception) {
                throw error("Invalid number");
            }
        }

        private Object parseLiteral(String literal, Object value) {
            if (!input.startsWith(literal, position)) {
                throw error("Invalid value");
            }
            position += literal.length();
            return value;
        }

        private void requireDigits() {
            int start = position;
            while (position < input.length() && Character.isDigit(input.charAt(position))) {
                position++;
            }
            if (position == start) {
                throw error("Expected a digit");
            }
        }

        private void skipWhitespace() {
            while (position < input.length()) {
                char current = input.charAt(position);
                if (current == ' ' || current == '\t' || current == '\n' || current == '\r') {
                    position++;
                } else {
                    break;
                }
            }
        }

        private boolean consume(char expected) {
            if (position < input.length() && input.charAt(position) == expected) {
                position++;
                return true;
            }
            return false;
        }

        private void expect(char expected) {
            if (!consume(expected)) {
                throw error("Expected '" + expected + "'");
            }
        }

        private IllegalArgumentException error(String message) {
            return new IllegalArgumentException(message + " at position " + position);
        }
    }
}
