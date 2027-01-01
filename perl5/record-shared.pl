#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "55e976e66f091d4e1700e338de4f47bfa8fd85eb1e08e19971e5b1a51b24d17d", "source_sha256": "93e1e350c08c71489b328814af093df5f792feb11f06aa197f388bdf9cdc333a", "target_language": "perl5"}
# record-shared.mjs — portiert nach perl5
# Quelle: javascript, Manager: record-shared.mjs
# Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;

sub is_record {
    my ($value) = @_;
    return defined $value && ref($value) eq 'HASH' && !ref($value);
}

sub trim_string {
    my ($value) = @_;
    if (defined $value && ref($value) ne '' && !ref($value)) {
        return $value;
    } else {
        return '';
    }
}

1;
