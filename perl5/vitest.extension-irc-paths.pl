# abstraction-provenance: {"artifact_sha256": "d8b342669a2ceef50afa8f3a1d52ca881475c2b3c980f24136fd5966022eae61", "source_sha256": "6c4c4160b15a30334ba197a8f9f6b0cc2243510e5ba3e1c532b844a548222a16", "target_language": "perl5"}
# vitest.extension-irc-paths.mjs — portiert nach perl5
# Quelle: javascript, Manager: vitest.extension-irc-paths.mjs
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;

our $EXTENSION_IRC_TEST_ROOTS = ["extensions/irc"];

sub is_irc_extension_root {
    my ($root) = @_;
    return 1 if grep { $_ eq $root } @$EXTENSION_IRC_TEST_ROOTS;
    return 0;
}

1;
