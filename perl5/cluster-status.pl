#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "159294e27bfe3e3651d08551fd134d324bdb20c2ba02878d6b235acd98eeb126", "source_sha256": "4014e0481a6bcdf0b187f24f14803d9cc8965cd80dd501cbf5b9be069c10712a", "target_language": "perl5"}
# cluster-status.rb — portiert nach perl5
# Quelle: ruby, OpenClaw@main:examples/cluster-status.rb
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use HTTP::Tiny;
use JSON::PP;

my $nodes_env = $ENV{'OPENCLAW_NODES'} // 'localhost:8080,localhost:8081';
my @NODES = split(',', $nodes_env);

sub check_node {
    my ($host, $port) = @_;
    $port //= '8080';

    my $http = HTTP::Tiny->new(
        timeout => 3
    );

    eval {
        my $response = $http->get("http://$host:$port/health");
        if ($response->{success}) {
            return {
                node   => "$host:$port",
                status => $response->{status},
                ok     => $response->{status} == 200
            };
        } else {
            return {
                node   => "$host:$port",
                status => $response->{status},
                ok     => 0,
                error  => $response->{content}
            };
        }
    };
    if ($@) {
        return {
            node   => "$host:$port",
            status => 0,
            ok     => 0,
            error  => $@->{"message"} // "$@"
        };
    }
}

my @results;
for my $n (@NODES) {
    my ($h, $p) = split(':', $n);
    push @results, check_node($h, $p);
}

for my $r (@results) {
    my $icon = $r->{ok} ? '✓' : '✗';
    print "$icon $r->{node} — $r->{status}\n";
}
