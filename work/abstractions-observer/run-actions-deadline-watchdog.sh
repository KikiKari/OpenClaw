#!/usr/bin/env bash
set -euo pipefail
set -a
. /home/openclaw/.openclaw/.env
set +a
exec flock -n /home/openclaw/.openclaw/workspace/db/actions-deadline-watchdog.lock /usr/bin/python3 /home/openclaw/.openclaw/workspace/work/abstractions-observer/actions_deadline_watchdog.py
