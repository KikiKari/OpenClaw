#!/usr/bin/env raku
# abstraction-provenance: {"artifact_sha256": "cd294f7dab41f11251caadc0b593398af20d2e5b2e2a37f56a42ef57e8b530eb", "source_sha256": "9dae1ae02d88adc12af0be33e04a09bc63a03cbd30c5de42bce72544cac8891d", "target_language": "perl6"}
# GatewayConnector.java — portiert nach perl6
# Quelle: java, OpenClaw@main:examples/GatewayConnector.java
# Erzeugt: 2026-12-04 durch ABSTRACTIONS_MANAGER.py

use v6;

class GatewayConnector {
    has Str $!base-url;
    has Int  $!timeout = 5;

    method new(Str $base-url) {
        self.bless(:$base-url);
    }

    method !parse-url(Str $url) {
        my $m = $url ~~ /^ (https?) '://' (<-[ : / ]>+) [ ':' (\d+) ]? [ '/' (.+) ]? $/;
        die "Ungültige URL: $url" unless $m;
        my ($scheme, $host) = $m[0..1]».Str;
        my $port = $m[2].defined ?? $m[2].Int !! ($scheme eq 'https' ?? 443 !! 80);
        my $path = $m[3].defined ?? '/' ~ $m[3] !! '/';
        ($scheme, $host, $port, $path)
    }

    method !request(Str $method, Str $url --> Int) {
        my ($scheme, $host, $port, $path) = self!parse-url($url);
        die "TLS (https) wird von IO::Socket::INET nicht unterstützt: $url"
            if $scheme eq 'https';
        my $sock = IO::Socket::INET.new(:$host, :$port, :timeout($!timeout));
        $sock.print("$method $path HTTP/1.1\r\nHost: $host\r\nConnection: close\r\nUser-Agent: GatewayConnector\r\n\r\n");
        my $status-line = $sock.lines()[0];
        $sock.close();
        my $m = $status-line.defined
            ?? $status-line ~~ /^ 'HTTP/' \d+ '.' \d+ ' ' (\d+) [\s .+]?$/
            !! Nil;
        die "Ungültige Antwort: {$status-line // '(leer)'}" unless $m;
        $m[0].Int
    }

    method check-health(--> Int) {
        self!request('GET', $!base-url ~ '/health')
    }
}

sub MAIN(Str $url = 'http://localhost:8080') {
    my Int $status = GatewayConnector.new($url).check-health();
    say "Gateway $url -> HTTP $status";
}
