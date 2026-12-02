#!/bin/bash
# abstraction-provenance: {"artifact_sha256": "76c6c8ecc49001c28f37ceddc8ea68be53d6d98273679e43d1821ee608d9c236", "source_sha256": "adf9a4091a19615b849b1c683d30174e607981f4fc0b5a5274e9dafd064e4643", "target_language": "shell"}
# actions_batch_wakeup.py — portiert nach shell
# Quelle: python, OpenClaw@gateway1:work/abstractions-observer/actions_batch_wakeup.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# Wake the normal observer for active, undelivered Actions requests.

# Log function (rudimentary replacement for Python's logging)
log() {
    echo "actions-batch-wakeup: $*" >&2
}

# Function to check pending requests
pending() {
    local token="$1"
    # Discover requests using GitHub API
    local discovered
    discovered=$(discover "$token")
    
    # Process each request to check if it's pending
    echo "$discovered" | jq -c 'map(select(.run_id and .run_attempt))' | while read -r req; do
        local run_id run_attempt
        run_id=$(echo "$req" | jq -r '.run_id')
        run_attempt=$(echo "$req" | jq -r '.run_attempt')
        
        # Check database for existing confirmed result
        if ! sqlite3 "$DB_PATH" "SELECT 1 FROM actions_result_outbox WHERE run_id='$run_id' AND run_attempt='$run_attempt' AND status_confirmed=1;" | grep -q .; then
            echo "$req"
        fi
    done
}

# Discover function (placeholder - would need actual implementation)
discover() {
    local token="$1"
    # This should query the GitHub API for workflow runs
    # For now we'll simulate with a placeholder response
    cat <<EOF
[
  {"run_id": "12345", "run_attempt": "1"},
  {"run_id": "12346", "run_attempt": "2"}
]
EOF
}

# Main wake function
wake() {
    local token="$1"
    
    # Get pending requests
    local requests
    requests=$(pending "$token")
    
    # If no requests, return early
    if [ -z "$requests" ] || [ "$requests" = "[]" ]; then
        echo "not_needed"
        return 0
    fi
    
    # Start the systemd service
    if systemctl --user start --no-block openclaw-actions-batch-observer.service; then
        echo "requested"
    else
        log "ERROR: observer_wakeup_failed"
        return 1
    fi
}

# Set default DB path or use environment variable
DB_PATH="${ACTIONS_DB_PATH:-/var/lib/actions/results.db}"

# Initialize database table if needed
initialize_db() {
    sqlite3 "$DB_PATH" <<EOF
CREATE TABLE IF NOT EXISTS actions_result_outbox (
    run_id TEXT,
    run_attempt TEXT,
    status_confirmed INTEGER DEFAULT 0
);
EOF
}

# Call initialization
initialize_db

# Execute main function with provided arguments
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    wake "$@"
fi
