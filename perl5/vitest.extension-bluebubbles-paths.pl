#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "df5cdba2f5eb3914f2c3d3b9e99f1632ecc29246611f2bc35c1666198df5aa76", "source_sha256": "43f77ac633dfede0da6f52a4c6193b33a3465a1e55bd7195f692c92923b09b75", "target_language": "perl5"}
# vitest.extension-bluebubbles-paths.mjs — portiert nach perl5
# Quelle: javascript, Manager: vitest.extension-bluebubbles-paths.mjs
# Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;

our @blue_bubbles_extension_test_roots = ('extensions/bluebubbles');

sub is_blue_bubbles_extension_root {
    my ($root) = @_;
    return 1 if grep { $_ eq $root } @blue_bubbles_extension_test_roots;
    return 0;
}

1;
