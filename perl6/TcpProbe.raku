#!/usr/bin/env raku
# abstraction-provenance: {"artifact_sha256": "770b002a3201befcbb237634ce29289394570e018f0b03f185e862ef03f4bf22", "source_sha256": "c2b5c6193e772e1d85d1d38851933adae8efc85d22a8077ad5708434a5d6ad51", "target_language": "perl6"}
# TcpProbe.fs — portiert nach perl6
# Quelle: fsharp, OpenClaw@main:examples/TcpProbe.fs
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# OpenClaw TCP port probe (Raku) — checks gateway nodes
sub probe($host, $port, $timeoutMs) {
    my $client = IO::Socket::INET.new(
        host => $host,
        port => $port,
        timeout => $timeoutMs / 1000
    );
    
    if $client {
        $client.close;
        return True;
    } else {
        return False;
    }
}

sub MAIN() {
    my @nodes = ("localhost", 8080), ("localhost", 8081);
    for @nodes -> ($host, $port) {
        my $status = probe($host, $port, 3000) ?? "OK  " !! "FAIL";
        say "$status $host:$port";
    }
}
