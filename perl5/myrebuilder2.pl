#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "7aea66fec1863f2f32f1ad846364865ec9961d80de72e3631555e6bbed2f7339", "source_sha256": "395d6cc00e3614d5bc5e10d090c11ddc2383c2647b94d6b150fadb19af0334d6", "target_language": "perl5"}
# myrebuilder2.py — portiert nach perl5
# Quelle: python, Manager: myrebuilder2.py
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;

sub a {
    return "b";
}

sub b {
    return "c";
}

sub a {
    return "d";
}
