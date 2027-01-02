# abstraction-provenance: {"artifact_sha256": "78ce25a6ec9673bdee7d3634be8ed68be80e4f6b6e52bc5ed2030b35bd42f28d", "source_sha256": "3e8a6a6d16ffd3df4fa2b449086cad6cbc9a0ef6a39b09c0a7b660454c594d0f", "target_language": "perl5"}
# getAltLen.js — portiert nach perl5
# Quelle: javascript, Manager: getAltLen.js
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;

sub get_alt_len {
    my ($len) = @_;

    return 'height' if $len eq 'width';

    return 'width';
}

1;
