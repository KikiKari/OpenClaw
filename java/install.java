// abstraction-provenance: {"artifact_sha256": "12cc85b5c9d976f1735ed3159d6cb40f7473e95a9ce3ae495ef4a08353cbf169", "source_sha256": "4a2907e2ea521dc1e81ebd6e57ee9ab2269d633101a5fe398c3b55dfc0d99040", "target_language": "java"}
// install.ps1 — portiert nach java
// Quelle: powershell, Manager: install.ps1
// Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

import java.io.BufferedReader;
import java.io.IOException;
import java.io.InputStreamReader;
import java.nio.charset.Charset;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Collections;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

public class Installer {
    private static final String ACCENT = "\u001B[38;2;255;77;77m";
    private static final String SUCCESS = "\u001B[38;2;0;229;204m";
    private static final String WARN = "\u001B[38;2;255;176;32m";
    private static final String ERROR = "\u001B[38;2;230;57;70m";
    private static final String MUTED = "\u001B[38;2;90;100;128m";
    private static final String NC = "\u001B[0m";

    private final boolean windows = System.getProperty("os.name", "").toLowerCase(Locale.ROOT).contains("win");
    private final String installMethod;
    private final String tag;
    private final String gitDir;
    private final boolean noOnboard;
    private final boolean noGitUpdate;
    private final boolean dryRun;
    private String extraPath = "";

    private Installer(Options options) {
        this.installMethod = options.installMethod;
        this.tag = options.tag;
        this.gitDir = options.gitDir;
        this.noOnboard = options.noOnboard;
        this.noGitUpdate = options.noGitUpdate;
        this.dryRun = options.dryRun;
    }

    public static void main(String[] args) {
        Options options;
        try {
            options = Options.parse(args);
        } catch (IllegalArgumentException e) {
            System.err.println(e.getMessage());
            System.exit(2);
            return;
        }

        new Installer(options).main();
    }

    private void main() {
        writeBanner();

        writeHost("Windows detected", "success");

        // Check and handle execution policy FIRST, before any npm calls.
        if (!ensureExecutionPolicy()) {
            writeHost("", "info");
            writeHost("Installation cannot continue due to execution policy restrictions", "error");
            System.exit(1);
            return;
        }

        if (!ensureNode()) {
            System.exit(1);
            return;
        }

        if ("git".equals(installMethod)) {
            if (!ensureGit()) {
                System.exit(1);
                return;
            }

            if (dryRun) {
                writeHost("[DRY RUN] Would install OpenClaw from git to " + gitDir, "info");
            } else {
                installOpenClawGit(gitDir, !noGitUpdate);
            }
        } else {
            // npm method
            if (!ensureGit()) {
                writeHost("Git is required for npm installs. Please install Git and try again.", "warn");
            }

            if (dryRun) {
                writeHost("[DRY RUN] Would install OpenClaw via npm (" + resolvePackageInstallSpec(tag) + ")", "info");
            } else if (!installOpenClawNpm(tag)) {
                System.exit(1);
                return;
            }
        }

        try {
            String npmPrefix = run(Arrays.asList("npm", "config", "get", "prefix"), false, false).output.trim();
            if (!npmPrefix.isEmpty()) {
                addToPath(npmPrefix);
            }
        } catch (Exception ignored) {
        }

        if (!noOnboard && !dryRun) {
            writeHost("", "info");
            writeHost("Run 'openclaw onboard' to complete setup", "info");
        }

        writeHost("", "info");
        writeHost("🦞 OpenClaw installed successfully!", "success");
    }

    private void writeBanner() {
        writeHost("", "info");
        writeHost(ACCENT + "  🦞 OpenClaw Installer" + NC, "info");
        writeHost(MUTED + "  All your chats, one OpenClaw." + NC, "info");
        writeHost("", "info");
    }

    private void writeHost(String message, String level) {
        String formatted;
        switch (level) {
            case "success":
                formatted = SUCCESS + "✓" + NC + " " + message;
                break;
            case "warn":
                formatted = WARN + "!" + NC + " " + message;
                break;
            case "error":
                formatted = ERROR + "✗" + NC + " " + message;
                break;
            default:
                formatted = MUTED + "·" + NC + " " + message;
                break;
        }
        System.out.println(formatted);
    }

    private boolean ensureExecutionPolicy() {
        if (!windows) {
            return true;
        }

        String policy;
        try {
            policy = run(Arrays.asList(
                    "powershell.exe", "-NoProfile", "-Command", "Get-ExecutionPolicy"),
                    false, false).output.trim();
        } catch (Exception e) {
            return true;
        }

        if (!"Restricted".equalsIgnoreCase(policy) && !"AllSigned".equalsIgnoreCase(policy)) {
            return true;
        }

        writeHost("PowerShell execution policy is set to: " + policy, "warn");
        writeHost("This prevents scripts like npm.ps1 from running.", "warn");
        writeHost("", "info");

        try {
            Result result = run(Arrays.asList(
                    "powershell.exe", "-NoProfile", "-Command",
                    "Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope Process -ErrorAction Stop"),
                    false, false);
            if (result.exitCode == 0) {
                writeHost("Set execution policy to RemoteSigned for current process", "success");
                return true;
            }
        } catch (Exception ignored) {
        }

        writeHost("Could not automatically set execution policy", "error");
        writeHost("", "info");
        writeHost("To fix this, run:", "info");
        writeHost("  Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope Process", "info");
        writeHost("", "info");
        writeHost("Or run PowerShell as Administrator and execute:", "info");
        writeHost("  Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope LocalMachine", "info");
        return false;
    }

    private String getNodeVersion() {
        try {
            String version = run(Arrays.asList("node", "--version"), false, false).output.trim();
            if (!version.isEmpty()) {
                return version.replaceFirst("^v", "");
            }
        } catch (Exception ignored) {
        }
        return null;
    }

    private boolean ensureNode() {
        String nodeVersion = getNodeVersion();
        if (nodeVersion != null) {
            try {
                int major = Integer.parseInt(nodeVersion.split("\\.")[0]);
                if (major >= 22) {
                    writeHost("Node.js v" + nodeVersion + " found", "success");
                    return true;
                }
            } catch (NumberFormatException ignored) {
            }
            writeHost("Node.js v" + nodeVersion + " found, but need v22+", "warn");
        }
        return installNode();
    }

    private boolean installNode() {
        writeHost("Node.js not found", "info");
        writeHost("Installing Node.js...", "info");

        if (isCommandAvailable("winget")) {
            writeHost("  Using winget...", "info");
            try {
                run(Arrays.asList("winget", "install", "OpenJS.NodeJS.LTS",
                        "--accept-package-agreements", "--accept-source-agreements"), false, true);
                refreshPath();
                writeHost("  Node.js installed via winget", "success");
                return true;
            } catch (Exception e) {
                writeHost("  Winget install failed: " + e.getMessage(), "warn");
            }
        }

        if (isCommandAvailable("choco")) {
            writeHost("  Using chocolatey...", "info");
            try {
                run(Arrays.asList("choco", "install", "nodejs-lts", "-y"), false, true);
                refreshPath();
                writeHost("  Node.js installed via chocolatey", "success");
                return true;
            } catch (Exception e) {
                writeHost("  Chocolatey install failed: " + e.getMessage(), "warn");
            }
        }

        if (isCommandAvailable("scoop")) {
            writeHost("  Using scoop...", "info");
            try {
                run(Arrays.asList("scoop", "install", "nodejs-lts"), false, true);
                refreshPath();
                writeHost("  Node.js installed via scoop", "success");
                return true;
            } catch (Exception e) {
                writeHost("  Scoop install failed: " + e.getMessage(), "warn");
            }
        }

        writeHost("Could not install Node.js automatically", "error");
        writeHost("Please install Node.js 22+ manually from: https://nodejs.org", "info");
        return false;
    }

    private String getGitVersion() {
        try {
            String version = run(Arrays.asList("git", "--version"), false, false).output.trim();
            return version.isEmpty() ? null : version;
        } catch (Exception ignored) {
            return null;
        }
    }

    private boolean ensureGit() {
        String gitVersion = getGitVersion();
        if (gitVersion != null) {
            writeHost(gitVersion + " found", "success");
            return true;
        }
        return installGit();
    }

    private boolean installGit() {
        writeHost("Git not found", "info");

        if (isCommandAvailable("winget")) {
            writeHost("  Installing Git via winget...", "info");
            try {
                run(Arrays.asList("winget", "install", "Git.Git",
                        "--accept-package-agreements", "--accept-source-agreements"), false, true);
                refreshPath();
                writeHost("  Git installed", "success");
                return true;
            } catch (Exception e) {
                writeHost("  Winget install failed", "warn");
            }
        }

        writeHost("Please install Git for Windows from: https://git-scm.com", "error");
        return false;
    }

    private boolean installOpenClawNpm(String target) {
        String installSpec = resolvePackageInstallSpec(target);
        writeHost("Installing OpenClaw (" + installSpec + ")...", "info");

        try {
            run(Arrays.asList("npm", "install", "-g", installSpec, "--no-fund", "--no-audit"), true, false);
            writeHost("OpenClaw installed", "success");
            return true;
        } catch (Exception e) {
            writeHost("npm install failed: " + e.getMessage(), "error");
            return false;
        }
    }

    private boolean installOpenClawGit(String repoDir, boolean update) {
        writeHost("Installing OpenClaw from git...", "info");

        if (!Files.exists(Path.of(repoDir))) {
            writeHost("  Cloning repository...", "info");
            runIgnoringFailure(Arrays.asList("git", "clone",
                    "https://github.com/openclaw/openclaw.git", repoDir), true);
        } else if (update) {
            writeHost("  Updating repository...", "info");
            runIgnoringFailure(Arrays.asList("git", "-C", repoDir, "pull", "--rebase"), true);
        }

        if (!isCommandAvailable("pnpm")) {
            writeHost("  Installing pnpm...", "info");
            runIgnoringFailure(Arrays.asList("npm", "install", "-g", "pnpm"), true);
        }

        writeHost("  Installing dependencies...", "info");
        runIgnoringFailure(Arrays.asList("pnpm", "install", "--dir", repoDir), true);

        writeHost("  Building...", "info");
        runIgnoringFailure(Arrays.asList("pnpm", "--dir", repoDir, "build"), true);

        String userProfile = System.getenv("USERPROFILE");
        if (userProfile == null || userProfile.isEmpty()) {
            userProfile = System.getProperty("user.home", ".");
        }

        Path wrapperDir = Path.of(userProfile, ".local", "bin");
        try {
            Files.createDirectories(wrapperDir);
            String wrapper = "@echo off\r\n"
                    + "node \"%~dp0..\\openclaw\\dist\\entry.js\" %*\r\n";
            Files.write(wrapperDir.resolve("openclaw.cmd"), wrapper.getBytes(StandardCharsets.US_ASCII));
        } catch (IOException e) {
            writeHost("Could not create OpenClaw command wrapper: " + e.getMessage(), "error");
            return false;
        }

        writeHost("OpenClaw installed", "success");
        return true;
    }

    private void runIgnoringFailure(List<String> command, boolean showOutput) {
        try {
            run(command, showOutput, false);
        } catch (Exception ignored) {
        }
    }

    private boolean isExplicitPackageInstallSpec(String target) {
        if (target == null || target.trim().isEmpty()) {
            return false;
        }
        return target.contains("://")
                || target.contains("#")
                || Pattern.compile("^(file|github|git\\+ssh|git\\+https|git\\+http|git\\+file|npm):")
                .matcher(target).find();
    }

    private String resolvePackageInstallSpec(String target) {
        String trimmed = target == null ? "" : target.trim();
        if (trimmed.isEmpty()) {
            return "openclaw@latest";
        }
        if ("main".equals(trimmed.toLowerCase(Locale.ROOT))) {
            return "github:openclaw/openclaw#main";
        }
        if (isExplicitPackageInstallSpec(trimmed)) {
            return trimmed;
        }
        return "openclaw@" + trimmed;
    }

    private void addToPath(String path) {
        if (!windows) {
            return;
        }

        String currentPath = getUserPathFromRegistry();
        if (!currentPath.contains(path)) {
            String updatedPath = currentPath.isEmpty() ? path : currentPath + ";" + path;
            try {
                runDirect(Arrays.asList("reg.exe", "add", "HKCU\\Environment",
                        "/v", "Path", "/t", "REG_EXPAND_SZ", "/d", updatedPath, "/f"), false);
                writeHost("Added " + path + " to user PATH", "info");
            } catch (Exception ignored) {
            }
        }
    }

    private String getUserPathFromRegistry() {
        try {
            String output = runDirect(Arrays.asList("reg.exe", "query", "HKCU\\Environment", "/v", "Path"),
                    false).output;
            Matcher matcher = Pattern.compile("(?im)^\\s*Path\\s+REG_\\w+\\s+(.*)$").matcher(output);
            return matcher.find() ? matcher.group(1).trim() : "";
        } catch (Exception e) {
            return "";
        }
    }

    private void refreshPath() {
        if (!windows) {
            return;
        }
        try {
            String machinePath = runDirect(Arrays.asList("powershell.exe", "-NoProfile", "-Command",
                    "[Environment]::GetEnvironmentVariable('Path','Machine')"), false).output.trim();
            String userPath = runDirect(Arrays.asList("powershell.exe", "-NoProfile", "-Command",
                    "[Environment]::GetEnvironmentVariable('Path','User')"), false).output.trim();
            extraPath = machinePath + ";" + userPath;
        } catch (Exception ignored) {
        }
    }

    private boolean isCommandAvailable(String command) {
        String pathValue = System.getenv(windows ? "Path" : "PATH");
        if (pathValue == null) {
            pathValue = System.getenv("PATH");
        }
        if (pathValue == null) {
            return false;
        }

        String extensions = windows ? System.getenv("PATHEXT") : null;
        List<String> suffixes = new ArrayList<>();
        suffixes.add("");
        if (windows) {
            if (extensions == null || extensions.isEmpty()) {
                extensions = ".COM;.EXE;.BAT;.CMD";
            }
            for (String extension : extensions.split(";")) {
                suffixes.add(extension.toLowerCase(Locale.ROOT));
            }
        }

        for (String directory : pathValue.split(Pattern.quote(java.io.File.pathSeparator))) {
            if (directory.isEmpty()) {
                continue;
            }
            for (String suffix : suffixes) {
                Path candidate = Path.of(directory, command + suffix);
                if (Files.isRegularFile(candidate)) {
                    return true;
                }
            }
        }
        return false;
    }

    private Result run(List<String> command, boolean showOutput, boolean suppressOutput) throws IOException, InterruptedException {
        return runInternal(command, showOutput, suppressOutput, windows && needsShell(command.get(0)));
    }

    private Result runDirect(List<String> command, boolean showOutput) throws IOException, InterruptedException {
        return runInternal(command, showOutput, false, false);
    }

    private boolean needsShell(String executable) {
        String name = executable.toLowerCase(Locale.ROOT);
        return !name.endsWith(".exe") && !name.endsWith(".com");
    }

    private Result runInternal(List<String> command, boolean showOutput, boolean suppressOutput, boolean useShell)
            throws IOException, InterruptedException {
        List<String> actualCommand;
        if (useShell) {
            StringBuilder commandLine = new StringBuilder();
            for (String argument : command) {
                if (commandLine.length() > 0) {
                    commandLine.append(' ');
                }
                commandLine.append(quoteWindowsArgument(argument));
            }
            actualCommand = Arrays.asList("cmd.exe", "/d", "/s", "/c", "\"" + commandLine + "\"");
        } else {
            actualCommand = command;
        }

        ProcessBuilder builder = new ProcessBuilder(actualCommand);
        builder.redirectErrorStream(true);
        if (!extraPath.isEmpty()) {
            Map<String, String> environment = builder.environment();
            String key = windows ? "Path" : "PATH";
            String existing = environment.getOrDefault(key, environment.getOrDefault("PATH", ""));
            environment.put(key, extraPath + (existing.isEmpty() ? "" : ";" + existing));
        }

        Process process = builder.start();
        StringBuilder output = new StringBuilder();
        Charset charset = windows ? Charset.defaultCharset() : StandardCharsets.UTF_8;
        try (BufferedReader reader = new BufferedReader(new InputStreamReader(process.getInputStream(), charset))) {
            String line;
            while ((line = reader.readLine()) != null) {
                output.append(line).append(System.lineSeparator());
                if (showOutput && !suppressOutput) {
                    System.out.println(line);
                }
            }
        }
        int exitCode = process.waitFor();
        if (exitCode != 0) {
            throw new IOException("Process exited with code " + exitCode
                    + (output.length() == 0 ? "" : ": " + output.toString().trim()));
        }
        return new Result(output.toString(), exitCode);
    }

    private String quoteWindowsArgument(String argument) {
        if (argument.isEmpty()) {
            return "\"\"";
        }
        if (!argument.matches(".*[\\s\"]+.*")) {
            return argument;
        }
        StringBuilder quoted = new StringBuilder("\"");
        int backslashes = 0;
        for (int i = 0; i < argument.length(); i++) {
            char c = argument.charAt(i);
            if (c == '\\') {
                backslashes++;
            } else if (c == '"') {
                for (int j = 0; j < backslashes * 2 + 1; j++) {
                    quoted.append('\\');
                }
                quoted.append('"');
                backslashes = 0;
            } else {
                for (int j = 0; j < backslashes; j++) {
                    quoted.append('\\');
                }
                backslashes = 0;
                quoted.append(c);
            }
        }
        for (int j = 0; j < backslashes * 2; j++) {
            quoted.append('\\');
        }
        return quoted.append('"').toString();
    }

    private static final class Result {
        private final String output;
        private final int exitCode;

        private Result(String output, int exitCode) {
            this.output = output;
            this.exitCode = exitCode;
        }
    }

    private static final class Options {
        private String installMethod = "npm";
        private String tag = "latest";
        private String gitDir;
        private boolean noOnboard;
        private boolean noGitUpdate;
        private boolean dryRun;

        private Options() {
            String userProfile = System.getenv("USERPROFILE");
            if (userProfile == null || userProfile.isEmpty()) {
                userProfile = System.getProperty("user.home", ".");
            }
            gitDir = Path.of(userProfile, "openclaw").toString();
        }

        private static Options parse(String[] args) {
            Options options = new Options();
            for (int i = 0; i < args.length; i++) {
                String argument = args[i];
                String name = argument;
                String value = null;
                int equals = argument.indexOf('=');
                if (equals >= 0) {
                    name = argument.substring(0, equals);
                    value = argument.substring(equals + 1);
                }

                switch (name.toLowerCase(Locale.ROOT)) {
                    case "-installmethod":
                    case "--installmethod":
                        options.installMethod = value != null ? value : requireValue(args, ++i, name);
                        break;
                    case "-tag":
                    case "--tag":
                        options.tag = value != null ? value : requireValue(args, ++i, name);
                        break;
                    case "-gitdir":
                    case "--gitdir":
                        options.gitDir = value != null ? value : requireValue(args, ++i, name);
                        break;
                    case "-noonboard":
                    case "--noonboard":
                        options.noOnboard = true;
                        break;
                    case "-nogitupdate":
                    case "--nogitupdate":
                        options.noGitUpdate = true;
                        break;
                    case "-dryrun":
                    case "--dryrun":
                        options.dryRun = true;
                        break;
                    default:
                        throw new IllegalArgumentException("Unknown argument: " + argument);
                }
            }
            return options;
        }

        private static String requireValue(String[] args, int index, String name) {
            if (index >= args.length || args[index].startsWith("-")) {
                throw new IllegalArgumentException("Missing value for " + name);
            }
            return args[index];
        }
    }
}
