// abstraction-provenance: {"artifact_sha256": "19fe747f0c295d1496d56cfaa90e2af200c131d1a17eb87b2be6dfb350658f58", "source_sha256": "3c82de39b963e31592918456342c499f4e6477d2ee7404f215a5685c6d02674c", "target_language": "java"}
// ios-asc-keychain-setup.sh — portiert nach java
// Quelle: shell, Manager: ios-asc-keychain-setup.sh
// Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

import java.io.IOException;
import java.net.URISyntaxException;
import java.nio.charset.StandardCharsets;
import java.nio.file.AtomicMoveNotSupportedException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardCopyOption;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

public final class IosAscKeychainSetup {
    private static final String DEFAULT_SERVICE = "openclaw-asc-key";

    private IosAscKeychainSetup() {
    }

    private static void usage() {
        System.out.println("""
                Usage:
                  scripts/ios-asc-keychain-setup.sh --key-path /path/to/AuthKey_XXXXXX.p8 --issuer-id <issuer-uuid> [options]

                Required:
                  --key-path <path>      Path to App Store Connect API key (.p8)
                  --issuer-id <uuid>     App Store Connect issuer ID

                Optional:
                  --key-id <id>          API key ID (auto-detected from AuthKey_<id>.p8 if omitted)
                  --service <name>       Keychain service name (default: openclaw-asc-key)
                  --account <name>       Keychain account name (default: $USER or $LOGNAME)
                  --write-env            Upsert non-secret env vars into apps/ios/fastlane/.env
                  --env-file <path>      Override env file path used with --write-env
                  -h, --help             Show this help

                Example:
                  scripts/ios-asc-keychain-setup.sh \\
                    --key-path "$HOME/keys/AuthKey_ABC1234567.p8" \\
                    --issuer-id "00000000-1111-2222-3333-444444444444" \\
                    --write-env
                """);
    }

    public static void main(String[] args) {
        Map<String, String> environment = System.getenv();

        String keyPathValue = "";
        String keyId = "";
        String issuerId = "";
        String service = DEFAULT_SERVICE;
        String account = environment.getOrDefault("USER", environment.getOrDefault("LOGNAME", ""));
        boolean writeEnv = false;
        String envFileValue = "";

        for (int i = 0; i < args.length; ) {
            String argument = args[i];
            switch (argument) {
                case "--key-path":
                case "--key-id":
                case "--issuer-id":
                case "--service":
                case "--account":
                case "--env-file":
                    if (i + 1 >= args.length) {
                        System.err.println("Missing value for argument: " + argument);
                        usage();
                        System.exit(1);
                        return;
                    }
                    String value = args[i + 1];
                    switch (argument) {
                        case "--key-path" -> keyPathValue = value;
                        case "--key-id" -> keyId = value;
                        case "--issuer-id" -> issuerId = value;
                        case "--service" -> service = value;
                        case "--account" -> account = value;
                        case "--env-file" -> envFileValue = value;
                        default -> throw new IllegalStateException();
                    }
                    i += 2;
                    break;
                case "--write-env":
                    writeEnv = true;
                    i++;
                    break;
                case "-h":
                case "--help":
                    usage();
                    return;
                default:
                    System.err.println("Unknown argument: " + argument);
                    usage();
                    System.exit(1);
                    return;
            }
        }

        if (keyPathValue.isEmpty() || issuerId.isEmpty()) {
            System.err.println("Missing required arguments.");
            usage();
            System.exit(1);
            return;
        }

        Path keyPath = Path.of(keyPathValue);
        if (!Files.isRegularFile(keyPath)) {
            System.err.println("Key file not found: " + keyPathValue);
            System.exit(1);
            return;
        }

        if (keyId.isEmpty()) {
            String filename = keyPath.getFileName().toString();
            Matcher matcher = Pattern.compile("^AuthKey_([A-Za-z0-9]+)\\.p8$").matcher(filename);
            if (matcher.matches()) {
                keyId = matcher.group(1);
            } else {
                System.err.println("Could not infer --key-id from filename '" + filename
                        + "'. Pass --key-id explicitly.");
                System.exit(1);
                return;
            }
        }

        if (account.isEmpty()) {
            System.err.println("Could not determine Keychain account. Pass --account explicitly.");
            System.exit(1);
            return;
        }

        final String keyContent;
        try {
            keyContent = stripTrailingNewlines(Files.readString(keyPath, StandardCharsets.UTF_8));
        } catch (IOException e) {
            System.err.println("Could not read key file: " + keyPathValue);
            System.exit(1);
            return;
        }

        if (keyContent.isEmpty()) {
            System.err.println("Key file is empty: " + keyPathValue);
            System.exit(1);
            return;
        }

        int securityExitCode;
        try {
            Process process = new ProcessBuilder(
                    "security",
                    "add-generic-password",
                    "-a", account,
                    "-s", service,
                    "-w", keyContent,
                    "-U")
                    .redirectOutput(ProcessBuilder.Redirect.DISCARD)
                    .inheritIO()
                    .start();
            securityExitCode = process.waitFor();
        } catch (IOException e) {
            System.err.println("Could not run macOS Keychain security command: " + e.getMessage());
            System.exit(1);
            return;
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            System.err.println("Interrupted while storing the key in macOS Keychain.");
            System.exit(1);
            return;
        }

        if (securityExitCode != 0) {
            System.exit(securityExitCode);
            return;
        }

        System.out.println("Stored ASC API private key in macOS Keychain (service='" + service
                + "', account='" + account + "').");
        System.out.println();
        System.out.println("Export these vars for Fastlane:");
        System.out.println("ASC_KEY_ID=" + keyId);
        System.out.println("ASC_ISSUER_ID=" + issuerId);
        System.out.println("ASC_KEYCHAIN_SERVICE=" + service);
        System.out.println("ASC_KEYCHAIN_ACCOUNT=" + account);

        if (writeEnv) {
            Path envFile = envFileValue.isEmpty()
                    ? defaultEnvFile()
                    : Path.of(envFileValue);

            try {
                Path parent = envFile.toAbsolutePath().getParent();
                if (parent != null) {
                    Files.createDirectories(parent);
                }
                if (!Files.exists(envFile)) {
                    Files.createFile(envFile);
                }

                upsertEnvLine(envFile, "ASC_KEY_ID", keyId);
                upsertEnvLine(envFile, "ASC_ISSUER_ID", issuerId);
                upsertEnvLine(envFile, "ASC_KEYCHAIN_SERVICE", service);
                upsertEnvLine(envFile, "ASC_KEYCHAIN_ACCOUNT", account);
                // Remove file/path based keys so Keychain is used by default.
                deleteEnvLine(envFile, "ASC_KEY_PATH");
                deleteEnvLine(envFile, "ASC_KEY_CONTENT");
                deleteEnvLine(envFile, "APP_STORE_CONNECT_API_KEY_PATH");

                System.out.println();
                System.out.println("Updated env file: " + envFile);
            } catch (IOException e) {
                System.err.println("Could not update env file: " + e.getMessage());
                System.exit(1);
            }
        }
    }

    private static String stripTrailingNewlines(String value) {
        int end = value.length();
        while (end > 0 && value.charAt(end - 1) == '\n') {
            end--;
        }
        return value.substring(0, end);
    }

    private static Path defaultEnvFile() {
        Path root = findRepositoryRoot();
        return root.resolve("apps").resolve("ios").resolve("fastlane").resolve(".env");
    }

    private static Path findRepositoryRoot() {
        Path workingDirectory = Path.of("").toAbsolutePath().normalize();
        Path codeLocation = workingDirectory;

        try {
            Path location = Path.of(IosAscKeychainSetup.class.getProtectionDomain()
                    .getCodeSource().getLocation().toURI()).toAbsolutePath().normalize();
            codeLocation = Files.isDirectory(location) ? location : location.getParent();
            if (codeLocation == null) {
                codeLocation = workingDirectory;
            }
        } catch (URISyntaxException | RuntimeException ignored) {
            codeLocation = workingDirectory;
        }

        for (Path candidate = codeLocation; candidate != null; candidate = candidate.getParent()) {
            if (Files.isDirectory(candidate.resolve("apps").resolve("ios").resolve("fastlane"))) {
                return candidate;
            }
        }

        if (codeLocation.getFileName() != null
                && codeLocation.getFileName().toString().equals("scripts")
                && codeLocation.getParent() != null) {
            return codeLocation.getParent();
        }

        for (Path candidate = workingDirectory; candidate != null; candidate = candidate.getParent()) {
            if (Files.isDirectory(candidate.resolve("apps").resolve("ios").resolve("fastlane"))) {
                return candidate;
            }
        }

        return workingDirectory;
    }

    private static void upsertEnvLine(Path file, String key, String value) throws IOException {
        List<String> lines = Files.exists(file)
                ? Files.readAllLines(file, StandardCharsets.UTF_8)
                : new ArrayList<>();
        String prefix = key + "=";
        boolean updated = false;
        List<String> result = new ArrayList<>(lines.size() + 1);

        for (String line : lines) {
            if (line.startsWith(prefix)) {
                result.add(prefix + value);
                updated = true;
            } else {
                result.add(line);
            }
        }
        if (!updated) {
            result.add(prefix + value);
        }
        writeLinesViaTempFile(file, result);
    }

    private static void deleteEnvLine(Path file, String key) throws IOException {
        if (!Files.exists(file)) {
            return;
        }

        String prefix = key + "=";
        List<String> result = new ArrayList<>();
        for (String line : Files.readAllLines(file, StandardCharsets.UTF_8)) {
            if (!line.startsWith(prefix)) {
                result.add(line);
            }
        }
        writeLinesViaTempFile(file, result);
    }

    private static void writeLinesViaTempFile(Path file, List<String> lines) throws IOException {
        Path temporary = Files.createTempFile("ios-asc-keychain-setup-", ".tmp");
        try {
            String content = lines.isEmpty() ? "" : String.join("\n", lines) + "\n";
            Files.writeString(temporary, content, StandardCharsets.UTF_8);
            try {
                Files.move(temporary, file, StandardCopyOption.REPLACE_EXISTING);
            } catch (AtomicMoveNotSupportedException e) {
                Files.move(temporary, file, StandardCopyOption.REPLACE_EXISTING);
            }
        } finally {
            Files.deleteIfExists(temporary);
        }
    }
}
