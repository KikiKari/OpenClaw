// abstraction-provenance: {"artifact_sha256": "82671b18964626c1908788566268bfbf100b501091eed9be4d44ee776a55497d", "source_sha256": "2ca708f3e5a694b78eb83d1e37cf5eefe3e601ebec3e31d771a7ebd4246aa33c", "target_language": "java"}
// ios-beta-prepare.sh — portiert nach java
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/ios-beta-prepare.sh
// Erzeugt: 2026-12-04 durch ABSTRACTIONS_MANAGER.py

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.net.URISyntaxException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.nio.file.StandardCopyOption;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

public final class IosBetaPrepare {
    private static final String USAGE = String.join("\n",
            "Usage:",
            "  OPENCLAW_PUSH_RELAY_BASE_URL=https://relay.example.com \\",
            "    scripts/ios-beta-prepare.sh --build-number 7 [--team-id TEAMID]",
            "",
            "Prepares local beta-release inputs without touching local signing overrides:",
            "- reads apps/ios/version.json and writes apps/ios/build/Version.xcconfig",
            "- writes apps/ios/build/BetaRelease.xcconfig with canonical bundle IDs",
            "- configures the beta build for relay-backed APNs registration",
            "- regenerates apps/ios/OpenClaw.xcodeproj via xcodegen",
            "");

    private static final Pattern RELAY_URL = Pattern.compile(
            "^https://[A-Za-z0-9.-]+(:([0-9]{1,5}))?(/[A-Za-z0-9._~!&*+,;:@%/-]*)?$");

    private static final class ExitException extends Exception {
        final int status;

        ExitException(int status) {
            this.status = status;
        }
    }

    public static void main(String[] args) {
        try {
            run(args);
        } catch (ExitException e) {
            System.exit(e.status);
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            System.err.println("Operation interrupted.");
            System.exit(1);
        } catch (IOException e) {
            System.err.println(e.getMessage());
            System.exit(1);
        }
    }

    private static void run(String[] args) throws IOException, InterruptedException, ExitException {
        Path rootDir = findRootDirectory();
        Path iosDir = rootDir.resolve("apps/ios");
        Path buildDir = iosDir.resolve("build");
        Path betaXcconfig = buildDir.resolve("BetaRelease.xcconfig");
        Path teamHelper = rootDir.resolve("scripts/ios-team-id.sh");
        Path versionHelper = rootDir.resolve("scripts/ios-write-version-xcconfig.sh");
        Path iosVersionHelper = rootDir.resolve("scripts/ios-version.ts");
        Path versionSyncHelper = rootDir.resolve("scripts/ios-sync-versioning.ts");

        Map<String, String> env = System.getenv();
        String buildNumber = "";
        String teamId = env.getOrDefault("IOS_DEVELOPMENT_TEAM", "");
        String relayBaseUrl = env.getOrDefault(
                "OPENCLAW_PUSH_RELAY_BASE_URL",
                env.getOrDefault("IOS_PUSH_RELAY_BASE_URL", ""));

        for (int i = 0; i < args.length; i++) {
            switch (args[i]) {
                case "--":
                    break;
                case "--build-number":
                    if (i + 1 >= args.length) {
                        System.exit(1);
                    }
                    buildNumber = args[++i];
                    break;
                case "--team-id":
                    if (i + 1 >= args.length) {
                        System.exit(1);
                    }
                    teamId = args[++i];
                    break;
                case "-h":
                case "--help":
                    System.out.print(USAGE);
                    return;
                default:
                    System.err.println("Unknown argument: " + args[i]);
                    System.err.print(USAGE);
                    throw new ExitException(1);
            }
        }

        if (buildNumber.isEmpty()) {
            System.err.println("Missing required --build-number.");
            System.err.print(USAGE);
            throw new ExitException(1);
        }

        if (teamId.isEmpty()) {
            teamId = runCaptured(
                    List.of("bash", teamHelper.toString()),
                    rootDir,
                    Map.of("IOS_ALLOW_KEYCHAIN_TEAM_FALLBACK", "1"));
        }

        if (teamId.isEmpty()) {
            System.err.println("Could not resolve Apple Team ID. Set IOS_DEVELOPMENT_TEAM or sign into Xcode.");
            throw new ExitException(1);
        }

        if (relayBaseUrl.isEmpty()) {
            System.err.println("Missing OPENCLAW_PUSH_RELAY_BASE_URL (or IOS_PUSH_RELAY_BASE_URL) for beta relay registration.");
            throw new ExitException(1);
        }

        validateRelayBaseUrl(relayBaseUrl);
        String relayBaseUrlXcconfig = relayBaseUrl.replace(
                "//", "$(OPENCLAW_URL_SLASH)$(OPENCLAW_URL_SLASH)");

        prepareBuildDirectory(buildDir);

        runInherited(
                List.of("node", "--import", "tsx", versionSyncHelper.toString(), "--check"),
                rootDir,
                Map.of());

        String iosVersion = runCaptured(
                List.of("node", "--import", "tsx", iosVersionHelper.toString(), "--field", "canonicalVersion"),
                rootDir,
                Map.of());

        if (iosVersion.isEmpty()) {
            System.err.println("Unable to resolve iOS version from " + iosDir.resolve("version.json") + ".");
            throw new ExitException(1);
        }

        runInherited(
                List.of("bash", versionHelper.toString(), "--build-number", buildNumber),
                rootDir,
                Map.of());

        String generated = String.join("\n",
                "// Auto-generated by scripts/ios-beta-prepare.sh.",
                "// Local beta-release override; do not commit.",
                "OPENCLAW_CODE_SIGN_STYLE = Automatic",
                "OPENCLAW_DEVELOPMENT_TEAM = " + teamId,
                "OPENCLAW_IOS_SELECTED_TEAM = " + teamId,
                "OPENCLAW_APP_BUNDLE_ID = ai.openclaw.client",
                "OPENCLAW_SHARE_BUNDLE_ID = ai.openclaw.client.share",
                "OPENCLAW_ACTIVITY_WIDGET_BUNDLE_ID = ai.openclaw.client.activitywidget",
                "OPENCLAW_WATCH_APP_BUNDLE_ID = ai.openclaw.client.watchkitapp",
                "OPENCLAW_WATCH_EXTENSION_BUNDLE_ID = ai.openclaw.client.watchkitapp.extension",
                "OPENCLAW_APP_PROFILE =",
                "OPENCLAW_SHARE_PROFILE =",
                "OPENCLAW_PUSH_TRANSPORT = relay",
                "OPENCLAW_PUSH_DISTRIBUTION = official",
                "OPENCLAW_URL_SLASH = /",
                "OPENCLAW_PUSH_RELAY_BASE_URL = " + relayBaseUrlXcconfig,
                "OPENCLAW_PUSH_APNS_ENVIRONMENT = production",
                "");

        writeGeneratedFile(betaXcconfig, generated);

        runInherited(
                List.of("xcodegen", "generate"),
                iosDir,
                Map.of());

        System.out.println("Prepared iOS beta release: version=" + iosVersion
                + " build=" + buildNumber + " team=" + teamId);
        System.out.println("XCODE_XCCONFIG_FILE=" + betaXcconfig);
    }

    private static void validateRelayBaseUrl(String value) throws ExitException {
        if (value.matches("(?s).*\\s.*")) {
            System.err.println("Invalid OPENCLAW_PUSH_RELAY_BASE_URL: whitespace is not allowed.");
            throw new ExitException(1);
        }

        if (value.indexOf('$') >= 0 || value.indexOf('(') >= 0
                || value.indexOf(')') >= 0 || value.indexOf('=') >= 0) {
            System.err.println("Invalid OPENCLAW_PUSH_RELAY_BASE_URL: contains forbidden xcconfig characters.");
            throw new ExitException(1);
        }

        Matcher matcher = RELAY_URL.matcher(value);
        if (!matcher.matches()) {
            System.err.println("Invalid OPENCLAW_PUSH_RELAY_BASE_URL: expected https://host[:port][/path].");
            throw new ExitException(1);
        }

        String port = matcher.group(2);
        if (port != null && Integer.parseInt(port) > 65535) {
            System.err.println("Invalid OPENCLAW_PUSH_RELAY_BASE_URL: port must be between 1 and 65535.");
            throw new ExitException(1);
        }
    }

    private static void prepareBuildDirectory(Path buildDir) throws IOException, ExitException {
        if (Files.isSymbolicLink(buildDir)) {
            System.err.println("Refusing to use symlinked build directory: " + buildDir);
            throw new ExitException(1);
        }
        Files.createDirectories(buildDir);
    }

    private static void writeGeneratedFile(Path outputPath, String contents)
            throws IOException, ExitException {
        if (Files.isSymbolicLink(outputPath)) {
            System.err.println("Refusing to overwrite symlinked file: " + outputPath);
            throw new ExitException(1);
        }

        Path parent = outputPath.getParent();
        String fileName = outputPath.getFileName().toString();
        Path temporary = Files.createTempFile(parent, fileName + ".", "");
        boolean moved = false;
        try {
            Files.writeString(temporary, contents, StandardCharsets.UTF_8);
            try {
                Files.move(temporary, outputPath,
                        StandardCopyOption.REPLACE_EXISTING,
                        StandardCopyOption.ATOMIC_MOVE);
            } catch (IOException e) {
                Files.move(temporary, outputPath, StandardCopyOption.REPLACE_EXISTING);
            }
            moved = true;
        } finally {
            if (!moved) {
                Files.deleteIfExists(temporary);
            }
        }
    }

    private static void runInherited(List<String> command, Path directory, Map<String, String> extraEnv)
            throws IOException, InterruptedException, ExitException {
        ProcessBuilder builder = new ProcessBuilder(command);
        builder.directory(directory.toFile());
        builder.inheritIO();
        builder.environment().putAll(extraEnv);
        int status = builder.start().waitFor();
        if (status != 0) {
            throw new ExitException(status);
        }
    }

    private static String runCaptured(List<String> command, Path directory, Map<String, String> extraEnv)
            throws IOException, InterruptedException, ExitException {
        ProcessBuilder builder = new ProcessBuilder(command);
        builder.directory(directory.toFile());
        builder.redirectError(ProcessBuilder.Redirect.INHERIT);
        builder.environment().putAll(extraEnv);

        Process process = builder.start();
        byte[] output;
        try (InputStream input = process.getInputStream();
             ByteArrayOutputStream buffer = new ByteArrayOutputStream()) {
            input.transferTo(buffer);
            output = buffer.toByteArray();
        }

        int status = process.waitFor();
        if (status != 0) {
            throw new ExitException(status);
        }

        String result = new String(output, StandardCharsets.UTF_8);
        int end = result.length();
        while (end > 0 && result.charAt(end - 1) == '\n') {
            end--;
        }
        return result.substring(0, end);
    }

    private static Path findRootDirectory() throws IOException {
        List<Path> candidates = new ArrayList<>();

        try {
            Path location = Paths.get(IosBetaPrepare.class.getProtectionDomain()
                    .getCodeSource().getLocation().toURI()).toAbsolutePath();
            if (!Files.isDirectory(location)) {
                location = location.getParent();
            }
            if (location != null) {
                candidates.add(location);
            }
        } catch (URISyntaxException | NullPointerException ignored) {
            // Fall back to the current working directory.
        }

        candidates.add(Paths.get("").toAbsolutePath());

        for (Path candidate : candidates) {
            for (Path current = candidate; current != null; current = current.getParent()) {
                if (Files.isRegularFile(current.resolve("scripts/ios-team-id.sh"))) {
                    return current;
                }
            }
        }

        return Paths.get("").toAbsolutePath();
    }
}
