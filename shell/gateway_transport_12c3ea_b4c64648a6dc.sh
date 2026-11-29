#!/bin/bash
# abstraction-provenance: {"artifact_sha256": "5920ea1cec2cc869112328f99621e4eb3d84a1a03f7bd959af730e47645f22a3", "source_sha256": "12c3ea0e67b1e873ac253df6f3f06d5ed42b603005d56186c531d8a5b0d7f377", "target_language": "shell"}
# gateway_transport.py — portiert nach shell
# Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/gateway_transport.py
# Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# Gateway-authenticated transport with manager-owned attempt records.
#
# An attempt is saved before submission. If its outcome is uncertain, subsequent
# calls only query the same node and attempt; they do not submit it again.

# Runtime dependencies: curl, jq, uuidgen (or built-in $RANDOM), date

export LC_ALL=C.UTF-8

declare -A OPENCLAW_STATE
declare -a OPENCLAW_PENDING_RELEASES

function gateway_token() {
    local token="${OPENCLAW_GATEWAY_TOKEN:-}"
    if [[ -n "$token" ]]; then
        echo "$token"
        return
    fi
    
    local config_path="${OPENCLAW_CONFIG_PATH:-$HOME/.openclaw/openclaw.json}"
    if [[ ! -f "$config_path" ]]; then
        return
    fi
    
    local token_value
    token_value=$(jq -r '.gateway.auth.token // ""' "$config_path" 2>/dev/null) || return
    if [[ "$token_value" =~ ^\$'\{'.* ]]; then
        return
    fi
    echo "$token_value"
}

function validate_url() {
    local url="$1"
    if [[ ! "$url" =~ ^(http|https)://[^/]+ ]]; then
        echo "invalid Gateway URL" >&2
        exit 1
    fi
    
    local scheme hostname
    scheme=$(echo "$url" | sed -E 's|^([^:]+)://.*|\1|')
    hostname=$(echo "$url" | sed -E 's|^[^:]+://([^:/]+).*|\1|')
    
    if [[ "$scheme" == "http" ]] && [[ ! "$hostname" =~ ^(127\.0\.0\.1|localhost|\[::1\])$ ]]; then
        echo "unencrypted Gateway must use loopback" >&2
        exit 1
    fi
}

function generate_uuid() {
    if command -v uuidgen >/dev/null 2>&1; then
        uuidgen
    else
        # Fallback UUID generation using $RANDOM
        printf "%04x%04x-%04x-%04x-%04x-%04x%04x%04x\n" \
            $((RANDOM % 0x10000)) $((RANDOM % 0x10000)) \
            $((RANDOM % 0x10000)) \
            $(((RANDOM % 0x1000) | 0x4000)) \
            $(((RANDOM % 0x4000) | 0x8000)) \
            $((RANDOM % 0x10000)) $((RANDOM % 0x10000)) $((RANDOM % 0x10000))
    fi
}

function gateway_request() {
    local url="$1"
    local token="$2"
    local node="$3"
    local request_json="$4"
    local device_id="${5:-}"
    
    local payload timeout
    if [[ -n "$device_id" ]]; then
        payload=$(jq --arg node "$node" --arg device_id "$device_id" --argjson request "$request_json" \
            '{node: $node, device_id: $device_id, request: $request}' <<< '{}')
    else
        payload=$(jq --arg node "$node" --argjson request "$request_json" \
            '{node: $node, request: $request}' <<< '{}')
    fi
    
    local curl_args=(-H "Authorization: Bearer $token" -H "Content-Type: application/json" -d "$payload")
    if [[ "$node" == "node4" ]]; then
        timeout=150
    else
        timeout=40
    fi
    
    local response_file
    response_file=$(mktemp)
    trap "rm -f '$response_file'" EXIT
    
    if ! curl -sSL --max-time "$timeout" "${curl_args[@]}" "$url" >"$response_file"; then
        echo "Gateway request failed" >&2
        return 1
    fi
    
    if [[ $(stat -c%s "$response_file") -gt 4000000 ]]; then
        echo "response too large" >&2
        return 1
    fi
    
    local result
    result=$(jq -r 'if type == "object" and has("result") then .result else empty end' "$response_file" 2>/dev/null)
    if [[ -z "$result" || "$result" == "null" ]]; then
        echo "invalid gateway response" >&2
        return 1
    fi
    
    if [[ -n "$device_id" ]]; then
        local response_device_id
        response_device_id=$(jq -r '.device_id // ""' "$response_file" 2>/dev/null)
        if [[ "$response_device_id" != "$device_id" ]]; then
            echo "gateway device identity mismatch" >&2
            return 1
        fi
    fi
    
    echo "$result"
}

function gateway_available() {
    local url="$1"
    local token="$2"
    
    local result
    result=$(gateway_request "$url" "$token" "node1" '{"operation": "availability"}') || return $?
    
    if ! jq -e 'type == "object"' <<< "$result" >/dev/null 2>&1; then
        echo "invalid node availability" >&2
        return 1
    fi
    
    echo "$result"
}

function gateway_release() {
    local url="$1"
    local token="$2"
    local selected_node="$3"
    local job_id="$4"
    local attempt_id="$5"
    local selected_device_id="$6"
    local target_language="$7"
    
    local result
    result=$(gateway_request "$url" "$token" "$selected_node" \
        "{\"operation\": \"release\", \"job_id\": \"$job_id\", \"attempt_id\": \"$attempt_id\"}" \
        "$selected_device_id") || return 0  # Ignore errors for cleanup
    
    local status_check
    status_check=$(jq -r '.status // ""' <<< "$result" 2>/dev/null)
    if [[ "$status_check" == "released" ]]; then
        local matches=true
        if ! jq -e --arg job_id "$job_id" '.job_id == $job_id' <<< "$result" >/dev/null 2>&1; then
            matches=false
        elif ! jq -e --arg attempt_id "$attempt_id" '.attempt_id == $attempt_id' <<< "$result" >/dev/null 2>&1; then
            matches=false
        elif ! jq -e --arg selected_node "$selected_node" '.selected_node == $selected_node' <<< "$result" >/dev/null 2>&1; then
            matches=false
        elif ! jq -e --arg target_language "$target_language" '.target_language == $target_language' <<< "$result" >/dev/null 2>&1; then
            matches=false
        fi
        
        if [[ "$matches" == true ]]; then
            echo "released"
            return 0
        fi
    fi
    
    return 0
}

function release_pending() {
    local state_ref="$1"
    local url="$2"
    local token="$3"
    
    local keys
    keys=$(jq -r '.auftraege | keys[]' <<< "$state_ref" 2>/dev/null) || return 0
    
    local key
    while IFS= read -r key; do
        local entry_status
        entry_status=$(jq -r ".auftraege[\"$key\"].status // empty" <<< "$state_ref" 2>/dev/null)
        if [[ "$entry_status" =~ ^(completed|rejected|failed)$ ]]; then
            local job_ref
            job_ref=$(jq -r ".auftraege[\"$key\"].job // empty" <<< "$state_ref" 2>/dev/null)
            if [[ -n "$job_ref" && "$job_ref" != "null" ]]; then
                local selected_node job_id attempt_id selected_device_id target_language
                selected_node=$(jq -r '.selected_node // ""' <<< "$job_ref" 2>/dev/null)
                job_id=$(jq -r '.job_id // ""' <<< "$job_ref" 2>/dev/null)
                attempt_id=$(jq -r '.attempt_id // ""' <<< "$job_ref" 2>/dev/null)
                selected_device_id=$(jq -r '.selected_device_id // ""' <<< "$job_ref" 2>/dev/null)
                target_language=$(jq -r '.target_language // ""' <<< "$job_ref" 2>/dev/null)
                
                if [[ -n "$selected_node" && -n "$job_id" && -n "$attempt_id" && -n "$selected_device_id" && -n "$target_language" ]]; then
                    gateway_release "$url" "$token" "$selected_node" "$job_id" "$attempt_id" "$selected_device_id" "$target_language" >/dev/null 2>&1 || true
                fi
            fi
        fi
    done <<< "$keys"
}

function reject_attempt() {
    local state_ref="$1"
    local source_sha256="$2"
    local target_language="$3"
    local attempt_id="$4"
    local reason="$5"
    
    local key="${source_sha256}:${target_language}"
    local entry_status
    entry_status=$(jq -r ".auftraege[\"$key\"].status // empty" <<< "$state_ref" 2>/dev/null)
    
    if [[ "$entry_status" != "completed" ]]; then
        echo "$state_ref"
        return 0
    fi
    
    local entry_attempt_id
    entry_attempt_id=$(jq -r ".auftraege[\"$key\"].job.attempt_id // empty" <<< "$state_ref" 2>/dev/null)
    if [[ "$entry_attempt_id" != "$attempt_id" ]]; then
        echo "rejected attempt identity mismatch" >&2
        return 1
    fi
    
    local truncated_reason
    truncated_reason=${reason:0:500}
    
    jq ".auftraege[\"$key\"].status = \"rejected\" | .auftraege[\"$key\"].validation_error = \"$truncated_reason\"" <<< "$state_ref"
}

function gateway_transport() {
    local state_ref="$1"
    local url="$2"
    local token="$3"
    local source_sha256="$4"
    local target_language="$5"
    local selected_device_id="$6"
    local job_id="$7"
    local selected_node="$8"
    local timeout="${9:-3900}"
    local interval="${10:-3}"
    
    if [[ -z "$source_sha256" || -z "$target_language" || -z "$selected_device_id" ]]; then
        echo "missing source identity" >&2
        return 1
    fi
    
    local key="${source_sha256}:${target_language}"
    local entry
    entry=$(jq -r ".auftraege[\"$key\"] // null" <<< "$state_ref" 2>/dev/null)
    
    local fresh=false
    local original_job_ref=""
    local new_state_ref="$state_ref"
    
    if [[ "$entry" != "null" ]] && jq -e 'type == "object" and .status == "rejected"' <<< "$entry" >/dev/null 2>&1; then
        # Handle rejected case
        local prev_job_id prev_attempt_id prev_selected_node prev_validation_error
        prev_job_id=$(jq -r '.job.job_id // ""' <<< "$entry" 2>/dev/null)
        prev_attempt_id=$(jq -r '.job.attempt_id // ""' <<< "$entry" 2>/dev/null)
        prev_selected_node=$(jq -r '.job.selected_node // ""' <<< "$entry" 2>/dev/null)
        prev_validation_error=$(jq -r '.validation_error // ""' <<< "$entry" 2>/dev/null)
        
        local release_result
        release_result=$(gateway_release "$url" "$token" "$prev_selected_node" "$prev_job_id" "$prev_attempt_id" "$selected_device_id" "$target_language" 2>/dev/null) || true
        
        if [[ "$release_result" != "released" ]]; then
            echo "rejected attempt release is unresolved" >&2
            return 1
        fi
        
        local new_attempt_id
        new_attempt_id=$(generate_uuid)
        
        local previous_attempts_json
        previous_attempts_json=$(jq -cr '.previous_attempts // []' <<< "$entry" 2>/dev/null)
        
        local new_previous_item
        new_previous_item=$(jq -n --arg job_id "$prev_job_id" --arg attempt_id "$prev_attempt_id" \
            --arg selected_node "$prev_selected_node" --arg validation_error "$prev_validation_error" \
            '{job_id: $job_id, attempt_id: $attempt_id, selected_node: $selected_node, validation_error: $validation_error}')
        
        previous_attempts_json=$(jq -c ". + [$new_previous_item]" <<< "$previous_attempts_json")
        
        local new_job_obj
        new_job_obj=$(jq -n --arg job_id "$job_id" --arg attempt_id "$new_attempt_id" \
            --arg selected_node "$selected_node" --arg target_language "$target_language" \
            --arg source_sha256 "$source_sha256" --arg selected_device_id "$selected_device_id" \
            '{job_id: $job_id, attempt_id: $attempt_id, selected_node: $selected_node, target_language: $target_language, source_sha256: $source_sha256, selected_device_id: $selected_device_id}')
        
        new_state_ref=$(jq ".auftraege[\"$key\"] = {job: $new_job_obj, status: \"submitted\", previous_attempts: $previous_attempts_json}" <<< "$new_state_ref")
        original_job_ref="$new_job_obj"
        fresh=true
    elif [[ "$entry" == "null" ]]; then
        local new_attempt_id
        new_attempt_id=$(generate_uuid)
        
        local new_job_obj
        new_job_obj=$(jq -n --arg job_id "$job_id" --arg attempt_id "$new_attempt_id" \
            --arg selected_node "$selected_node" --arg target_language "$target_language" \
            --arg source_sha256 "$source_sha256" --arg selected_device_id "$selected_device_id" \
            '{job_id: $job_id, attempt_id: $attempt_id, selected_node: $selected_node, target_language: $target_language, source_sha256: $source_sha256, selected_device_id: $selected_device_id}')
        
        new_state_ref=$(jq ".auftraege[\"$key\"] = {job: $new_job_obj, status: \"submitted\"}" <<< "$new_state_ref")
        original_job_ref="$new_job_obj"
        fresh=true
    else
        original_job_ref=$(jq -r '.job' <<< "$entry" 2>/dev/null)
    fi
    
    local response_entry
    response_entry=$(jq -r ".auftraege[\"$key\"].response // null" <<< "$new_state_ref" 2>/dev/null)
    if [[ "$response_entry" != "null" ]]; then
        echo "$response_entry"
        return 0
    fi
    
    local status_entry
    status_entry=$(jq -r ".auftraege[\"$key\"].status // \"\"" <<< "$new_state_ref" 2>/dev/null)
    if [[ "$status_entry" == "failed" ]]; then
        echo "attempt requires reconciliation" >&2
        return 1
    fi
    
    local job_attempt_id job_selected_node job_target_language job_job_id
    job_attempt_id=$(jq -r '.attempt_id // ""' <<< "$original_job_ref" 2>/dev/null)
    job_selected_node=$(jq -r '.selected_node // ""' <<< "$original_job_ref" 2>/dev/null)
    job_target_language=$(jq -r '.target_language // ""' <<< "$original_job_ref" 2>/dev/null)
    job_job_id=$(jq -r '.job_id // ""' <<< "$original_job_ref" 2>/dev/null)
    
    local status_result=""
    if [[ "$fresh" == true ]]; then
        local execute_request
        execute_request=$(jq -n --argjson job "$original_job_ref" '{operation: "execute", job: $job}')
        status_result=$(gateway_request "$url" "$token" "$job_selected_node" "$execute_request" "$selected_device_id" 2>/dev/null) || true
    fi
    
    local start_time end_time
    start_time=$(date +%s)
    end_time=$((start_time + timeout))
    
    while true; do
        if [[ -z "$status_result" ]]; then
            local status_request
            status_request=$(jq -n --arg job_id "$job_job_id" --arg attempt_id "$job_attempt_id" \
                '{operation: "status", job_id: $job_id, attempt_id: $attempt_id}')
            status_result=$(gateway_request "$url" "$token" "$job_selected_node" "$status_request" "$selected_device_id" 2>/dev/null) || true
        fi
        
        if [[ -z "$status_result" || "$status_result" == "null" ]]; then
            echo "attempt is not known by the node" >&2
            return 1
        fi
        
        local job_id_match attempt_id_match selected_node_match target_language_match
        job_id_match=$(jq -e --arg job_id "$job_job_id" '.job_id == $job_id' <<< "$status_result" 2>/dev/null) || job_id_match=""
        attempt_id_match=$(jq -e --arg attempt_id "$job_attempt_id" '.attempt_id == $attempt_id' <<< "$status_result" 2>/dev/null) || attempt_id_match=""
        selected_node_match=$(jq -e --arg selected_node "$job_selected_node" '.selected_node == $selected_node' <<< "$status_result" 2>/dev/null) || selected_node_match=""
        target_language_match=$(jq -e --arg target_language "$job_target_language" '.target_language == $target_language' <<< "$status_result" 2>/dev/null) || target_language_match=""
        
        if [[ -z "$job_id_match" || -z "$attempt_id_match" || -z "$selected_node_match" || -z "$target_language_match" ]]; then
            echo "status identity mismatch" >&2
            return 1
        fi
        
        local state
        state=$(jq -r '.status // ""' <<< "$status_result" 2>/dev/null)
        
        if [[ "$state" == "completed" ]]; then
            local response_ref
            response_ref=$(jq -r '.response // null' <<< "$status_result" 2>/dev/null)
            
            local response_status response_job_id response_selected_node response_target_language code_check code_content
            response_status=$(jq -r '.status // ""' <<< "$response_ref" 2>/dev/null)
            response_job_id=$(jq -r '.job_id // ""' <<< "$response_ref" 2>/dev/null)
            response_selected_node=$(jq -r '.selected_node // ""' <<< "$response_ref" 2>/dev/null)
            response_target_language=$(jq -r '.target_language // ""' <<< "$response_ref" 2>/dev/null)
            code_check=$(jq -r 'has("code")' <<< "$response_ref" 2>/dev/null)
            code_content=$(jq -r '.code // ""' <<< "$response_ref" 2>/dev/null)
            
            if [[ "$response_status" != "ok" ]] || [[ "$response_job_id" != "$job_job_id" ]] || \
               [[ "$response_selected_node" != "$job_selected_node" ]] || [[ "$response_target_language" != "$job_target_language" ]] || \
               [[ "$code_check" != "true" ]] || [[ -z "$(echo "$code_content" | xargs)" ]]; then
                echo "invalid translation result" >&2
                return 1
            fi
            
            new_state_ref=$(jq ".auftraege[\"$key\"].response = $response_ref | .auftraege[\"$key\"].status = \"completed\"" <<< "$new_state_ref")
            gateway_release "$url" "$token" "$job_selected_node" "$job_job_id" "$job_attempt_id" "$selected_device_id" "$job_target_language" >/dev/null 2>&1 || true
            echo "$response_ref"
            return 0
        fi
        
        if [[ "$state" =~ ^(failed|unknown)$ ]]; then
            new_state_ref=$(jq ".auftraege[\"$key\"].status = \"$state\"" <<< "$new_state_ref")
            if [[ "$state" == "failed" ]]; then
                gateway_release "$url" "$token" "$job_selected_node" "$job_job_id" "$job_attempt_id" "$selected_device_id" "$job_target_language" >/dev/null 2>&1 || true
            fi
            echo "attempt requires reconciliation" >&2
            return 1
        fi
        
        if [[ "$state" != "running" ]]; then
            echo "attempt is unresolved" >&2
            return 1
        fi
        
        local current_time
        current_time=$(date +%s)
        if ((current_time >= end_time)); then
            echo "attempt is unresolved" >&2
            return 1
        fi
        
        sleep "$interval"
        status_result=""
    done
}
