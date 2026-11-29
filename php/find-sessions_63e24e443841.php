<?php
// abstraction-provenance: {"artifact_sha256": "6efee68e7dd92e67ac52e76f21de1fd8715565f8dda8dadb926cbc843990d2be", "source_sha256": "a137d03b3b37332439a1592831d60479ff86315c7e6d6ed7da0fb799db0f13f7", "target_language": "php"}
// find-sessions.sh — portiert nach php
// Quelle: shell, OpenClaw@gateway1:skills/tmux/scripts/find-sessions.sh
// auch in: OpenClaw@gateway2:skills/tmux/scripts/find-sessions.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py
function usage() {
    $usageText = <<<USAGE
Usage: find-sessions.php [-L socket-name|-S socket-path|-A] [-q pattern]

List tmux sessions on a socket (default tmux socket if none provided).

Options:
  -L, --socket       tmux socket name (passed to tmux -L)
  -S, --socket-path  tmux socket path (passed to tmux -S)
  -A, --all          scan all sockets under CLAWDBOT_TMUX_SOCKET_DIR
  -q, --query        case-insensitive substring to filter session names
  -h, --help         show this help
USAGE;
    echo $usageText . "\n";
}

$socket_name = "";
$socket_path = "";
$query = "";
$scan_all = false;
$socket_dir = getenv('CLAWDBOT_TMUX_SOCKET_DIR') ?: (getenv('TMPDIR') ?: '/tmp') . '/clawdbot-tmux-sockets';

$args = getopt("L:S:Aq:h", ["socket:", "socket-path:", "all", "query:", "help"]);
if ($args === false) {
    fwrite(STDERR, "Invalid arguments\n");
    usage();
    exit(1);
}

// Handle options
foreach ($args as $key => $value) {
    switch ($key) {
        case 'L':
        case 'socket':
            $socket_name = $value;
            break;
        case 'S':
        case 'socket-path':
            $socket_path = $value;
            break;
        case 'A':
        case 'all':
            $scan_all = true;
            break;
        case 'q':
        case 'query':
            $query = $value;
            break;
        case 'h':
        case 'help':
            usage();
            exit(0);
        default:
            fwrite(STDERR, "Unknown option: --$key\n");
            usage();
            exit(1);
    }
}

if ($scan_all && ($socket_name !== "" || $socket_path !== "")) {
    fwrite(STDERR, "Cannot combine --all with -L or -S\n");
    exit(1);
}

if ($socket_name !== "" && $socket_path !== "") {
    fwrite(STDERR, "Use either -L or -S, not both\n");
    exit(1);
}

// Check if tmux exists
exec("which tmux", $output, $return_var);
if ($return_var !== 0) {
    fwrite(STDERR, "tmux not found in PATH\n");
    exit(1);
}

function list_sessions($label, $tmux_cmd_args) {
    global $query;

    $tmux_cmd = array_merge(["tmux"], $tmux_cmd_args);
    $cmd = implode(" ", array_map('escapeshellarg', $tmux_cmd)) . " list-sessions -F '#{session_name}\t#{session_attached}\t#{session_created_string}' 2>/dev/null";

    exec($cmd, $output, $return_var);
    $sessions = implode("\n", $output);

    if ($return_var !== 0) {
        fwrite(STDERR, "No tmux server found on $label\n");
        return 1;
    }

    if ($query !== "") {
        $lines = explode("\n", $sessions);
        $filtered_lines = [];
        foreach ($lines as $line) {
            if (stripos($line, $query) !== false) {
                $filtered_lines[] = $line;
            }
        }
        $sessions = implode("\n", $filtered_lines);
    }

    if (trim($sessions) === "") {
        echo "No sessions found on $label\n";
        return 0;
    }

    echo "Sessions on $label:\n";
    $lines = explode("\n", $sessions);
    foreach ($lines as $line) {
        $parts = explode("\t", $line);
        if (count($parts) >= 3) {
            $name = $parts[0];
            $attached = $parts[1];
            $created = $parts[2];
            $attached_label = ($attached == "1") ? "attached" : "detached";
            printf("  - %s (%s, started %s)\n", $name, $attached_label, $created);
        }
    }
    return 0;
}

if ($scan_all) {
    if (!is_dir($socket_dir)) {
        fwrite(STDERR, "Socket directory not found: $socket_dir\n");
        exit(1);
    }

    $sockets = glob("$socket_dir/*");
    if (empty($sockets)) {
        fwrite(STDERR, "No sockets found under $socket_dir\n");
        exit(1);
    }

    $exit_code = 0;
    foreach ($sockets as $sock) {
        if (!is_socket($sock)) {
            continue;
        }
        $result = list_sessions("socket path '$sock'", ["-S", $sock]);
        if ($result !== 0) {
            $exit_code = $result;
        }
    }
    exit($exit_code);
}

$tmux_cmd_args = [];
$socket_label = "default socket";

if ($socket_name !== "") {
    $tmux_cmd_args = ["-L", $socket_name];
    $socket_label = "socket name '$socket_name'";
} elseif ($socket_path !== "") {
    $tmux_cmd_args = ["-S", $socket_path];
    $socket_label = "socket path '$socket_path'";
}

list_sessions($socket_label, $tmux_cmd_args);
