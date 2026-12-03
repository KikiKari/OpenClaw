#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "4c5f18030e3be2a33b200eea61c16d961548a85f3f46968cedf5746ba7645f8d", "source_sha256": "047c165dbfdfa71d13cb6cf0b23d2b60439a2e0ec23e6951411b25fd91c6dcab", "target_language": "perl5"}
# run-vitest-profile.mjs — portiert nach perl5
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/run-vitest-profile.mjs
# Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use File::Temp qw(tempdir);
use File::Spec::Functions qw(catfile catdir rel2abs);
use Cwd qw(getcwd);
use Config;
use IPC::Run3 qw(run3);

# Globale Variablen für Umgebungsvariablen und Kommandozeilenargumente
my $OPENCLAW_VITEST_PROFILE_DIR = $ENV{'OPENCLAW_VITEST_PROFILE_DIR'} // '';
$OPENCLAW_VITEST_PROFILE_DIR =~ s/^\s+|\s+$//g;

sub parse_args {
    my @argv = @_;
    my %args = (
        mode => '',
        output_dir => $OPENCLAW_VITEST_PROFILE_DIR,
    );

    for (my $i = 0; $i < @argv; $i++) {
        my $arg = $argv[$i];
        if ($arg eq '--output-dir') {
            $args{output_dir} = $argv[$i + 1] // '';
            $i++;
            next;
        }
        if (!$args{mode}) {
            $args{mode} = $arg;
            next;
        }
        die "Unknown argument: $arg\n";
    }

    if ($args{mode} ne 'main' && $args{mode} ne 'runner') {
        die "Usage: perl run-vitest-profile.pl <main|runner> [--output-dir <dir>]\n";
    }

    return \%args;
}

sub resolve_vitest_profile_dir {
    my ($params) = @_;
    my $mode = $params->{mode};
    my $output_dir = $params->{output_dir};

    if (defined $output_dir && $output_dir =~ /\S/) {
        # In Perl verwenden wir File::Spec für Pfade
        # Da Perl keine direkte resolve-Funktion hat, normalisieren wir den Pfad
        return rel2abs($output_dir);
    }

    # Temporäres Verzeichnis erstellen
    my $tmpdir = tempdir("openclaw-vitest-${mode}-profile-XXXXXX", TMPDIR => 1);
    return $tmpdir;
}

sub build_vitest_profile_command {
    my ($params) = @_;
    my $mode = $params->{mode};
    my $output_dir = $params->{output_dir};

    if ($mode eq 'main') {
        return {
            command => $^X,  # Aktueller Perl-Interpreter-Pfad
            args => [
                '--cpu-prof',
                "--cpu-prof-dir=$output_dir",
                './node_modules/vitest/vitest.mjs',
                'run',
                '--config',
                'test/vitest/vitest.unit.config.ts',
                '--no-file-parallelism'
            ]
        };
    }

    return {
        command => 'pnpm',
        args => [
            'vitest',
            'run',
            '--config',
            'test/vitest/vitest.unit.config.ts',
            '--no-file-parallelism',
            '--execArgv=--cpu-prof',
            "--execArgv=--cpu-prof-dir=$output_dir",
            '--execArgv=--heap-prof',
            "--execArgv=--heap-prof-dir=$output_dir"
        ]
    };
}

sub format_error_message {
    my ($error) = @_;
    # Einfache Fehlerformatierung, da keine externe Funktion vorhanden ist
    return "Error: $error";
}

sub main {
    my @args = @ARGV;
    my $parsed = parse_args(@args);
    my $output_dir = resolve_vitest_profile_dir($parsed);

    # Stelle sicher, dass das Ausgabeverzeichnis existiert
    unless (-d $output_dir) {
        mkdir $output_dir or die "Could not create directory '$output_dir': $!";
    }

    my $plan = build_vitest_profile_command({
        mode => $parsed->{mode},
        output_dir => $output_dir
    });

    print "[run-vitest-profile] writing $parsed->{mode} profiles to $output_dir\n";

    my ($stdin, $stdout, $stderr);
    my $result;

    eval {
        run3([$plan->{command}, @{$plan->{args}}], \$stdin, \$stdout, \$stderr);
        $result = $? >> 8; # Exit-Status extrahieren
    };

    if ($@) {
        die $@;
    }

    exit($result // 1);
}

# Prüfe ob das Skript direkt aufgerufen wird
# In Perl prüfen wir dies über den Wert von $0
if (rel2abs($0) eq rel2abs(__FILE__)) {
    eval {
        main();
    };
    if ($@) {
        my $error_msg = format_error_message($@);
        print STDERR $error_msg . "\n";
        exit 1;
    }
}
