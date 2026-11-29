#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "3fd7c19f500cc403361af734f960017201ee8fc64f6ca63ec02e7baa48da2861", "source_sha256": "fb758d6839889536b8c614e3eeae8bf16b595283b7e0b680d6bbb9606448105e", "target_language": "perl5"}
# recover-orphaned-processes.sh — portiert nach perl5
# Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/recover-orphaned-processes.sh
# Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use POSIX qw(strftime);
use JSON qw(encode_json);
use File::Spec;
use Cwd qw(abs_path);

sub usage {
    print <<'USAGE';
Usage: recover-orphaned-processes.sh

Scans for likely orphaned coding agent processes and prints JSON.
USAGE
}

if (@ARGV == 1 && ($ARGV[0] eq '--help' || $ARGV[0] eq '-h')) {
    usage();
    exit 0;
}

if (@ARGV > 0) {
    usage();
    exit 2;
}

my $node_path = `which node 2>/dev/null`;
chomp($node_path);
if (!$node_path || !-x $node_path) {
    my $ts = 'unknown';
    my $date_path = `which date 2>/dev/null`;
    chomp($date_path);
    if ($date_path && -x $date_path) {
        $ts = strftime('%Y-%m-%dT%H:%M:%SZ', gmtime);
    }
    print encode_json({
        error => 'node not found on PATH',
        orphaned => [],
        ts => $ts
    }) . "\n";
    exit 0;
}

# Get current process PID
my $current_pid = $$;

# Get username from environment
my $username = $ENV{USER} || $ENV{LOGNAME} || '';
if ($username && $username !~ /^[a-zA-Z0-9._-]+$/) {
    $username = '';
}

# Function to run external commands safely
sub run_file {
    my ($file, @args) = @_;
    my $output = '';
    eval {
        open(my $fh, '-|', $file, @args) or die "Cannot run $file: $!";
        local $/;
        $output = <$fh>;
        close($fh);
    };
    return $@ ? '' : $output;
}

# Resolve process start time
sub resolve_started {
    my ($pid) = @_;
    my $started = run_file('ps', '-o', 'lstart=', '-p', $pid);
    chomp($started);
    return length($started) > 0 ? $started : 'unknown';
}

# Resolve current working directory
sub resolve_cwd {
    my ($pid) = @_;
    if ($^O eq 'linux') {
        my $path = "/proc/$pid/cwd";
        if (-l $path) {
            my $target = readlink($path);
            return defined $target ? $target : 'unknown';
        }
        return 'unknown';
    }
    my $lsof_output = run_file('lsof', '-a', '-d', 'cwd', '-p', $pid, '-Fn');
    if ($lsof_output =~ /^n(.+)$/m) {
        return $1;
    }
    return 'unknown';
}

# Sanitize command line to remove sensitive data
sub sanitize_command {
    my ($cmd) = @_;
    $cmd =~ s/(--(?:token|api[-_]?key|password|secret|authorization)\s+)([^\s]+)/$1<redacted>/gi;
    $cmd =~ s/((?:token|api[-_]?key|password|secret|authorization)=)([^\s]+)/$1<redacted>/gi;
    $cmd =~ s/(Bearer\s+)[A-Za-z0-9._~+\/=-]+/$1<redacted>/g;
    return $cmd;
}

# Find candidate PIDs using pgrep
my $pgrep_unavailable = 0;
my @candidate_pids;

eval {
    my @pgrep_args = $username ? ('-u', $username, '-f', 'codex|claude') : ('-f', 'codex|claude');
    my $pgrep_output = run_file('pgrep', @pgrep_args);
    @candidate_pids = grep { /^\d+$/ } split(/\n/, $pgrep_output);
};

if ($@ && $@ =~ /No such file or directory/) {
    $pgrep_unavailable = 1;
    @candidate_pids = ();
}

# Get process information
my @lines;
if (@candidate_pids) {
    my $ps_output = run_file('ps', '-o', 'pid=,command=', '-p', join(',', @candidate_pids));
    @lines = split(/\n/, $ps_output);
} elsif ($pgrep_unavailable && $username) {
    my $ps_output = run_file('ps', '-U', $username, '-o', 'pid=,command=');
    @lines = split(/\n/, $ps_output);
} elsif ($pgrep_unavailable) {
    my $ps_output = run_file('ps', '-axo', 'pid=,command=');
    @lines = split(/\n/, $ps_output);
} else {
    @lines = ();
}

# Define patterns for filtering
my $include_pattern = qr/codex|claude/i;
my @exclude_patterns = (
    qr/openclaw-gateway/i,
    qr/signal-cli/i,
    qr/node_modules\/\.bin\/openclaw/i,
    qr/recover-orphaned-processes\.sh/i,
);

# Collect orphaned processes
my @orphaned;
for my $raw_line (@lines) {
    chomp($raw_line);
    next unless $raw_line;
    
    if ($raw_line =~ /^(\d+)\s+(.+)$/) {
        my ($pid_str, $cmd) = ($1, $2);
        my $pid = int($pid_str);
        
        next unless $pid > 0 && $pid != $current_pid;
        next unless $cmd =~ /$include_pattern/;
        next if grep { $_ =~ /$cmd/ } @exclude_patterns;
        
        push @orphaned, {
            pid => $pid,
            cmd => sanitize_command($cmd),
            cwd => resolve_cwd($pid),
            started => resolve_started($pid),
        };
    }
}

# Output result as JSON
my $result = {
    orphaned => \@orphaned,
    ts => strftime('%Y-%m-%dT%H:%M:%SZ', gmtime),
};
print encode_json($result) . "\n";
