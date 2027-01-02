# abstraction-provenance: {"artifact_sha256": "aaee863661dc303ebc56ae0850c2120dfca09c85e9007d876b12b9748b329d1c", "source_sha256": "6311bd085b19434d282ead35f0b055e53b05f43d6087db6b9181209b821b14ec", "target_language": "perl5"}
# expandToHashMap.js — portiert nach perl5
# Quelle: javascript, Manager: expandToHashMap.js
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;

sub expand_to_hash_map {
    my ($value, $keys) = @_;

    my %hash_map;

    for my $key (@$keys) {
        $hash_map{$key} = $value;
    }

    return \%hash_map;
}

1;
