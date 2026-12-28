// abstraction-provenance: {"artifact_sha256": "3ffb4fe70a0cf33125accf9b0599dc3a13906ca8bea11612186759b341d3c1c5", "source_sha256": "4c4552ce0adb2754080969f00b761c1c118766771e0595b8c9b416ee0842fbae", "target_language": "java"}
// find-sessions.sh — portiert nach java
// Quelle: shell, workspace@local:skills/github-clones/openclaw/skills/tmux/scripts/find-sessions.sh
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.DirectoryStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.nio.file.attribute.PosixFileAttributes;
import java.util.ArrayList;
import java.util.Collections;
import java.util.Comparator;
import java.util.List;
import java.util.regex.Pattern;
import java.util.regex.PatternSyntaxException;

public class FindSessions {
    private static final String USAGE =
            "Usage: find-sessions.sh [-L socket-name|-S socket-path|-A] [-q pattern]\n" +
            "\n" +
            "List tmux sessions on a socket (default tmux socket if none provided).\n" +
            "\n" +
            "Options:\n" +
            "  -L, --socket       tmux socket name (passed to tmux -L)\n" +
            "  -S, --socket-path  tmux socket path (passed to tmux -S)\n" +
            "  -A, --all          scan all sockets under OPENCLAW_TMUX_SOCKET_DIR\n" +
            "  -q, --query        case-insensitive substring to filter session names\n" +
            "  -h, --help         show this help";

    private static String socketName = "";
    private static String socketPath = "";
    private static String query = "";

    public static void main(String[] args) {
        boolean scanAll = false;

        for (int i = 0; i < args.length; ) {
            String arg = args[i];
            switch (arg) {
                case "-L":
                case "--socket":
                    socketName = i + 1 < args.length ? args[i + 1] : "";
                    i += 2;
                    break;
                case "-S":
                case "--socket-path":
                    socketPath = i + 1 < args.length ? args[i + 1] : "";
                    i += 2;
                    break;
                case "-A":
                case "--all":
                    scanAll = true;
                    i++;
                    break;
                case "-q":
                case "--query":
                    query = i + 1 < args.length ? args[i + 1] : "";
                    i += 2;
                    break;
                case "-h":
                case "--help":
                    System.out.println(USAGE);
                    return;
                default:
                    System.err.println("Unknown option: " + arg);
                    System.out.println(USAGE);
                    System.exit(1);
                    return;
            }
        }

        if (scanAll && (!socketName.isEmpty() || !socketPath.isEmpty())) {
            System.err.println("Cannot combine --all with -L or -S");
            System.exit(1);
            return;
        }

        if (!socketName.isEmpty() && !socketPath.isEmpty()) {
            System.err.println("Use either -L or -S, not both");
            System.exit(1);
            return;
        }

        if (!tmuxIsInPath()) {
            System.err.println("tmux not found in PATH");
            System.exit(1);
            return;
        }

        if (scanAll) {
            runAll();
            return;
        }

        String label = "default socket";
        List<String> tmuxArgs = new ArrayList<>();
        if (!socketName.isEmpty()) {
            tmuxArgs.add("-L");
            tmuxArgs.add(socketName);
            label = "socket name '" + socketName + "'";
        } else if (!socketPath.isEmpty()) {
            tmuxArgs.add("-S");
            tmuxArgs.add(socketPath);
            label = "socket path '" + socketPath + "'";
        }

        System.exit(listSessions(label, tmuxArgs));
    }

    private static void runAll() {
        String configuredDir = System.getenv("OPENCLAW_TMUX_SOCKET_DIR");
        String tmpDir = System.getenv("TMPDIR");
        if (configuredDir == null || configuredDir.isEmpty()) {
            if (tmpDir == null || tmpDir.isEmpty()) {
                tmpDir = "/tmp";
            }
            configuredDir = Paths.get(tmpDir, "openclaw-tmux-sockets").toString();
        }

        Path directory = Paths.get(configuredDir);
        if (!Files.isDirectory(directory)) {
            System.err.println("Socket directory not found: " + configuredDir);
            System.exit(1);
            return;
        }

        List<Path> entries = new ArrayList<>();
        try (DirectoryStream<Path> stream = Files.newDirectoryStream(directory)) {
            for (Path entry : stream) {
                String name = entry.getFileName() == null ? "" : entry.getFileName().toString();
                if (!name.startsWith(".")) {
                    entries.add(entry);
                }
            }
        } catch (IOException | SecurityException e) {
            System.err.println("No sockets found under " + configuredDir);
            System.exit(1);
            return;
        }

        entries.sort(Comparator.comparing(Path::toString));
        if (entries.isEmpty()) {
            System.err.println("No sockets found under " + configuredDir);
            System.exit(1);
            return;
        }

        int exitCode = 0;
        for (Path socket : entries) {
            if (!isUnixSocket(socket)) {
                continue;
            }
            int result = listSessions("socket path '" + socket + "'",
                    List.of("-S", socket.toString()));
            if (result != 0) {
                exitCode = result;
            }
        }
        System.exit(exitCode);
    }

    private static boolean isUnixSocket(Path path) {
        try {
            Object modeValue = Files.getAttribute(path, "unix:mode");
            if (modeValue instanceof Number) {
                int mode = ((Number) modeValue).intValue();
                return (mode & 0170000) == 0140000;
            }
        } catch (IOException | UnsupportedOperationException | SecurityException ignored) {
            // Treat paths that cannot be identified as sockets as non-sockets.
        }
        return false;
    }

    private static int listSessions(String label, List<String> tmuxArgs) {
        List<String> command = new ArrayList<>();
        command.add("tmux");
        command.addAll(tmuxArgs);
        command.add("list-sessions");
        command.add("-F");
        command.add("#{session_name}\t#{session_attached}\t#{session_created_string}");

        String sessions;
        try {
            Process process = new ProcessBuilder(command)
                    .redirectError(ProcessBuilder.Redirect.DISCARD)
                    .start();
            ByteArrayOutputStream output = new ByteArrayOutputStream();
            process.getInputStream().transferTo(output);
            int status = process.waitFor();
            if (status != 0) {
                System.err.println("No tmux server found on " + label);
                return 1;
            }
            sessions = output.toString(StandardCharsets.UTF_8);
        } catch (IOException | InterruptedException e) {
            if (e instanceof InterruptedException) {
                Thread.currentThread().interrupt();
            }
            System.err.println("No tmux server found on " + label);
            return 1;
        }

        while (sessions.endsWith("\n")) {
            sessions = sessions.substring(0, sessions.length() - 1);
        }

        if (!query.isEmpty()) {
            try {
                Pattern pattern = Pattern.compile(query, Pattern.CASE_INSENSITIVE | Pattern.UNICODE_CASE);
                List<String> matching = new ArrayList<>();
                if (!sessions.isEmpty()) {
                    for (String line : sessions.split("\n", -1)) {
                        if (pattern.matcher(line).find()) {
                            matching.add(line);
                        }
                    }
                }
                sessions = String.join("\n", matching);
            } catch (PatternSyntaxException ignored) {
                sessions = "";
            }
        }

        if (sessions.isEmpty()) {
            System.out.println("No sessions found on " + label);
            return 0;
        }

        System.out.println("Sessions on " + label + ":");
        String[] lines = sessions.split("\n", -1);
        for (String line : lines) {
            String[] fields = splitReadFields(line);
            String name = fields.length > 0 ? fields[0] : "";
            String attached = fields.length > 1 ? fields[1] : "";
            String created = fields.length > 2 ? fields[2] : "";
            String attachedLabel = "1".equals(attached) ? "attached" : "detached";
            System.out.println("  - " + name + " (" + attachedLabel + ", started " + created + ")");
        }
        return 0;
    }

    private static String[] splitReadFields(String line) {
        String trimmed = line.replaceAll("^\\t+|\\t+$", "");
        if (trimmed.isEmpty()) {
            return new String[0];
        }
        return trimmed.split("\\t+");
    }

    private static boolean tmuxIsInPath() {
        String path = System.getenv("PATH");
        if (path == null) {
            return false;
        }

        for (String directory : path.split(Pattern.quote(System.getProperty("path.separator")), -1)) {
            Path candidate = Paths.get(directory.isEmpty() ? "." : directory, "tmux");
            if (Files.isRegularFile(candidate) && Files.isExecutable(candidate)) {
                return true;
            }
        }
        return false;
    }
}
