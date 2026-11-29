#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "aff16724dbbb20cbe0ae80dc6b18296be3d0353597261518c77ee0a79303cc65", "source_sha256": "e7e13a539e59c7952bacfa7da43ad153e7fbded31854b768a7094755c29ef158", "target_language": "perl5"}
# tt-live.sh — portiert nach perl5
# Quelle: shell, workspace@local:tiktok-monitor/tt-live.sh
# Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use Cwd qw(realpath);
use File::Basename qw(dirname);
use File::Path qw(make_path);
use POSIX qw(strftime);

# ---------------------------------------------------------------------------
# Paths
# ---------------------------------------------------------------------------

my $script_path = $0;
if (-l $script_path) {
    my $link_target = readlink($script_path);
    $script_path = $link_target if defined $link_target;
}
my $script_dir = dirname(realpath($script_path));
my $py_core = "$script_dir/tt_live.py";

# Workspace root: env override or default. Mirrors tt_live.py's logic so the
# wrapper-managed log directory ends up under the same workspace.
my $workspace = $ENV{TT_LIVE_WORKSPACE} // "$ENV{HOME}/.openclaw/workspace/tiktok-monitor";
my $log_dir = "$workspace/logs";
my $events_dir = "$workspace/state/tt-live";

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

sub err {
    print STDERR join("\n", @_) . "\n";
}

sub usage {
    print <<'EOF';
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
EOF
}

sub require_python {
    system("which python3 > /dev/null 2>&1");
    if ($? != 0) {
        err("error: python3 not found on PATH");
        exit(2);
    }
}

sub require_core {
    unless (-f $py_core) {
        err("error: tt_live.py not found at: $py_core");
        exit(2);
    }
}

# ---------------------------------------------------------------------------
# Dispatch
# ---------------------------------------------------------------------------

my $subcommand = $ARGV[0] // "";

if ($subcommand eq "check") {
    require_python();
    require_core();
    shift @ARGV;
    exec("python3", $py_core, "check", @ARGV);
} elsif ($subcommand eq "url") {
    require_python();
    require_core();
    shift @ARGV;
    exec("python3", $py_core, "url", @ARGV);
} elsif ($subcommand eq "daemon") {
    require_python();
    require_core();
    shift @ARGV;

    if (@ARGV < 1) {
        err("error: daemon requires a username argument");
        err("");
        usage();
        exit(2);
    }

    my $username = $ARGV[0];

    if ($username =~ /^[-\/\\]/ || $username eq "") {
        err("error: invalid username argument: $username");
        exit(2);
    }

    make_path($log_dir) unless -d $log_dir;

    my $ts = strftime("%Y%m%dT%H%M%SZ", gmtime);
    my $log_file = "$log_dir/daemon-${username}-${ts}.log";

    my $cmd = "nohup python3 '$py_core' daemon " . join(' ', map { "'$_'" } @ARGV) . " >>'$log_file' 2>&1 &";
    system($cmd);
    my $daemon_pid = $!;

    sleep(1);
    if (kill(0, $daemon_pid)) {
        print "pid=$daemon_pid\n";
        print "username=$username\n";
        print "workspace=$workspace\n";
        print "log=$log_file\n";
        print "events_dir=$events_dir\n";
        exit(0);
    } else {
        err("error: daemon exited immediately. Check log:");
        err("  $log_file");
        exit(2);
    }
} elsif ($subcommand eq "help" || $subcommand eq "-h" || $subcommand eq "--help" || $subcommand eq "") {
    usage();
    exit(0);
} else {
    err("error: unknown subcommand: $subcommand");
    err("");
    usage();
    exit(2);
}
