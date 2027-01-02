#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "b9c7b61b17a297b8120047481aebe4da5ffe130883bbe2a004a05451732ac8b8", "source_sha256": "652cc0d8bd4a6ccdf1742ad23a13afb44d0f2a151fb8fcddc035b8d682166ab4", "target_language": "perl5"}
# regex.py — portiert nach perl5
# Quelle: python, Manager: regex.py
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;

my $REGEX = qr[\x{A0}\x{1680} \x{2000}-\x{200A}\x{2028}\x{2029}\x{202F}\x{205F}\x{3000}]s;
