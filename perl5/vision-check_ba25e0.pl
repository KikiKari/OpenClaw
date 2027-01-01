#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "15a469a1c0faf8ba792af840f30f1c469bbaa20189d1223bb3a02ccda68881b6", "source_sha256": "ba25e0062f053531eb81db51a723bac0eba81b1baba5991a6851f1aeb7114dd7", "target_language": "perl5"}
# vision-check.html — portiert nach perl5
# Quelle: html, Manager: vision-check.html
# Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use File::Copy qw(copy);
use FindBin qw($RealBin);

my $output = shift @ARGV
    or die "Verwendung: $0 Zieldatei\n";

my $source = "$RealBin/vision-check.html";

-f $source
    or die "Quelldatei nicht gefunden: $source\n";

copy($source, $output)
    or die "Kann $output nicht schreiben: $!\n";
