#!/usr/bin/env raku
# abstraction-provenance: {"artifact_sha256": "0f91b89d84b6629c4e9c8db90d8ef06e37bb034f87c4b1d205c0ce2916f80069", "source_sha256": "ec46d2422a1951b63649349b697bfc9daa2ecb303d4ee7467faac94de87c4ab8", "target_language": "perl6"}
# cluster-health.pl — portiert nach perl6
# Quelle: perl5, OpenClaw@main:examples/cluster-health.pl
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# OpenClaw Cluster Health Summary (Raku port)

# Define node statuses as a hash mapping node names to HTTP status codes
my %status = (
    node1 => 200,
    node2 => 200,
    node3 => 503,
    node4 => 200
);

# Report function prints each node's status
sub report() {
    for %status.kv -> $node, $code {
        say "node $node -> HTTP $code";
    }
}

# Availability function calculates the percentage of nodes with status 200
sub availability() returns Int {
    my @all = %status.keys;
    my @ok = %status.grep({ .value == 200 }).keys;
    my $total = @all.elems;
    my $ok-count = @ok.elems;
    return ($ok-count * 100) div $total;
}

# Main function orchestrates the reporting and availability calculation
sub MAIN() {
    report();
    my $percent = availability();
    say "cluster availability: $percent %";
}
