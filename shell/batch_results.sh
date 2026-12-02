#!/usr/bin/env bash
# abstraction-provenance: {"artifact_sha256": "b03c8260c422247b4292ea4e2cb326e10aa0779d9a8ff6fff353427a9b27eb6c", "source_sha256": "f33feebe4dabe04351b324235b781146d07d5be8d440981249c7bee83dc6d768", "target_language": "shell"}
# batch_results.py — portiert nach shell
# Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_results.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# Versioned, run-bound result envelopes for the Projects runner.

# Import equivalent functions
if ! command -v jq >/dev/null 2>&1; then
    echo "Error: jq is required but not installed" >&2
    exit 1
fi

# Function to canonicalize JSON data
canonical() {
    local input="$1"
    echo "$input" | jq -c 'walk(if type == "object" then with_entries(.value |= if type == "array" then sort else . end) else . end)' | \
    jq -c --sort-keys '.' | \
    sed 's/\\//g' | \
    tr -d '\n'
}

# Validate jobs function (stub - assuming this validates structure)
validate_jobs() {
    local jobs_data="$1"
    local count="$2"
    
    # Check if jobs is an array and matches count
    local jobs_count
    jobs_count=$(echo "$jobs_data" | jq '. | length')
    
    if [[ "$jobs_count" != "$count" ]]; then
        echo "Job count mismatch" >&2
        return 1
    fi
    
    # Additional validation can be added here as needed
}

# Build function
build() {
    local manifest="$1"
    local records="$2"
    
    # Validate jobs first
    local jobs_data count
    jobs_data=$(echo "$manifest" | jq -c '.jobs')
    count=$(echo "$manifest" | jq -r '.count')
    validate_jobs "$jobs_data" "$count"
    
    # Check record count matches job count
    local job_count record_count
    job_count=$(echo "$manifest" | jq '.jobs | length')
    record_count=$(echo "$records" | jq 'length')
    
    if [[ "$record_count" != "$job_count" ]]; then
        echo "batch result count mismatch" >&2
        return 1
    fi
    
    # Process each job and record pair
    local outputs="[]"
    local i=0
    
    while [[ $i -lt $job_count ]]; do
        local request record status job
        
        request=$(echo "$manifest" | jq -c ".jobs[$i]")
        record=$(echo "$records" | jq -c ".[$i]")
        
        # Check if record is a dictionary with valid status
        if ! echo "$record" | jq -e 'type == "object"' >/dev/null || \
           ! echo "$record" | jq -e '.status == "completed" or .status == "failed"' >/dev/null; then
            echo "batch has unresolved jobs" >&2
            return 1
        fi
        
        # Check if released is true
        if ! echo "$record" | jq -e '.released == true' >/dev/null; then
            echo "batch has unconfirmed releases" >&2
            return 1
        fi
        
        # Get job from record
        job=$(echo "$record" | jq -c '.job // {}')
        
        # Check job fields match request
        local job_id_match source_sha256_match source_lang_match target_lang_match
        job_id_match=$(echo "$request" | jq -r '.job_id') 
        source_sha256_match=$(echo "$request" | jq -r '.source_sha256')
        source_lang_match=$(echo "$request" | jq -r '.source_language')
        target_lang_match=$(echo "$request" | jq -r '.target_language')
        
        local job_job_id job_source_sha256 job_source_language job_target_language
        job_job_id=$(echo "$job" | jq -r '.job_id // ""')
        job_source_sha256=$(echo "$job" | jq -r '.source_sha256 // ""')
        job_source_language=$(echo "$job" | jq -r '.source_language // ""')
        job_target_language=$(echo "$job" | jq -r '.target_language // ""')
        
        if [[ "$job_job_id" != "$(echo "$request" | jq -r '.job_id')" ]] || \
           [[ "$job_source_sha256" != "$(echo "$request" | jq -r '.source_sha256')" ]] || \
           [[ "$job_source_language" != "$(echo "$request" | jq -r '.source_language')" ]] || \
           [[ "$job_target_language" != "$(echo "$request" | jq -r '.target_language')" ]]; then
            echo "result does not match request" >&2
            return 1
        fi
        
        # Create entry
        local entry
        entry=$(jq -n \
            --arg job_id "$(echo "$request" | jq -r '.job_id')" \
            --arg source_sha256 "$(echo "$request" | jq -r '.source_sha256')" \
            --arg target_language "$(echo "$request" | jq -r '.target_language')" \
            --arg status "$(echo "$record" | jq -r '.status')" \
            '{job_id: $job_id, source_sha256: $source_sha256, target_language: $target_language, status: $status}')
        
        # If completed, add additional fields
        if [[ "$(echo "$record" | jq -r '.status')" == "completed" ]]; then
            local result code selected_node attempt_id code_sha256
            
            result=$(echo "$record" | jq -c '.result // {}')
            code=$(echo "$result" | jq -r '.code // ""')
            
            # Validate result
            local result_status
            result_status=$(echo "$result" | jq -r '.status // ""')
            
            if [[ "$result_status" != "ok" ]] || [[ -z "$code" ]] || [[ -z "${code// }" ]]; then
                echo "invalid node result" >&2
                return 1
            fi
            
            # Check job-result consistency
            local result_job_id result_target_language result_selected_node
            result_job_id=$(echo "$result" | jq -r '.job_id // ""')
            result_target_language=$(echo "$result" | jq -r '.target_language // ""')
            result_selected_node=$(echo "$result" | jq -r '.selected_node // ""')
            
            local job_result_job_id job_result_target_language job_result_selected_node
            job_result_job_id=$(echo "$job" | jq -r '.job_id // ""')
            job_result_target_language=$(echo "$job" | jq -r '.target_language // ""')
            job_result_selected_node=$(echo "$job" | jq -r '.selected_node // ""')
            
            if [[ "$result_job_id" != "$job_result_job_id" ]] || \
               [[ "$result_target_language" != "$job_result_target_language" ]] || \
               [[ "$result_selected_node" != "$job_result_selected_node" ]]; then
                echo "invalid node result" >&2
                return 1
            fi
            
            # Calculate SHA256 of code
            selected_node=$(echo "$job" | jq -r '.selected_node')
            attempt_id=$(echo "$job" | jq -r '.attempt_id')
            
            code_sha256=$(echo -n "$code" | sha256sum | cut -d' ' -f1)
            
            # Update entry with additional fields
            entry=$(echo "$entry" | jq -c \
                --arg code "$code" \
                --arg code_sha256 "$code_sha256" \
                --arg selected_node "$selected_node" \
                --arg attempt_id "$attempt_id" \
                '. + {code: $code, code_sha256: $code_sha256, selected_node: $selected_node, attempt_id: $attempt_id}')
        fi
        
        # Add entry to outputs
        outputs=$(echo "$outputs" | jq -c ". + [$entry]")
        ((i++))
    done
    
    # Create final value object
    local run_id run_attempt workflow_sha
    run_id=$(echo "$manifest" | jq -r '.run_id')
    run_attempt=$(echo "$manifest" | jq -r '.run_attempt')
    workflow_sha=$(echo "$manifest" | jq -r '.workflow_sha')
    
    local value
    value=$(jq -n \
        --argjson version 1 \
        --arg run_id "$run_id" \
        --arg run_attempt "$run_attempt" \
        --arg workflow_sha "$workflow_sha" \
        --argjson results "$outputs" \
        '{version: $version, run_id: $run_id, run_attempt: $run_attempt, workflow_sha: $workflow_sha, results: $results}')
    
    # Return canonical form
    canonical "$value"
}

# Verify function
verify() {
    local data="$1"
    local manifest="$2"
    
    # Check if data is valid
    if [[ ${#data} -gt 104857600 ]]; then  # 100MB limit
        echo "invalid result envelope size" >&2
        return 1
    fi
    
    # Validate jobs first
    local jobs_data count
    jobs_data=$(echo "$manifest" | jq -c '.jobs')
    count=$(echo "$manifest" | jq -r '.count')
    validate_jobs "$jobs_data" "$count"
    
    # Parse JSON data
    local value
    value=$(echo "$data" | jq -c '.')
    
    # Check if value is a dictionary with correct keys
    local keys
    keys=$(echo "$value" | jq -r 'keys | sort | join(",")')
    if [[ "$keys" != "results,run_attempt,run_id,version,workflow_sha" ]]; then
        echo "invalid result envelope" >&2
        return 1
    fi
    
    # Check version and manifest fields
    local version run_id run_attempt workflow_sha
    version=$(echo "$value" | jq -r '.version')
    run_id=$(echo "$value" | jq -r '.run_id')
    run_attempt=$(echo "$value" | jq -r '.run_attempt')
    workflow_sha=$(echo "$value" | jq -r '.workflow_sha')
    
    local manifest_run_id manifest_run_attempt manifest_workflow_sha
    manifest_run_id=$(echo "$manifest" | jq -r '.run_id')
    manifest_run_attempt=$(echo "$manifest" | jq -r '.run_attempt')
    manifest_workflow_sha=$(echo "$manifest" | jq -r '.workflow_sha')
    
    if [[ "$version" != "1" ]] || \
       [[ "$run_id" != "$manifest_run_id" ]] || \
       [[ "$run_attempt" != "$manifest_run_attempt" ]] || \
       [[ "$workflow_sha" != "$manifest_workflow_sha" ]]; then
        echo "result run mismatch" >&2
        return 1
    fi
    
    # Check results count
    local results job_count result_count
    results=$(echo "$value" | jq -c '.results')
    job_count=$(echo "$manifest" | jq '.jobs | length')
    result_count=$(echo "$results" | jq 'length')
    
    if [[ "$result_count" != "$job_count" ]]; then
        echo "result count mismatch" >&2
        return 1
    fi
    
    # Validate each result
    local i=0
    while [[ $i -lt $job_count ]]; do
        local expected actual job_id source_sha256 target_language
        
        expected=$(echo "$manifest" | jq -c ".jobs[$i]")
        actual=$(echo "$results" | jq -c ".[$i]")
        
        # Check if actual is a dictionary
        if ! echo "$actual" | jq -e 'type == "object"' >/dev/null; then
            echo "result identity mismatch" >&2
            return 1
        fi
        
        # Check required fields
        job_id=$(echo "$actual" | jq -r '.job_id // ""')
        source_sha256=$(echo "$actual" | jq -r '.source_sha256 // ""')
        target_language=$(echo "$actual" | jq -r '.target_language // ""')
        
        local expected_job_id expected_source_sha256 expected_target_language
        expected_job_id=$(echo "$expected" | jq -r '.job_id')
        expected_source_sha256=$(echo "$expected" | jq -r '.source_sha256')
        expected_target_language=$(echo "$expected" | jq -r '.target_language')
        
        if [[ "$job_id" != "$expected_job_id" ]] || \
           [[ "$source_sha256" != "$expected_source_sha256" ]] || \
           [[ "$target_language" != "$expected_target_language" ]]; then
            echo "result identity mismatch" >&2
            return 1
        fi
        
        # Check status-specific fields
        local status
        status=$(echo "$actual" | jq -r '.status')
        
        case "$status" in
            "failed")
                local actual_keys
                actual_keys=$(echo "$actual" | jq -r 'keys | sort | join(",")')
                if [[ "$actual_keys" != "job_id,source_sha256,status,target_language" ]]; then
                    echo "invalid failed result" >&2
                    return 1
                fi
                ;;
            "completed")
                local actual_keys
                actual_keys=$(echo "$actual" | jq -r 'keys | sort | join(",")')
                if [[ "$actual_keys" != "attempt_id,code,code_sha256,job_id,selected_node,source_sha256,status,target_language" ]]; then
                    echo "invalid completed result" >&2
                    return 1
                fi
                
                # Validate content
                local code code_sha256 selected_node attempt_id calculated_sha256
                code=$(echo "$actual" | jq -r '.code')
                code_sha256=$(echo "$actual" | jq -r '.code_sha256')
                selected_node=$(echo "$actual" | jq -r '.selected_node')
                attempt_id=$(echo "$actual" | jq -r '.attempt_id')
                
                if [[ -z "$code" ]] || [[ -z "${code// }" ]] || \
                   [[ -z "$selected_node" ]] || [[ -z "$attempt_id" ]]; then
                    echo "invalid result content" >&2
                    return 1
                fi
                
                # Verify SHA256
                calculated_sha256=$(echo -n "$code" | sha256sum | cut -d' ' -f1)
                if [[ "$calculated_sha256" != "$code_sha256" ]]; then
                    echo "invalid result content" >&2
                    return 1
                fi
                ;;
            *)
                echo "nonterminal result" >&2
                return 1
                ;;
        esac
        
        ((i++))
    done
    
    # Return parsed value
    echo "$value"
}
