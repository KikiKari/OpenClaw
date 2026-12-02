#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "2cf75beb61e1f866a631826cf136dc6756ec86a9dc4a6f359ca949e93deeba49", "source_sha256": "892119212006951803be1acaf07f1b8a5e812a5dea30f1b780f9d1d935ea8b4f", "target_language": "perl5"}
# GatewayRouter.fs — portiert nach perl5
# Quelle: fsharp, OpenClaw@main:examples/GatewayRouter.fs
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;

# OpenClaw gateway router — upstream node selection (port of nginx-gateway)
my @nodes = ("gateway1.openclaw.internal", "gateway2.openclaw.internal");

sub get_node {
    my $index = int(rand(scalar(@nodes)));
    return $nodes[$index];
}

print "OpenClaw routing to: " . get_node() . "\n";

exit 0;
