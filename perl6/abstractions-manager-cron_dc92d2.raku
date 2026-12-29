#!/usr/bin/env raku
# abstraction-provenance: {"artifact_sha256": "409b15e23349ce08ba10b78e2c4add12e22f4aef4e7d866419ffa7f96ec12d29", "source_sha256": "dc92d263a4de2bfcfe000c77725080966bf593f19606aaea55eceb9a6e1286b5", "target_language": "perl6"}
# abstractions-manager-cron.sh — portiert nach perl6
# Quelle: shell, workspace@local:scripts/abstractions-manager-cron.sh
# Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

%*ENV<PATH> = '/home/openclaw/.local/bin:/usr/local/bin:/usr/bin:/bin';

my $script = q:to/BASH/;
set -eo pipefail

export PATH="/home/openclaw/.local/bin:/usr/local/bin:/usr/bin:/bin"

set -a
. /home/openclaw/.openclaw/.env
set +a

: "${OPENROUTER_API_KEY:?OPENROUTER_API_KEY fehlt}"
export GITHUB_TOKEN="${GITHUB_TOKEN:-${GH_TOKEN:-${GH_ACCESS_TOKEN:-}}}"

exec /usr/bin/flock --wait 900 \
  /home/openclaw/.openclaw/locks/abstractions-manager.lock \
  /usr/bin/python3 \
  /home/openclaw/.openclaw/workspace/skills/script-abstractions-manager/scripts/ABSTRACTIONS_MANAGER.py \
  "$@"
BASH

my $process = run '/usr/bin/bash', '-c', $script, 'abstractions-manager-cron', |@*ARGS;
exit $process.exitcode;
