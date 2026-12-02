#!/usr/bin/env raku
# abstraction-provenance: {"artifact_sha256": "90a1d387c21879c4ec53ac44fe002b4b5c46ed62d8de51f0a53e90f9dea88499", "source_sha256": "ec25e54f5742292c5e08814a4c0a4fcad165fd0f2eee4607e9d5fe063f54f92f", "target_language": "perl6"}
# LogAnalyzer.fs — portiert nach perl6
# Quelle: fsharp, OpenClaw@main:examples/LogAnalyzer.fs
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# OpenClaw log analyzer (Raku) — parses gateway access logs from stdin

my $pattern = rx/^ (\S+) \s+ (INFO|WARN|ERROR) \s+ (\S+) \s+ (.+)$/;

sub MAIN() {
    my %counts = INFO => 0, WARN => 0, ERROR => 0;

    while my $line = get() {
        if $line ~~ $pattern {
            my $level = $1.Str;
            %counts{$level}++;
            if $level eq 'ERROR' {
                say "⚠ $0 [$2] $3";
            }
        }
    }

    say "\n--- Summary ---";
    for <ERROR INFO WARN> -> $level {
        say "$level: {%counts{$level}}";
    }
}
