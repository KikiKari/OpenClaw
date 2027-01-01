#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "e3af635cf58849cb705a74e4e1bd9c0a8f37cbd064815d5b15d9d23518cc03fe", "source_sha256": "92c640ef6b4506727499f1187d3ecbb5ddca8bdcb76a1382234fb6a99203461a", "target_language": "perl5"}
# segment.go — portiert nach perl5
# Quelle: go, Manager: segment.go
# Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;

package Segment;

sub new {
    my ($class, %args) = @_;

    return bless {
        Start      => exists $args{Start}      ? $args{Start}      : 0,
        Stop       => exists $args{Stop}       ? $args{Stop}       : 0,
        Text       => exists $args{Text}       ? $args{Text}       : '',
        TextHash   => exists $args{TextHash}   ? $args{TextHash}   : '',
        SegmentID  => exists $args{SegmentID}  ? $args{SegmentID}  : '',
        Translated => exists $args{Translated} ? $args{Translated} : '',
        CacheKey   => exists $args{CacheKey}   ? $args{CacheKey}   : '',
    }, $class;
}

1;
