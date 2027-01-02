#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "1be495c013380a694bec74108ce46ff2f80787fc861b8d2fa830d53464a2af0e", "source_sha256": "aa67f29c7f3ab14acadb3b50dfdc01a3cba1e787603c25ae49b36deaae886831", "target_language": "perl5"}
# redmi-node-pair.sh — portiert nach perl5
# Quelle: shell, Manager: redmi-node-pair.sh
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;

use constant OPENCLAW_GATEWAY_TOKEN => 'ea2d5990baf1cdb7e54c4d7c15fd2a1846ff98c9b741c1e5';

sub main {
    my $token = OPENCLAW_GATEWAY_TOKEN;

    my @args = (
        'openclaw',
        'node',
        'run',
        '--host', '100.64.80.9',
        '--port', '18790',
        '--display-name', 'redmi-note-11s',
        '--auth-from-env',
    );

    my $cmd = join ' ', @args;
    print $cmd, "\n";

    exec @args;
}

main();
