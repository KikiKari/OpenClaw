#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "f412ebc6552fc8dbfcd89733f070563db5fc6e64889980cf3c32d2ca8b1eda6c", "source_sha256": "ec25e54f5742292c5e08814a4c0a4fcad165fd0f2eee4607e9d5fe063f54f92f", "target_language": "perl5"}
# LogAnalyzer.fs — portiert nach perl5
# Quelle: fsharp, OpenClaw@main:examples/LogAnalyzer.fs
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;

# OpenClaw log analyzer (Perl) — parses gateway access logs from stdin
my $pattern = qr/^(\S+)\s+(INFO|WARN|ERROR)\s+(\S+)\s+(.+)$/;

# Initialize counts for each log level
my %counts = (
    'INFO'  => 0,
    'WARN'  => 0,
    'ERROR' => 0
);

# Read from stdin line by line
while (my $line = <STDIN>) {
    chomp $line;
    if ($line =~ /$pattern/) {
        my ($timestamp, $level, $source, $message) = ($1, $2, $3, $4);
        $counts{$level}++;
        if ($level eq 'ERROR') {
            print "⚠ $timestamp [$source] $message\n";
        }
    }
}

print "\n--- Summary ---\n";
for my $level (qw(ERROR INFO WARN)) {
    print "$level: $counts{$level}\n";
}
