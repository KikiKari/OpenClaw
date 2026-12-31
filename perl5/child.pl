#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "4774f43cec9592954d755ae8d315511b8bcbddda55e9730acccddcc2b608533e", "source_sha256": "b8fa852757ea26959778992a4985b2fc0a35da72b550692b444ccd669260f014", "target_language": "perl5"}
# child.js — portiert nach perl5
# Quelle: javascript, Manager: child.js
# Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;

print "ready\n";

my $keep_alive = sub { };
my $keep_alive_timer = interval($keep_alive, 1000);

my $shutdown = sub {
    undef $keep_alive_timer;
    exit 0;
};

signal('SIGTERM', $shutdown);
signal('SIGINT', $shutdown);
