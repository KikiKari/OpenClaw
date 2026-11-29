#!/usr/bin/env bash
set -euo pipefail

set -a
. /home/openclaw/.openclaw/.env
set +a

export OPENCLAW_WORKSPACE=/home/openclaw/.openclaw/workspace
exec /usr/bin/python3 /home/openclaw/.openclaw/workspace/work/abstractions-observer/abstractions_observer.py
