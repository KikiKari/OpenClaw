#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "00fc854daba1731bfbbeda0feb16b0f2793385ff2229205a03741a05af89f8bc", "source_sha256": "6da2ae66917d8b555cc83f4ac75518a06847a1958663a861ccc73ef6b1bf7242", "target_language": "perl5"}
# import-three-supplied-secrets.py — portiert nach perl5
# Quelle: python, Manager: import-three-supplied-secrets.py
# Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;

use JSON::PP;
use constant NAMES => ('VECTEEZY_API', 'AIRTABLE_KEY', 'FIGMA_API');

my $env = {};
for my $name (NAMES) {
    $env->{$name} = $ENV{"IMPORT_" . $name};
}

if (grep { !$env->{$_} } NAMES) {
    exit 'A supplied value is missing; nothing imported.';
}

my $payload = '';
for my $name (NAMES) {
    $payload .= $name . '=' . JSON::PP::encode($env->{$name}) . "\n";
}

my $result = `openclaw secrets store import --from - --kind secret --yes`;
if ($? == -1) {
    die "Import failed; values withheld.\n";
}
my $status = $? >> 8;
if ($status) {
    die "Import failed; values withheld.\n";
}

print "Imported: " . join(', ', NAMES) . "\n";
