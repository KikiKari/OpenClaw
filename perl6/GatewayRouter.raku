#!/usr/bin/env raku
# abstraction-provenance: {"artifact_sha256": "f3cffdbbc6f69bc660192194c09c95dac733681f64e0a57242cf72019ed63c08", "source_sha256": "892119212006951803be1acaf07f1b8a5e812a5dea30f1b780f9d1d935ea8b4f", "target_language": "perl6"}
# GatewayRouter.fs — portiert nach perl6
# Quelle: fsharp, OpenClaw@main:examples/GatewayRouter.fs
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# OpenClaw gateway router — upstream node selection (port of nginx-gateway)
my @nodes = <gateway1.openclaw.internal gateway2.openclaw.internal>;

sub get-node() {
    return @nodes.pick;
}

# Main execution
say "OpenClaw routing to: " ~ get-node();
exit 0;
