#!/usr/bin/env raku
# abstraction-provenance: {"artifact_sha256": "5b2f48cdee827b2e1f3bff1ba48a25b6314198fd376b3809c780c1ca4de8a536", "source_sha256": "e45ad3f76644881e552858a435e133f2d7b303ae118b2ff872c4de7845436b6c", "target_language": "perl6"}
# ABSTRACTIONS_MANAGER.py — portiert nach perl6
# Quelle: python, OpenClaw@gateway2:ABSTRACTIONS_MANAGER.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

=begin pod
Kompatibilitätsstart für den kanonischen Abstractions Manager.
=end pod

use v6;

my $KANONISCHER-MANAGER = "/home/openclaw/.openclaw/workspace/abstractions/ABSTRACTIONS_MANAGER.py".IO;

if $*PROGRAM-NAME eq $*EXECUTABLE-NAME {
    unless $KANONISCHER-MANAGER.f {
        exit note "Kanonischer Abstractions Manager fehlt: $KANONISCHER-MANAGER";
    }
    run($*EXECUTABLE, '-S', $KANONISCHER-MANAGER);
}
