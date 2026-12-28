<?php
// abstraction-provenance: {"artifact_sha256": "8bf651265b5358bccb034d6de6b08dae6459805272c15e2b63bde6648a2428df", "source_sha256": "4c4552ce0adb2754080969f00b761c1c118766771e0595b8c9b416ee0842fbae", "target_language": "php"}
// find-sessions.sh — portiert nach php
// Quelle: shell, workspace@local:skills/github-clones/openclaw/skills/tmux/scripts/find-sessions.sh
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py
function usage() {
    $text = <<<'USAGE'
Usage: find-sessions.sh [-L socket-name|-S socket-path|-A] [-q pattern]

List tmux sessions on a socket (default tmux socket if none provided).

Options:
  -L, --socket       tmux socket name (passed to tmux -L)
  -S, --socket-path  tmux socket path (passed to tmux -S)
  -A, --all          scan all sockets under OPENCLAW_TMUX_SOCKET_DIR
  -q, --query        case-insensitive substring to filter session names
  -h, --help         show this help
USAGE;
    echo $text . "\n";
}

function command_exists($cmd) {
    $path = getenv('PATH');
    if ($path === false) {
        $path = '/usr/local/bin:/usr/bin:/bin';
    }
    $paths = explode(PATH_SEPARATOR, $path);
    foreach ($paths as $dir) {
        $file = $dir . DIRECTORY_SEPARATOR . $cmd;
        if (is_file($file) && is_executable($file)) {
            return true;
        }
    }
    return false;
}

function list_sessions($label, $tmux_args) {
    global $query;
    $cmd = 'tmux';
    foreach ($tmux_args as $arg) {
        $cmd .= ' ' . escapeshellarg($arg);
    }
    $cmd .= ' list-sessions -F ' . escapeshellarg('#{session_name}\t#{session_attached}\t#{session_created_string}') . ' 2>/dev/null';
    $output = [];
    $return_var = 0;
    exec($cmd, $output, $return_var);
    if ($return_var !== 0) {
        fwrite(STDERR, "No tmux server found on $label\n");
        return 1;
    }
    $sessions = $output;
    if ($query !== "") {
        $filtered = [];
        foreach ($sessions as $line) {
            if (stripos($line, $query) !== false) {
                $filtered[] = $line;
            }
        }
        $sessions = $filtered;
    }
    if (count($sessions) === 0) {
        echo "No sessions found on $label\n";
        return 0;
    }
    echo "Sessions on $label:\n";
    foreach ($sessions as $line) {
        $parts = explode("\t", $line);
        $name = $parts[0] ?? '';
        $attached = $parts[1] ?? '';
        $created = $parts[2] ?? '';
        $attached_label = ($attached === "1") ? "attached" : "detached";
        printf("  - %s (%s, started %s)\n", $name, $attached_label, $created);
    }
    return 0;
}

$socket_name = "";
$socket_path = "";
$query = "";
$scan_all = false;
$socket_dir = getenv('OPENCLAW_TMUX_SOCKET_DIR');
if ($socket_dir === false || $socket_dir === '') {
    $tmpdir = getenv('TMPDIR');
    if ($tmpdir === false || $tmpdir === '') {
        $tmpdir = '/tmp';
    }
    $socket_dir = $tmpdir . '/openclaw-tmux-sockets';
}

$args = array_slice($argv, 1);
$i = 0;
while ($i < count($args)) {
    $arg = $args[$i];
    switch ($arg) {
        case '-L':
        case '--socket':
            if ($i + 1 < count($args)) {
                $socket_name = $args[$i + 1];
                $i += 2;
            } else {
                exit(1);
            }
            break;
        case '-S':
        case '--socket-path':
            if ($i + 1 < count($args)) {
                $socket_path = $args[$i + 1];
                $i += 2;
            } else {
                exit(1);
            }
            break;
        case '-A':
        case '--all':
            $scan_all = true;
            $i++;
            break;
        case '-q':
        case '--query':
            if ($i + 1 < count($args)) {
                $query = $args[$i + 1];
                $i += 2;
            } else {
                exit(1);
            }
            break;
        case '-h':
        case '--help':
            usage();
            exit(0);
        default:
            fwrite(STDERR, "Unknown option: $arg\n");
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

if (!command_exists('tmux')) {
    fwrite(STDERR, "tmux not found in PATH\n");
    exit(1);
}

if ($scan_all) {
    if (!is_dir($socket_dir)) {
        fwrite(STDERR, "Socket directory not found: $socket_dir\n");
        exit(1);
    }
    $sockets = glob($socket_dir . '/*');
    if ($sockets === false) {
        $sockets = [];
    }
    if (count($sockets) === 0) {
        fwrite(STDERR, "No sockets found under $socket_dir\n");
        exit(1);
    }
    $exit_code = 0;
    foreach ($sockets as $sock) {
        if (filetype($sock) !== 'socket') {
            continue;
        }
        $ret = list_sessions("socket path '$sock'", ['-S', $sock]);
        if ($ret !== 0) {
            $exit_code = $ret;
        }
    }
    exit($exit_code);
}

$tmux_args = [];
$socket_label = "default socket";
if ($socket_name !== "") {
    $tmux_args[] = '-L';
    $tmux_args[] = $socket_name;
    $socket_label = "socket name '$socket_name'";
} elseif ($socket_path !== "") {
    $tmux_args[] = '-S';
    $tmux_args[] = $socket_path;
    $socket_label = "socket path '$socket_path'";
}
$ret = list_sessions($socket_label, $tmux_args);
exit($ret);
?>
