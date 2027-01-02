#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "e3cd651709c9b4e8cad77feaec7ffd29c1b7af0104cadd222d0ba81d8aaa78de", "source_sha256": "6ef416bd8f0212c186dc36bed14828101b2debd92e57b2d19afadd5b131581f0", "target_language": "perl5"}
# run_sync_agent.rb — portiert nach perl5
# Quelle: ruby, Manager: run_sync_agent.rb
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;

# The downstream sync agent is Python; preserve its source path and arguments.
my $launcher = <<'PYTHON';
  import sys
  src = "/workspace/skills/clawhub-git-sync-agent/scripts/sync_agent.py"
  sys.path.insert(0, "/workspace/scripts")
  with open(src) as stream:
      code = stream.read().replace("/home/openclaw/.openclaw/workspace", "/workspace")
  sys.argv = [src] + sys.argv[1:]
  exec(compile(code, src, "exec"), {"__name__": "__main__", "__file__": src})
PYTHON

exec('python3', '-c', $launcher, @ARGV);
