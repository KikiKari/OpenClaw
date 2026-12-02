#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "dceffb3eb5d0ee8f3cd72747b9e3732befc92b232e3fb82d2783d853ca55af35", "source_sha256": "e45ad3f76644881e552858a435e133f2d7b303ae118b2ff872c4de7845436b6c", "target_language": "perl5"}
# ABSTRACTIONS_MANAGER.py — portiert nach perl5
# Quelle: python, OpenClaw@gateway2:ABSTRACTIONS_MANAGER.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use File::Spec;

# Kompatibilitaetseinstieg fuer den kanonischen Abstractions Manager.

my $KANONISCHER_MANAGER = '/home/openclaw/.openclaw/workspace/abstractions/ABSTRACTIONS_MANAGER.py';

if (! -f $KANONISCHER_MANAGER) {
    die "Kanonischer Abstractions Manager fehlt: $KANONISCHER_MANAGER\n";
}

do $KANONISCHER_MANAGER;
if ($@) {
    die "Fehler beim Ausfuehren des Skripts: $@";
}
