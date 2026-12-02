#!/usr/bin/env bash
# abstraction-provenance: {"artifact_sha256": "e5ead46bfe4d374d50542251ed74878468dae9335532935f0b1865be5695a2c5", "source_sha256": "fbc9b14bbbce757360e6c05c67a411915546ad6a7c5efed935526475c756207b", "target_language": "shell"}
# batch_state.py — portiert nach shell
# Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_state.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# Durable gateway-side batch and per-attempt records for Actions requests.
#
# This module does not submit jobs or publish their results. A submitted attempt
# is never automatically claimed for execution again after process interruption.

# SQLite database file path - using same default as Python's observation_queue.connect()
DB_FILE="${OBSERVATION_DB:-/tmp/observation.db}"

# Initialize database tables
initialize() {
    local db_file="$1"
    sqlite3 "$db_file" <<'EOF'
CREATE TABLE IF NOT EXISTS actions_batches (
    run_id INTEGER NOT NULL, run_attempt INTEGER NOT NULL, workflow_sha TEXT NOT NULL,
    artifact_id INTEGER NOT NULL, request_json TEXT NOT NULL, request_sha256 TEXT NOT NULL,
    created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL,
    PRIMARY KEY (run_id, run_attempt));

CREATE TABLE IF NOT EXISTS actions_batch_jobs (
    run_id INTEGER NOT NULL, run_attempt INTEGER NOT NULL, job_id TEXT NOT NULL,
    attempt_id TEXT NOT NULL, request_json TEXT NOT NULL, request_sha256 TEXT NOT NULL,
    status TEXT NOT NULL, result_json TEXT, updated_at INTEGER NOT NULL,
    PRIMARY KEY (run_id, run_attempt, job_id),
    UNIQUE (attempt_id));

CREATE TABLE IF NOT EXISTS actions_batch_releases (
    run_id INTEGER NOT NULL, run_attempt INTEGER NOT NULL, job_id TEXT NOT NULL,
    attempt_id TEXT NOT NULL, released_at INTEGER NOT NULL,
    PRIMARY KEY (run_id, run_attempt, job_id));
EOF
}

# Generate canonical JSON representation and SHA256 hash
canonical() {
    local value="$1"
    local temp_dir
    temp_dir=$(mktemp -d)
    local json_file="$temp_dir/input.json"
    local sorted_file="$temp_dir/sorted.json"
    
    echo "$value" > "$json_file"
    
    # Use jq to create canonical JSON (sorted keys, no extra whitespace)
    jq -cS . "$json_file" > "$sorted_file"
    
    local text
    text=$(cat "$sorted_file")
    local digest
    digest=$(echo -n "$text" | sha256sum | cut -d' ' -f1)
    
    echo "$text|$digest"
    rm -rf "$temp_dir"
}

# Record an already-validated artifact once; mismatched repeats fail
register_batch() {
    local manifest="$1"
    
    local result
    result=$(canonical "$manifest")
    local payload="${result%|*}"
    local digest="${result##*|}"
    
    local now
    now=$(date +%s)
    
    initialize "$DB_FILE"
    
    # Check if batch already exists
    local existing_digest
    existing_digest=$(sqlite3 "$DB_FILE" "SELECT request_sha256 FROM actions_batches WHERE run_id=$(echo "$manifest" | jq -r '.run_id') AND run_attempt=$(echo "$manifest" | jq -r '.run_attempt')")

    if [ -n "$existing_digest" ]; then
        if [ "$existing_digest" != "$digest" ]; then
            echo "conflicting batch for workflow attempt" >&2
            return 1
        fi
        return 2  # Already exists but no conflict
    fi
    
    # Insert new batch
    sqlite3 "$DB_FILE" "INSERT INTO actions_batches VALUES ($(echo "$manifest" | jq -r '.run_id'),$(echo "$manifest" | jq -r '.run_attempt'),'$(echo "$manifest" | jq -r '.workflow_sha')',$(echo "$manifest" | jq -r '.artifact_id'),'$payload','$digest',$now,$now)"
    return 0
}

# Persist a fully constructed job before any possible node submission
register_job() {
    local run_id="$1"
    local run_attempt="$2"
    local job="$3"
    
    # Validate job structure
    if ! echo "$job" | jq -e 'type=="object"' >/dev/null; then
        echo "job and attempt identity required" >&2
        return 1
    fi
    
    if ! echo "$job" | jq -e '.job_id|type=="string"' >/dev/null; then
        echo "job and attempt identity required" >&2
        return 1
    fi
    
    if ! echo "$job" | jq -e '.attempt_id|type=="string"' >/dev/null; then
        echo "job and attempt identity required" >&2
        return 1
    fi
    
    local result
    result=$(canonical "$job")
    local payload="${result%|*}"
    local digest="${result##*|}"
    
    local now
    now=$(date +%s)
    
    initialize "$DB_FILE"
    
    # Check if batch exists
    local batch_exists
    batch_exists=$(sqlite3 "$DB_FILE" "SELECT 1 FROM actions_batches WHERE run_id=$run_id AND run_attempt=$run_attempt")
    
    if [ -z "$batch_exists" ]; then
        echo "batch not registered" >&2
        return 1
    fi
    
    # Check if job already exists
    local existing_row
    existing_row=$(sqlite3 "$DB_FILE" "SELECT request_sha256 FROM actions_batch_jobs WHERE run_id=$run_id AND run_attempt=$run_attempt AND job_id='$(echo "$job" | jq -r '.job_id')'")
    
    if [ -n "$existing_row" ]; then
        if [ "$existing_row" != "$digest" ]; then
            echo "conflicting job identity" >&2
            return 1
        fi
        return 2  # Already exists but no conflict
    fi
    
    # Insert new job
    sqlite3 "$DB_FILE" "INSERT INTO actions_batch_jobs VALUES ($run_id,$run_attempt,'$(echo "$job" | jq -r '.job_id')','$(echo "$job" | jq -r '.attempt_id')','$payload','$digest','pending',NULL,$now)"
    return 0
}

# Persist a pre-submission terminal failure with no node cleanup due
register_excluded() {
    local run_id="$1"
    local run_attempt="$2"
    local job="$3"
    
    # Validate exclusion reason
    local reason
    reason=$(echo "$job" | jq -r '.excluded_reason // empty')
    
    case "$reason" in
        source_contains_credentials|source_too_large|source_invalid_utf8|source_target_ineligible|source_empty)
            ;;
        *)
            echo "invalid pre-submission exclusion" >&2
            return 1
            ;;
    esac
    
    if ! echo "$job" | jq -e '.job_id|type=="string"' >/dev/null; then
        echo "invalid pre-submission exclusion" >&2
        return 1
    fi
    
    if ! echo "$job" | jq -e '.attempt_id|type=="string"' >/dev/null; then
        echo "invalid pre-submission exclusion" >&2
        return 1
    fi
    
    local result
    result=$(canonical "$job")
    local payload="${result%|*}"
    local digest="${result##*|}"
    
    local now
    now=$(date +%s)
    
    initialize "$DB_FILE"
    
    # Check if batch exists
    local batch_exists
    batch_exists=$(sqlite3 "$DB_FILE" "SELECT 1 FROM actions_batches WHERE run_id=$run_id AND run_attempt=$run_attempt")
    
    if [ -z "$batch_exists" ]; then
        echo "batch not registered" >&2
        return 1
    fi
    
    # Check existing job
    local existing_status_and_digest
    existing_status_and_digest=$(sqlite3 "$DB_FILE" "SELECT request_sha256,status FROM actions_batch_jobs WHERE run_id=$run_id AND run_attempt=$run_attempt AND job_id='$(echo "$job" | jq -r '.job_id')'")
    
    if [ -n "$existing_status_and_digest" ]; then
        local existing_digest
        local existing_status
        IFS='|' read -r existing_digest existing_status <<< "$existing_status_and_digest"
        
        if [ "$existing_digest,$existing_status" != "$digest,failed" ]; then
            echo "conflicting excluded job" >&2
            return 1
        fi
    else
        sqlite3 "$DB_FILE" "INSERT INTO actions_batch_jobs VALUES ($run_id,$run_attempt,'$(echo "$job" | jq -r '.job_id')','$(echo "$job" | jq -r '.attempt_id')','$payload','$digest','failed',NULL,$now)"
    fi
    
    # Insert release record
    sqlite3 "$DB_FILE" "INSERT OR IGNORE INTO actions_batch_releases VALUES ($run_id,$run_attempt,'$(echo "$job" | jq -r '.job_id')','$(echo "$job" | jq -r '.attempt_id')',$now)"
    return 0
}

# Atomically mark a pending job submitted before contacting the node
claim_job() {
    local run_id="$1"
    local run_attempt="$2"
    local job_id="$3"
    
    local now
    now=$(date +%s)
    
    initialize "$DB_FILE"
    
    # Update job status to submitted
    local changed
    changed=$(sqlite3 "$DB_FILE" "UPDATE actions_batch_jobs SET status='submitted', updated_at=$now WHERE run_id=$run_id AND run_attempt=$run_attempt AND job_id='$job_id' AND status='pending'; SELECT changes()")
    
    if [ "$changed" -eq 0 ]; then
        return 1  # No rows updated
    fi
    
    # Retrieve job data
    local request_json
    request_json=$(sqlite3 "$DB_FILE" "SELECT request_json FROM actions_batch_jobs WHERE run_id=$run_id AND run_attempt=$run_attempt AND job_id='$job_id'")
    
    echo "$request_json"
    return 0
}

# Get job information
get_job() {
    local run_id="$1"
    local run_attempt="$2"
    local job_id="$3"
    
    initialize "$DB_FILE"
    
    # Query job details with release status
    local query_result
    query_result=$(sqlite3 "$DB_FILE" "SELECT status,request_json,result_json,EXISTS (SELECT 1 FROM actions_batch_releases r WHERE r.run_id=j.run_id AND r.run_attempt=j.run_attempt AND r.job_id=j.job_id AND r.attempt_id=j.attempt_id) FROM actions_batch_jobs j WHERE run_id=$run_id AND run_attempt=$run_attempt AND job_id='$job_id'")
    
    if [ -z "$query_result" ]; then
        return 1  # Job not found
    fi
    
    # Parse the result
    local status
    local request_json
    local result_json
    local released
    IFS='|' read -r status request_json result_json released <<< "$query_result"
    
    # Build JSON response
    local response="{\"status\":\"$status\",\"job\":$request_json"
    
    if [ "$result_json" != "" ] && [ "$result_json" != "NULL" ]; then
        response="$response,\"result\":$result_json"
    else
        response="$response,\"result\":null"
    fi
    
    if [ "$released" = "1" ]; then
        response="$response,\"released\":true}"
    else
        response="$response,\"released\":false}"
    fi
    
    echo "$response"
    return 0
}

# Record node cleanup only for the persisted terminal attempt
record_release() {
    local run_id="$1"
    local run_attempt="$2"
    local job_id="$3"
    local attempt_id="$4"
    
    local now
    now=$(date +%s)
    
    initialize "$DB_FILE"
    
    # Get current job status and attempt_id
    local row_data
    row_data=$(sqlite3 "$DB_FILE" "SELECT status,attempt_id FROM actions_batch_jobs WHERE run_id=$run_id AND run_attempt=$run_attempt AND job_id='$job_id'")
    
    if [ -z "$row_data" ]; then
        echo "release does not match terminal attempt" >&2
        return 1
    fi
    
    local current_status
    local current_attempt_id
    IFS='|' read -r current_status current_attempt_id <<< "$row_data"
    
    if [[ ! "$current_status" =~ ^(completed|failed)$ ]] || [ "$current_attempt_id" != "$attempt_id" ]; then
        echo "release does not match terminal attempt" >&2
        return 1
    fi
    
    # Insert release record
    sqlite3 "$DB_FILE" "INSERT OR IGNORE INTO actions_batch_releases VALUES ($run_id,$run_attempt,'$job_id','$attempt_id',$now)"
    return 0
}

# Bind a terminal result to the original attempt, never a replacement
record_outcome() {
    local run_id="$1"
    local run_attempt="$2"
    local job_id="$3"
    local attempt_id="$4"
    local status="$5"
    local result="${6:-}"  # Optional parameter
    
    # Validate status
    case "$status" in
        completed|failed|unknown)
            ;;
        *)
            echo "invalid terminal status" >&2
            return 1
            ;;
    esac
    
    # Validate result based on status
    if [ "$status" = "completed" ] && [ -z "$result" ]; then
        echo "completed attempt requires a result" >&2
        return 1
    fi
    
    if [ "$status" != "completed" ] && [ -n "$result" ]; then
        echo "only completed attempts have results" >&2
        return 1
    fi
    
    local serialized=""
    if [ -n "$result" ]; then
        serialized=$(canonical "$result" | cut -d'|' -f1)
    fi
    
    local now
    now=$(date +%s)
    
    initialize "$DB_FILE"
    
    # Get current job data
    local row_data
    row_data=$(sqlite3 "$DB_FILE" "SELECT status,result_json,request_json FROM actions_batch_jobs WHERE run_id=$run_id AND run_attempt=$run_attempt AND job_id='$job_id' AND attempt_id='$attempt_id'")
    
    if [ -z "$row_data" ]; then
        echo "unknown attempt" >&2
        return 1
    fi
    
    local current_status
    local current_result_json
    local request_json
    IFS='|' read -r current_status current_result_json request_json <<< "$row_data"
    
    # Check if already recorded
    if [ "$current_status" = "$status" ] && [ "$current_result_json" = "$serialized" ]; then
        return 2  # No change needed
    fi
    
    # Validate state transition
    if [[ ! "$current_status" =~ ^(submitted|unknown)$ ]] || ( [ "$current_status" = "unknown" ] && [ "$status" = "unknown" ] ); then
        echo "invalid attempt transition" >&2
        return 1
    fi
    
    # Additional validation for completed status
    if [ "$status" = "completed" ]; then
        # Check result fields
        if [ "$(echo "$result" | jq -r '.status // empty')" != "ok" ]; then
            echo "result does not match submitted job" >&2
            return 1
        fi
        
        if ! echo "$result" | jq -e '.code|type=="string"' >/dev/null; then
            echo "result does not match submitted job" >&2
            return 1
        fi
        
        if [ -z "$(echo "$result" | jq -r '.code' | sed 's/^[[:space:]]*//' | sed 's/[[:space:]]*$//')" ]; then
            echo "result does not match submitted job" >&2
            return 1
        fi
        
        # Compare with original job
        local original_job
        original_job=$(echo "$request_json" | jq -r '.')
        
        for key in job_id selected_node target_language; do
            local orig_value
            local result_value
            orig_value=$(echo "$original_job" | jq -r ".$key // empty")
            result_value=$(echo "$result" | jq -r ".$key // empty")
            
            if [ "$orig_value" != "$result_value" ]; then
                echo "result does not match submitted job" >&2
                return 1
            fi
        done
    fi
    
    # Update job record
    sqlite3 "$DB_FILE" "UPDATE actions_batch_jobs SET status='$status',result_json=$(if [ -n "$serialized" ]; then echo "'$serialized'"; else echo "NULL"; fi),updated_at=$now WHERE run_id=$run_id AND run_attempt=$run_attempt AND job_id='$job_id' AND attempt_id='$attempt_id'"
    return 0
}

# Move only an unclaimed job; attempted or changed work is untouched
reassign_pending() {
    local run_id="$1"
    local run_attempt="$2"
    local job_id="$3"
    local node="$4"
    local device_id="$5"
    
    # Validate inputs
    if [ -z "$node" ] || [ -z "$device_id" ]; then
        echo 'invalid node identity' >&2
        return 1
    fi
    
    initialize "$DB_FILE"
    
    # Get job data
    local row_data
    row_data=$(sqlite3 "$DB_FILE" "SELECT status,request_json,request_sha256 FROM actions_batch_jobs WHERE run_id=$run_id AND run_attempt=$run_attempt AND job_id='$job_id'")
    
    if [ -z "$row_data" ]; then
        return 1  # Job not found
    fi
    
    local current_status
    local request_json
    local request_sha256
    IFS='|' read -r current_status request_json request_sha256 <<< "$row_data"
    
    if [ "$current_status" != "pending" ]; then
        return 1  # Not pending
    fi
    
    # Verify job integrity
    local result
    result=$(canonical "$request_json")
    local computed_digest
    computed_digest=$(echo "$result" | cut -d'|' -f2)
    
    if [ "$computed_digest" != "$request_sha256" ]; then
        echo 'persisted job integrity mismatch' >&2
        return 1
    fi
    
    # Modify job with new node info
    local job
    job=$(echo "$request_json" | jq ".selected_node=\"$node\" | .selected_device_id=\"$device_id\"")
    
    result=$(canonical "$job")
    local payload
    local digest
    payload=$(echo "$result" | cut -d'|' -f1)
    digest=$(echo "$result" | cut -d'|' -f2)
    
    local now
    now=$(date +%s)
    
    # Update job if still pending and unchanged
    local changed
    changed=$(sqlite3 "$DB_FILE" "UPDATE actions_batch_jobs SET request_json='$payload',request_sha256='$digest',updated_at=$now WHERE run_id=$run_id AND run_attempt=$run_attempt AND job_id='$job_id' AND status='pending' AND request_sha256='$request_sha256'; SELECT changes()")
    
    if [ "$changed" -eq 1 ]; then
        echo "$job"
        return 0
    else
        return 1
    fi
}
