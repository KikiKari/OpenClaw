#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "0cc312e921627c8c0ff629b127888c1f649944101501e1e4e3e6833d07bcd174", "source_sha256": "eaf7c1b9d4ce662922c771188667edd2de81df1b7322f1413bed8305d21ccde2", "target_language": "perl5"}
# cli.js — portiert nach perl5
# Quelle: javascript, OpenClaw@gateway1:skills/model-usage/cli.js
# auch in: OpenClaw@gateway2:skills/model-usage/cli.js
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use lib '.';
require 'index.pl';
my $skill = ModelUsageSkill->new();
$skill->run(\@ARGV);
