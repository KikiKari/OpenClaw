#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "c8ff188ae902a08a83f06e112b83189dc2bc89377ef9550f9e6e911e9ff8051b", "source_sha256": "84c640eed06a92ae0d822d3e5039dd4c726d2afb59b5868908c73d1c5f2e19ea", "target_language": "perl5"}
# run_sync_agent.rb — portiert nach perl5
# Quelle: ruby, Manager: run_sync_agent.rb
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;

# abstraction-provenance: {"artifact_sha256": "9bbde44eb679081fd286daa1170ae0c7ebfce23013e64563dee5ab5804c6e03c", "source_sha256": "f0a06da41ce49899ff38006fbb000208dc616b2b3aa7114e02d1872712549a43", "target_language": "perl"}
# run_sync_agent.pl — portiert aus ruby
# Quelle: python, gateway-workspace
# Erzeugt: 2026-11-15 durch ABSTRACTIONS_MANAGER.py

# Launcher: führt sync_agent.py mit Container-Pfaden (/workspace) aus.
my $SRC = "/workspace/skills/clawhub-git-sync-agent/scripts/sync_agent.py";

# Füge /workspace/scripts zum Perl-Pfad hinzu
$ENV{PERL5LIB} = "/workspace/scripts" . ($ENV{PERL5LIB} ? ":" . $ENV{PERL5LIB} : "");

# Lese den Code aus der Datei
my $code = do { local $/; open my $fh, "<", $SRC or die $!; local $/; <$fh> };
$code =~ s{\Q/home/openclaw/.openclaw/workspace\E}{/workspace}g;

# Setze die Argumente: Ersetze das erste Argument durch den Skriptpfad
unshift @ARGV, $SRC;

# Führe den Python-Code aus
eval $code;
