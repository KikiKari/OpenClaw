<?php
// abstraction-provenance: {"artifact_sha256": "cddf2fa7d861fb501287855523db9cc6335f999751c555f4b6aa368f24531283", "source_sha256": "e7e13a539e59c7952bacfa7da43ad153e7fbded31854b768a7094755c29ef158", "target_language": "php"}
// tt-live.sh — portiert nach php
// Quelle: shell, workspace@local:tiktok-monitor/tt-live.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py
// tt-live.php — TikTok LIVE monitor wrapper
// Separate browser-free SIGI/Webcast component; see workspace/TIKTOK-CURRENT.md.
//
// Dispatches subcommands to tt_live.py. The daemon subcommand is spawned in
// the background with nohup so it survives shell exit; check and url run in
// the foreground and pass through their exit codes.
//
// This wrapper is intentionally minimal. It does not parse subcommand flags;
// everything after the subcommand name is forwarded to tt_live.py untouched.

// ---------------------------------------------------------------------------
// Paths
// ---------------------------------------------------------------------------

function resolveScriptDir() {
    $target = $_SERVER['argv'][0];
    if (is_executable('/bin/readlink') && @readlink('-f', $target)) {
        $target = @readlink('-f', $target);
    } elseif (is_executable('/usr/bin/realpath')) {
        $resolved = @realpath($target);
        if ($resolved !== false) {
            $target = $resolved;
        }
    }
    return dirname($target);
}

$scriptDir = resolveScriptDir();
$pyCore = "$scriptDir/tt_live.py";

// Workspace root: env override or default. Mirrors tt_live.py's logic so the
// wrapper-managed log directory ends up under the same workspace.
$workspace = getenv('TT_LIVE_WORKSPACE') ?: ($_SERVER['HOME'] . '/.openclaw/workspace/tiktok-monitor');
$logDir = "$workspace/logs";
$eventsDir = "$workspace/state/tt-live";

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

function err($msg) {
    fwrite(STDERR, "$msg\n");
}

function usage() {
    echo <<<EOT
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
                      Default: ~/.openclaw/workspace/tiktok-monitor

EOT;
}

function requirePython() {
    if (!is_executable('/usr/bin/python3') && !is_executable('/usr/local/bin/python3')) {
        err("error: python3 not found on PATH");
        exit(2);
    }
}

function requireCore($pyCore) {
    if (!file_exists($pyCore)) {
        err("error: tt_live.py not found at: $pyCore");
        exit(2);
    }
}

// ---------------------------------------------------------------------------
// Dispatch
// ---------------------------------------------------------------------------

if (!isset($_SERVER['argv'][1])) {
    usage();
    exit(0);
}

$subcommand = $_SERVER['argv'][1];

switch ($subcommand) {

    case 'check':
        requirePython();
        requireCore($pyCore);
        array_shift($_SERVER['argv']);
        array_shift($_SERVER['argv']);
        pcntl_exec('/usr/bin/python3', array_merge([$pyCore, 'check'], $_SERVER['argv']));
        break;

    case 'url':
        requirePython();
        requireCore($pyCore);
        array_shift($_SERVER['argv']);
        array_shift($_SERVER['argv']);
        pcntl_exec('/usr/bin/python3', array_merge([$pyCore, 'url'], $_SERVER['argv']));
        break;

    case 'daemon':
        requirePython();
        requireCore($pyCore);

        if (count($_SERVER['argv']) < 3) {
            err("error: daemon requires a username argument");
            err("");
            usage();
            exit(2);
        }

        $username = $_SERVER['argv'][2];

        // Reject obviously malformed usernames so the log filename stays sane.
        // tt_live.py applies its own validation through TikTok's response.
        if (strpos($username, '-') === 0 || strpos($username, '/') !== false || strpos($username, '\\') !== false || $username === "") {
            err("error: invalid username argument: $username");
            exit(2);
        }

        if (!is_dir($logDir)) {
            mkdir($logDir, 0777, true);
        }

        $ts = gmdate('Ymd\THis\Z');
        $logFile = "$logDir/daemon-{$username}-{$ts}.log";

        // Build command line arguments
        $args = array_slice($_SERVER['argv'], 2);
        $cmd = escapeshellarg('/usr/bin/python3') . ' ' . escapeshellarg($pyCore) . ' daemon';
        foreach ($args as $arg) {
            $cmd .= ' ' . escapeshellarg($arg);
        }
        $cmd .= ' >>' . escapeshellarg($logFile) . ' 2>&1';

        // Start process in background
        $pid = exec("nohup $cmd & echo \$!", $output, $returnVar);

        if ($returnVar !== 0) {
            err("error: failed to start daemon");
            exit(2);
        }

        // Brief liveness probe: if the daemon failed to start (missing module,
        // syntax error, immediate fetch failure with exit 2) it'll be gone in
        // about a second. Wait briefly, then verify the process still exists.
        sleep(1);
        if (!posix_kill((int)$pid, 0)) {
            err("error: daemon exited immediately. Check log:");
            err("  $logFile");
            exit(2);
        }

        // Report what the sub-agent / caller needs to find the daemon and its
        // outputs. The events file is named <sec_uid>.events inside EVENTS_DIR;
        // the sub-agent should run `tt-live.sh check <user>` to learn sec_uid.
        echo "pid=$pid\n";
        echo "username=$username\n";
        echo "workspace=$workspace\n";
        echo "log=$logFile\n";
        echo "events_dir=$eventsDir\n";
        exit(0);
        break;

    case 'help':
    case '-h':
    case '--help':
        usage();
        exit(0);
        break;

    default:
        err("error: unknown subcommand: $subcommand");
        err("");
        usage();
        exit(2);
        break;
}
