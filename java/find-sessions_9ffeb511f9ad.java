// abstraction-provenance: {"artifact_sha256": "846bed2846bd7b4d999b7b050aa9a13394ad6d360b06abd33d5bd25ef0cff761", "source_sha256": "a137d03b3b37332439a1592831d60479ff86315c7e6d6ed7da0fb799db0f13f7", "target_language": "java"}
// find-sessions.sh — portiert nach java
// Quelle: shell, OpenClaw@gateway1:skills/tmux/scripts/find-sessions.sh
// auch in: OpenClaw@gateway2:skills/tmux/scripts/find-sessions.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

import java.io.BufferedReader;
import java.io.File;
import java.io.IOException;
import java.io.InputStreamReader;
import java.nio.file.DirectoryStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.ArrayList;
import java.util.List;

public class FindSessions {

    private static String socketName = "";
    private static String socketPath = "";
    private static String query = "";
    private static boolean scanAll = false;
    private static String socketDir = System.getenv("CLAWDBOT_TMUX_SOCKET_DIR");
    
    public static void main(String[] args) {
        if (socketDir == null || socketDir.isEmpty()) {
            String tmpDir = System.getenv("TMPDIR");
            if (tmpDir == null || tmpDir.isEmpty()) {
                tmpDir = "/tmp";
            }
            socketDir = tmpDir + "/clawdbot-tmux-sockets";
        }

        List<String> remainingArgs = parseArguments(args);
        if (remainingArgs != null) {
            System.err.println("Unknown option: " + remainingArgs.get(0));
            usage();
            System.exit(1);
        }

        if (scanAll && (!socketName.isEmpty() || !socketPath.isEmpty())) {
            System.err.println("Cannot combine --all with -L or -S");
            System.exit(1);
        }

        if (!socketName.isEmpty() && !socketPath.isEmpty()) {
            System.err.println("Use either -L or -S, not both");
            System.exit(1);
        }

        if (!isCommandAvailable("tmux")) {
            System.err.println("tmux not found in PATH");
            System.exit(1);
        }

        int exitCode = 0;
        if (scanAll) {
            File dir = new File(socketDir);
            if (!dir.isDirectory()) {
                System.err.println("Socket directory not found: " + socketDir);
                System.exit(1);
            }

            try {
                DirectoryStream<Path> stream = Files.newDirectoryStream(Paths.get(socketDir));
                boolean foundSocket = false;
                for (Path entry : stream) {
                    if (Files.isSymbolicLink(entry) || Files.isRegularFile(entry)) {
                        continue;
                    }
                    if (entry.toFile().exists()) {
                        foundSocket = true;
                        int result = listSessions("socket path '" + entry.toString() + "'", "-S", entry.toString());
                        if (result != 0) {
                            exitCode = result;
                        }
                    }
                }
                stream.close();
                
                if (!foundSocket) {
                    System.err.println("No sockets found under " + socketDir);
                    System.exit(1);
                }
            } catch (IOException e) {
                System.err.println("Error reading socket directory: " + e.getMessage());
                System.exit(1);
            }
        } else {
            List<String> tmuxCmd = new ArrayList<>();
            String socketLabel = "default socket";

            if (!socketName.isEmpty()) {
                tmuxCmd.add("-L");
                tmuxCmd.add(socketName);
                socketLabel = "socket name '" + socketName + "'";
            } else if (!socketPath.isEmpty()) {
                tmuxCmd.add("-S");
                tmuxCmd.add(socketPath);
                socketLabel = "socket path '" + socketPath + "'";
            }

            String[] cmdArray = tmuxCmd.toArray(new String[0]);
            exitCode = listSessions(socketLabel, cmdArray);
        }
        
        System.exit(exitCode);
    }

    private static List<String> parseArguments(String[] args) {
        List<String> remaining = new ArrayList<>();
        for (int i = 0; i < args.length; i++) {
            switch (args[i]) {
                case "-L":
                case "--socket":
                    if (i + 1 < args.length) {
                        socketName = args[++i];
                    } else {
                        System.err.println("Option " + args[i] + " requires an argument");
                        usage();
                        System.exit(1);
                    }
                    break;
                case "-S":
                case "--socket-path":
                    if (i + 1 < args.length) {
                        socketPath = args[++i];
                    } else {
                        System.err.println("Option " + args[i] + " requires an argument");
                        usage();
                        System.exit(1);
                    }
                    break;
                case "-A":
                case "--all":
                    scanAll = true;
                    break;
                case "-q":
                case "--query":
                    if (i + 1 < args.length) {
                        query = args[++i];
                    } else {
                        System.err.println("Option " + args[i] + " requires an argument");
                        usage();
                        System.exit(1);
                    }
                    break;
                case "-h":
                case "--help":
                    usage();
                    System.exit(0);
                    break;
                default:
                    remaining.add(args[i]);
                    break;
            }
        }
        return remaining.isEmpty() ? null : remaining;
    }

    private static void usage() {
        System.out.print(
            "Usage: find-sessions.sh [-L socket-name|-S socket-path|-A] [-q pattern]\n\n" +
            "List tmux sessions on a socket (default tmux socket if none provided).\n\n" +
            "Options:\n" +
            "  -L, --socket       tmux socket name (passed to tmux -L)\n" +
            "  -S, --socket-path  tmux socket path (passed to tmux -S)\n" +
            "  -A, --all          scan all sockets under CLAWDBOT_TMUX_SOCKET_DIR\n" +
            "  -q, --query        case-insensitive substring to filter session names\n" +
            "  -h, --help         show this help\n"
        );
    }

    private static boolean isCommandAvailable(String command) {
        try {
            Process process = Runtime.getRuntime().exec(new String[]{"which", command});
            return process.waitFor() == 0;
        } catch (Exception e) {
            return false;
        }
    }

    private static int listSessions(String label, String... tmuxArgs) {
        List<String> command = new ArrayList<>();
        command.add("tmux");
        for (String arg : tmuxArgs) {
            command.add(arg);
        }
        command.add("list-sessions");
        command.add("-F");
        command.add("#{session_name}\t#{session_attached}\t#{session_created_string}");

        try {
            ProcessBuilder pb = new ProcessBuilder(command);
            pb.environment().put("LANG", "C"); // Ensure consistent output format
            Process process = pb.start();
            
            StringBuilder output = new StringBuilder();
            BufferedReader reader = new BufferedReader(new InputStreamReader(process.getInputStream()));
            String line;
            while ((line = reader.readLine()) != null) {
                output.append(line).append("\n");
            }
            
            int exitCode = process.waitFor();
            if (exitCode != 0) {
                System.err.println("No tmux server found on " + label);
                return 1;
            }

            String sessions = output.toString().trim();
            if (!query.isEmpty()) {
                sessions = filterSessions(sessions, query);
            }

            if (sessions.isEmpty()) {
                System.out.println("No sessions found on " + label);
                return 0;
            }

            System.out.println("Sessions on " + label + ":");
            String[] lines = sessions.split("\n");
            for (String sessionLine : lines) {
                if (!sessionLine.trim().isEmpty()) {
                    String[] parts = sessionLine.split("\t", 3);
                    if (parts.length >= 3) {
                        String name = parts[0];
                        String attachedStr = parts[1];
                        String created = parts[2];
                        String attachedLabel = "1".equals(attachedStr) ? "attached" : "detached";
                        System.out.printf("  - %s (%s, started %s)%n", name, attachedLabel, created);
                    }
                }
            }
            return 0;
        } catch (Exception e) {
            System.err.println("Error executing tmux command: " + e.getMessage());
            return 1;
        }
    }

    private static String filterSessions(String sessions, String query) {
        if (sessions.isEmpty()) {
            return "";
        }
        StringBuilder result = new StringBuilder();
        String[] lines = sessions.split("\n");
        for (String line : lines) {
            if (line.toLowerCase().contains(query.toLowerCase())) {
                result.append(line).append("\n");
            }
        }
        return result.toString().trim();
    }
}
