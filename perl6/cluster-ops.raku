#!/usr/bin/env raku
# abstraction-provenance: {"artifact_sha256": "3248ff2ee5613f4b293f1add5632347f8689cb08a5b29821ef832127aa35f0e0", "source_sha256": "0ddf6eb5c981851b5be274e42b67906239d67dd8aa2d938e70eea7372f07c614", "target_language": "perl6"}
# cluster-ops.sh — portiert nach perl6
# Quelle: shell, OpenClaw@main:examples/cluster-ops.sh
# Erzeugt: 2026-12-04 durch ABSTRACTIONS_MANAGER.py

# OpenClaw cluster operations — health check, restart, log tail

use v6.d;

my @nodes = %*ENV<OPENCLAW_NODES> // 'localhost:8080 localhost:8081'.split(' ');
my $timeout = 5;

sub usage() {
    say "Usage: $*PROGRAM-NAME [health|restart|logs]";
    exit 1;
}

sub health() {
    my $ok = 0;
    my $fail = 0;

    for @nodes -> $node {
        my $url = "http://$node/health";
        my $resp = try HTTP::UserAgent.new.get($url, :$timeout);
        if $resp && $resp.is-success {
            say "  OK    $node";
            $ok++;
        } else {
            say "  FAIL  $node";
            $fail++;
        }
    }

    say "--- $ok OK / $fail FAIL";
    exit 0 if $fail == 0;
    exit 1;
}

sub restart() {
    for @nodes -> $node {
        say "Restarting $node...";
        my $url = "http://$node/admin/restart";
        my $resp = try HTTP::UserAgent.new.post($url, :$timeout);
        unless $resp && $resp.is-success {
            say "  WARNING: $node did not respond";
        }
    }
}

sub logs(Str $node = @nodes[0]) {
    say "Streaming logs from $node (Ctrl+C to stop)...";
    my $ua = HTTP::UserAgent.new(:timeout($timeout));
    my $resp = $ua.get("http://$node/logs/stream", :stream);
    if $resp && $resp.is-success {
        my $buf = $resp.body;
        while $buf {
            print $buf.decode;
            $buf = $resp.body;
        }
    } else {
        say "Error: Could not connect to $node/logs/stream";
        exit 1;
    }
}

sub MAIN(Str $cmd = 'health', Str $arg = '') {
    given $cmd {
        when 'health'  { health() }
        when 'restart' { restart() }
        when 'logs'    { logs($arg) }
        default        { usage() }
    }
}
