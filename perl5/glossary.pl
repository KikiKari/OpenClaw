#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "47fdcb07178d0847c2359b5555d169dc9c6788054460a80a57126b059377622e", "source_sha256": "969958657b3b071c8b5067af0ac0287ac68f3fbc6c5832a0339555e3a87d3357", "target_language": "perl5"}
# glossary.go — portiert nach perl5
# Quelle: go, workspace@local:skills/github-clones/openclaw/scripts/docs-i18n/glossary.go
# Erzeugt: 2026-12-06 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use JSON;
use File::Slurp;

sub GlossaryEntry {
    my ($source, $target) = @_;
    return {
        source => $source,
        target => $target,
    };
}

sub LoadGlossary {
    my ($path) = @_;
    my $data;
    eval {
        $data = read_file($path);
    };
    if ($@) {
        if ($@ =~ /No such file or directory/) {
            return (undef, undef);
        }
        return (undef, $@);
    }

    my $json = JSON->new->utf8;
    my $entries;
    eval {
        $entries = $json->decode($data);
    };
    if ($@) {
        return (undef, "glossary parse failed: $@");
    }

    return ($entries, undef);
}

1;
