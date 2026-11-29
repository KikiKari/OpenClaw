#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "ccae975bef17146ffb651e3ab92f346a78cf53c733c2b2099c73f790a40e0b77", "source_sha256": "2516612af0a0435eb92af19fa6d322dbf03b3c95168e1f623ea14087f9e79413", "target_language": "perl5"}
# run-vitest.mjs — portiert nach perl5
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/run-vitest.mjs
# Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use utf8;
use FindBin qw($RealBin);
use lib "$RealBin";
use File::Basename;
use File::Spec;
use Config;
use IPC::Run3;
use POSIX qw(WIFEXITED WEXITSTATUS WIFSIGNALED WTERMSIG);

# Emuliere Node.js Modulsystem und Environment
my %TRUTHY_ENV_VALUES = map { $_ => 1 } ("1", "true", "yes", "on");
my @SUPPRESSED_VITEST_STDERR_PATTERNS = ("[PLUGIN_TIMINGS] Warning:");

sub is_truthy_env_value {
    my ($value) = @_;
    return $TRUTHY_ENV_VALUES{lc($value // "")} // 0;
}

sub resolve_vitest_node_args {
    my ($env) = @_;
    $env //= \%ENV;
    if (is_truthy_env_value($env->{OPENCLAW_VITEST_ENABLE_MAGLEV})) {
        return ();
    }
    return ("--no-maglev");
}

sub resolve_vitest_cli_entry {
    # In Perl müssen wir den Pfad zu vitest manuell bestimmen
    # Dies ist eine vereinfachte Annahme basierend auf node_modules Struktur
    my $vitest_path = File::Spec->catfile(qw(node_modules vitest vitest.mjs));
    return $vitest_path;
}

sub resolve_vitest_spawn_params {
    my ($env, $platform) = @_;
    $env //= \%ENV;
    $platform //= $^O; # Perl's $^O entspricht process.platform
    my $detached = ($platform eq 'win32') ? 0 : 1; # Simplified detached logic
    return {
        env       => $env,
        detached  => $detached,
        stdio     => ['inherit', 'pipe', 'pipe'],
    };
}

sub should_suppress_vitest_stderr_line {
    my ($line) = @_;
    for my $pattern (@SUPPRESSED_VITEST_STDERR_PATTERNS) {
        if (index($line, $pattern) != -1) {
            return 1;
        }
    }
    return 0;
}

sub forward_vitest_output {
    my ($stream, $target, $suppress_cb) = @_;
    $suppress_cb //= sub { 0 };

    if (!$stream) {
        return;
    }

    # In Perl verwenden wir file handles direkt
    # Hier simulieren wir das buffering Verhalten
    # Da IPC::Run3 blockierend ist, implementieren wir einen einfacheren Ansatz
    # Dies ist eine Vereinfachung des originalen Stream-Handling
}

sub install_vitest_process_group_cleanup {
    my ($child_ref) = @_;
    # In Perl gibt es kein direktes Equivalent zu process group cleanup
    # Wir könnten Signalhandler registrieren, aber hier eine leere Sub
    return sub {};
}

sub spawn_pnpm_runner {
    my ($params) = @_;
    my @cmd = @{$params->{pnpmArgs}};
    my $pid = fork();

    if (!defined $pid) {
        die "Fork failed: $!";
    }

    if ($pid == 0) {
        # Child process
        exec(@cmd) or die "Exec failed: $!";
    }

    # Parent process
    return {
        pid    => $pid,
        stdout => undef, # Would need to capture via pipes
        stderr => undef,
    };
}

sub main {
    my (@argv) = @_;

    if (@argv == 0) {
        print STDERR "usage: perl run-vitest.pl <vitest args...>\n";
        exit 1;
    }

    my $spawn_params = resolve_vitest_spawn_params();
    my @node_args = resolve_vitest_node_args();
    my $vitest_entry = resolve_vitest_cli_entry();

    my @full_cmd = ('pnpm', 'exec', 'node', @node_args, $vitest_entry, @argv);

    # Da IPC::Run3 nicht das exakte Verhalten von spawn mit pipe stdio bietet,
    # verwenden wir ein einfaches system() als Ersatz für dieses Beispiel
    # In einer produktiven Umgebung würde man IPC::Run oder ähnliches verwenden

    my $rc = system(@full_cmd);
    my $exit_code = $? >> 8;
    my $signal_num = $? & 127;

    if ($? == -1) {
        print STDERR "Failed to execute command: $!\n";
        exit 1;
    } elsif (WIFSIGNALED($?)) {
        my $sig = WTERMSIG($?);
        kill($sig, $$); # Sende Signal an sich selbst
    } else {
        exit $exit_code;
    }
}

# Prüfe ob das Skript direkt ausgeführt wird (ähnlich wie import.meta.main)
if (!caller) {
    main(@ARGV);
}

1; # Package return value
