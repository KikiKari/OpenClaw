#!/usr/bin/env bash
# abstraction-provenance: {"artifact_sha256": "c965c67186bd7fde6ec884a4d7f4f2f9cab82f8524a4a925ff9b046b2b38018a", "source_sha256": "b8fa852757ea26959778992a4985b2fc0a35da72b550692b444ccd669260f014", "target_language": "shell"}
# child.js — portiert nach shell
# Quelle: javascript, Manager: child.js
# Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

echo "ready"

keep_alive() {
  while true; do
    sleep 1
  done
}

shutdown() {
  kill -TERM "$$"
}

trap shutdown SIGTERM
trap shutdown SIGINT

keep_alive &
keep_alive_pid=$!

wait "$keep_alive_pid"
exit 0
