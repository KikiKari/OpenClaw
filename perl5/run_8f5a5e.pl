#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "f12591368ea0a9dfb643df986a8adf1413bf311ee688e277159279f42ee4d567", "source_sha256": "8f5a5e68e254cb61f7209ea2a2d8e7ddce24d7df9e5b9b9fcb7af1b525ec5215", "target_language": "perl5"}
# run.sh — portiert nach perl5
# Quelle: shell, Manager: run.sh
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;

use Getopt::Long;
use File::Path qw(make_path);
use Exception::Class;

our $EXIT_INVALID_INTERVAL = 1;
our $EXIT_MANAGER_FAILED   = 0;

our $OPENROUTER_API_KEY;
our $GITHUB_TOKEN;
our $ABSTRACTIONS_INTERVAL_SECONDS = 43200;

our $SIGNAL_HANDLER = sub {
    exit 0;
};

sub validate_interval {
    my ($interval) = @_;

    return 1 if $interval eq '';
    return 1 if $interval =~ /^[0-9]+$/;
    return 1 if $interval == 0;

    print "Ungültiges Laufintervall\n";
    die $EXIT_INVALID_INTERVAL;
}

sub run_manager {
    my ($manager) = @_;

    if ($manager) {
        system($manager);
        return -1;
    }

    return 0;
}

sub main {
    my ($manager) = @_;

    $OPENROUTER_API_KEY = get_required_env('OPENROUTER_API_KEY', 'OPENROUTER_API_KEY fehlt');
    $GITHUB_TOKEN       = get_required_env('GITHUB_TOKEN', 'GITHUB_TOKEN fehlt');

    $ABSTRACTIONS_INTERVAL_SECONDS = get_interval();

    trap { $SIGNAL_HANDLER->() } 'INT', 'TERM';

    while (1) {
        my $result = run_manager($manager);

        if ($result == 0) {
            print "Abstraction-Manager-Lauf abgeschlossen\n";
        }
        else {
            print "Abstraction-Manager-Lauf fehlgeschlagen; Zustand bleibt erhalten\n";
            print STDERR "Abstraction-Manager-Lauf fehlgeschlagen; Zustand bleibt erhalten\n";
        }

        my $pid = fork();

        die "fork() fehlgeschlagen" if $pid == -1;

        if ($pid == 0) {
            sleep($ABSTRACTIONS_INTERVAL_SECONDS);
            exit(0);
        }

        waitpid($pid, 0);
        die "waitpid() fehlgeschlagen" if $pid == -1;

        if (waitpid($pid, 0) == -1) {
            die "waitpid() fehlgeschlagen";
        }
    }
}

sub get_required_env {
    my ($name, $message) = @_;

    if (!defined($ENV{$name})) {
        die $message;
    }

    return $ENV{$name};
}

sub get_interval {
    my ($default) = @_;

    my $interval = $ENV{ABSTRACTIONS_INTERVAL_SECONDS};

    if (!defined($interval)) {
        $interval = $default;
    }

    validate_interval($interval);

    return $interval;
}

main();
