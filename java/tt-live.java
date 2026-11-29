// abstraction-provenance: {"artifact_sha256": "e2daa0a02952d01c119e1e4ec0fb43f6a0aea643176bc1ed44f6dd7f5bb0d1dd", "source_sha256": "e7e13a539e59c7952bacfa7da43ad153e7fbded31854b768a7094755c29ef158", "target_language": "java"}
// tt-live.sh — portiert nach java
// Quelle: shell, workspace@local:tiktok-monitor/tt-live.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.nio.file.*;
import java.util.*;

public class TtLive {
    private static final String SCRIPT_NAME = "tt-live.sh";
    private static final String PY_CORE = "tt_live.py";

    private final Path scriptDir;
    private final Path workspace;
    private final Path logDir;
    private final Path eventsDir;

    public TtLive() {
        this.scriptDir = resolveScriptDirectory();
        this.workspace = resolveWorkspace();
        this.logDir = workspace.resolve("logs");
        this.eventsDir = workspace.resolve("state").resolve("tt-live");
    }

    private Path resolveScriptDirectory() {
        try {
            return Paths.get("").toAbsolutePath();
        } catch (Exception e) {
            return Paths.get(System.getProperty("user.dir"));
        }
    }

    private Path resolveWorkspace() {
        String workspaceEnv = System.getenv("TT_LIVE_WORKSPACE");
        if (workspaceEnv != null && !workspaceEnv.isEmpty()) {
            return Paths.get(workspaceEnv);
        }
        return Paths.get(System.getProperty("user.home"), ".openclaw", "workspace", "tiktok-monitor");
    }

    private void err(String message) {
        System.err.println(message);
    }

    private void usage() {
        System.out.println("""
Usage:
  tt-live.sh check  <username> [--room-info]
  tt-live.sh url    <username> [--verbose|-v] [--json]
  tt-live.sh daemon <username> [--hours N] [--poll-min M]
  tt-live.sh help | --help | -h

Subcommands:
  check    One-shot live status check; JSON to stdout.
           --room-info: when live, add an 'info' object (title, viewers, …).
           Exit 0 = live, 1 = offline, 2 = error.

  url      Resolve current m3u8 stream URL.
           Default: bare URL to stdout. --json: one JSON object
           {url, source, room_id, unique_id, nickname, info, qualities}.
           Exit 0 = ok, 1 = offline, 2 = error.

  daemon   Spawn a background daemon that polls the user for --hours hours
           (default 24) at --poll-min minute intervals (minimum 10).
           Prints pid, log path, workspace, and events dir to stdout.
           Exit 0 = spawned, 2 = spawn failed.

Environment:
  TT_LIVE_WORKSPACE   Workspace root.
                      Default: ~/.openclaw/workspace/tiktok-monitor""");
    }

    private boolean requirePython() {
        try {
            Process process = new ProcessBuilder("python3", "--version")
                    .redirectErrorStream(true)
                    .start();
            process.waitFor();
            return true;
        } catch (Exception e) {
            err("error: python3 not found on PATH");
            return false;
        }
    }

    private boolean requireCore() {
        Path corePath = scriptDir.resolve(PY_CORE);
        if (!Files.exists(corePath)) {
            err("error: tt_live.py not found at: " + corePath.toString());
            return false;
        }
        return true;
    }

    private int executeCommand(List<String> command) throws IOException, InterruptedException {
        ProcessBuilder pb = new ProcessBuilder(command);
        pb.inheritIO();
        Process process = pb.start();
        return process.waitFor();
    }

    private void dispatchCheck(String[] args) throws IOException, InterruptedException {
        if (!requirePython() || !requireCore()) {
            System.exit(2);
        }
        
        List<String> command = new ArrayList<>();
        command.add("python3");
        command.add(scriptDir.resolve(PY_CORE).toString());
        command.add("check");
        command.addAll(Arrays.asList(args).subList(1, args.length));
        
        System.exit(executeCommand(command));
    }

    private void dispatchUrl(String[] args) throws IOException, InterruptedException {
        if (!requirePython() || !requireCore()) {
            System.exit(2);
        }
        
        List<String> command = new ArrayList<>();
        command.add("python3");
        command.add(scriptDir.resolve(PY_CORE).toString());
        command.add("url");
        command.addAll(Arrays.asList(args).subList(1, args.length));
        
        System.exit(executeCommand(command));
    }

    private void dispatchDaemon(String[] args) throws IOException, InterruptedException {
        if (!requirePython() || !requireCore()) {
            System.exit(2);
        }

        if (args.length < 2) {
            err("error: daemon requires a username argument");
            err("");
            usage();
            System.exit(2);
        }

        String username = args[1];
        if (username.startsWith("-") || username.contains("/") || username.contains("\\") || username.isEmpty()) {
            err("error: invalid username argument: " + username);
            System.exit(2);
        }

        Files.createDirectories(logDir);

        String timestamp = java.time.Instant.now().toString().replace(":", "").replace("-", "");
        String logFile = logDir.resolve("daemon-" + username + "-" + timestamp + ".log").toString();

        List<String> command = new ArrayList<>();
        command.add("python3");
        command.add(scriptDir.resolve(PY_CORE).toString());
        command.add("daemon");
        command.addAll(Arrays.asList(args).subList(1, args.length));

        ProcessBuilder pb = new ProcessBuilder(command);
        pb.redirectOutput(new File(logFile));
        pb.redirectError(new File(logFile));
        Process process = pb.start();
        long daemonPid = process.pid();

        Thread.sleep(1000);

        try {
            int exitCode = process.exitValue();
            err("error: daemon exited immediately. Check log:");
            err("  " + logFile);
            System.exit(2);
        } catch (IllegalThreadStateException e) {
            // Process is still running
        }

        System.out.println("pid=" + daemonPid);
        System.out.println("username=" + username);
        System.out.println("workspace=" + workspace.toString());
        System.out.println("log=" + logFile);
        System.out.println("events_dir=" + eventsDir.toString());
        System.exit(0);
    }

    public void dispatch(String[] args) throws IOException, InterruptedException {
        if (args.length == 0) {
            usage();
            System.exit(0);
        }

        switch (args[0]) {
            case "check":
                dispatchCheck(args);
                break;
            case "url":
                dispatchUrl(args);
                break;
            case "daemon":
                dispatchDaemon(args);
                break;
            case "help":
            case "-h":
            case "--help":
                usage();
                System.exit(0);
                break;
            default:
                err("error: unknown subcommand: " + args[0]);
                err("");
                usage();
                System.exit(2);
                break;
        }
    }

    public static void main(String[] args) throws IOException, InterruptedException {
        new TtLive().dispatch(args);
    }
}
