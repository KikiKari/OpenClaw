#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "3404a9d1abb5bef1dc61f0cad96beae0a95369bb65eff81c7f8a762bd9944ffa", "source_sha256": "c2b5c6193e772e1d85d1d38851933adae8efc85d22a8077ad5708434a5d6ad51", "target_language": "perl5"}
# TcpProbe.fs — portiert nach perl5
# Quelle: fsharp, OpenClaw@main:examples/TcpProbe.fs
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use IO::Socket::INET;

# OpenClaw TCP port probe (Perl) — checks gateway nodes
sub probe {
    my ($host, $port, $timeout_ms) = @_;
    my $client = IO::Socket::INET->new(
        PeerAddr => $host,
        PeerPort => $port,
        Proto    => 'tcp',
        Timeout  => $timeout_ms / 1000, # Perl uses seconds
    );
    if ($client) {
        close($client);
        return 1;
    } else {
        return 0;
    }
}

my @nodes = (
    ['localhost', 8080],
    ['localhost', 8081]
);

for my $node (@nodes) {
    my ($host, $port) = @$node;
    my $status = probe($host, $port, 3000) ? "OK  " : "FAIL";
    print "$status $host:$port\n";
}

exit(0);
