#!/bin/bash
# abstraction-provenance: {"artifact_sha256": "754b7649c01842404efbcd086f8a341069626b49e75b00b44dc57f2d2a4f27a5", "source_sha256": "6f37af17fe377136e402f0aac2f480c9111ea1ae62877a98194b7e77c1f4a3e1", "target_language": "shell"}
# gateway_transport.py — portiert nach shell
# Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/gateway_transport.py
# Erzeugt: 2026-11-30 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# Gateway-authenticated transport with manager-owned attempt records.
#
# An attempt is saved before submission. If its outcome is uncertain, subsequent
# calls only query the same node and attempt; they do not submit it again.

readonly FAILURE_REASONS=(
    provider_billing provider_authentication provider_permission
    provider_rate_limit provider_invalid_request provider_model_unavailable provider_server_error
    provider_timeout provider_transport provider_invalid_response provider_http_error
    provider_response_too_large provider_invalid_json provider_missing_fields
    provider_incomplete_finish provider_empty_content provider_usage_limit
    worker_failed worker_input_or_system worker_invalid_job worker_node_mismatch
    worker_credential_missing worker_invalid_settings worker_response_too_large worker_exit_nonzero
    worker_unavailable worker_job_already_admitted worker_capacity node_process_restarted
    worker_invalid_response source_correction_unsupported source_correction_source_hash_mismatch
    source_correction_corrected_hash_mismatch source_correction_rejected
)

failure_reason() {
    local status="$1"
    local reason
    reason=$(echo "$status" | jq -r '.reason // empty' 2>/dev/null) || return 0
    if [[ " ${FAILURE_REASONS[*]} " =~ " $reason " ]]; then
        echo "$reason"
    else
        echo "unspecified"
    fi
}

safe_diagnostics() {
    local status="$1"
    local diagnostics
    diagnostics=$(echo "$status" | jq -c '
        [.diagnostics[]? | select(type == "object")] |
        .[0:48] |
        map(select(
            (.model | type == "string" and test("^[A-Za-z0-9_.:/-]{1,160}$")) and
            (.provider | IN("openai", "openrouter", "ollama", "docker")) and
            (.reason | IN($reasons[]))
        ) | {
            model: .model,
            provider: .provider,
            reason: .reason,
            http_status: (.http_status | select(type == "number" and . >= 100 and . <= 599))
        })' --argjson reasons "$(printf '%s\n' "${FAILURE_REASONS[@]}" | jq -R . | jq -s .)" 2>/dev/null) || echo "[]"
    echo "$diagnostics"
}

log_diagnostics() {
    local node="$1"
    local status="$2"
    case "$node" in
        node1|node2|node3|node4|node5|node6) ;;
        *) return ;;
    esac
    
    local diagnostics
    diagnostics=$(safe_diagnostics "$status")
    local length
    length=$(echo "$diagnostics" | jq 'length' 2>/dev/null) || return
    
    local i=0
    while [ $i -lt "$length" ]; do
        local model provider reason http_status
        model=$(echo "$diagnostics" | jq -r ".[$i].model" 2>/dev/null)
        provider=$(echo "$diagnostics" | jq -r ".[$i].provider" 2>/dev/null)
        reason=$(echo "$diagnostics" | jq -r ".[$i].reason" 2>/dev/null)
        http_status=$(echo "$diagnostics" | jq -r ".[$i].http_status // 0" 2>/dev/null)
        
        logger -t abstractions "provider_detail node=$node model=$model provider=$provider reason=$reason http=$http_status"
        i=$((i+1))
    done
}

gateway_token() {
    local token="${OPENCLAW_GATEWAY_TOKEN:-}"
    token=$(echo "$token" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
    if [ -n "$token" ]; then
        echo "$token"
        return
    fi
    
    local config_path="${OPENCLAW_CONFIG_PATH:-}"
    if [ -z "$config_path" ]; then
        config_path="$HOME/.openclaw/openclaw.json"
    fi
    
    if [ ! -f "$config_path" ]; then
        echo ""
        return
    fi
    
    local token_from_file
    token_from_file=$(jq -r '.gateway.auth.token // ""' "$config_path" 2>/dev/null) || {
        echo ""
        return
    }
    
    if [[ "$token_from_file" == \$\{* ]] || [ -z "$token_from_file" ]; then
        echo ""
        return
    fi
    
    echo "$token_from_file" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//'
}

validate_url() {
    local url="$1"
    if ! echo "$url" | grep -qE '^https?://'; then
        return 1
    fi
    
    local scheme hostname
    scheme=$(echo "$url" | sed -E 's|^([a-zA-Z]+)://.*|\1|')
    hostname=$(echo "$url" | sed -E 's|^[a-zA-Z]+://([^/]*).*|\1|' | cut -d':' -f1)
    
    if [ "$scheme" = "http" ] && ! [[ "$hostname" =~ ^(127\.0\.0\.1|localhost|::1)$ ]]; then
        return 1
    fi
}

GatewayTransport() {
    local state_file="$1"
    local save_function="$2"
    local url="$3"
    local token="$4"
    local timeout="${5:-3900}"
    local interval="${6:-3}"
    
    validate_url "$url" || {
        echo "invalid Gateway URL" >&2
        return 1
    }
    
    token=$(echo "$token" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
    if [ -z "$token" ] || [ "$timeout" -le 0 ] || [ "$interval" -le 0 ]; then
        echo "Gateway token and positive timeouts required" >&2
        return 1
    fi
    
    export GATEWAY_STATE_FILE="$state_file"
    export GATEWAY_SAVE_FUNCTION="$save_function"
    export GATEWAY_URL="$url"
    export GATEWAY_TOKEN="$token"
    export GATEWAY_TIMEOUT="$timeout"
    export GATEWAY_INTERVAL="$interval"
}

_request() {
    local node="$1"
    local request="$2"
    local device_id="${3:-}"
    
    local payload
    if [ -n "$device_id" ]; then
        payload=$(jq -n --arg node "$node" --arg device_id "$device_id" --argjson request "$request" '{
            node: $node,
            device_id: $device_id,
            request: $request
        }')
    else
        payload=$(jq -n --arg node "$node" --argjson request "$request" '{
            node: $node,
            request: $request
        }')
    fi
    
    local timeout_value=40
    if [ "$node" = "node4" ]; then
        timeout_value=150
    fi
    
    local response
    response=$(curl -s -S -X POST \
        -H "Authorization: Bearer $GATEWAY_TOKEN" \
        -H "Content-Type: application/json" \
        -d "$payload" \
        --max-time "$timeout_value" \
        "$GATEWAY_URL") || {
        echo "Gateway request failed" >&2
        return 1
    }
    
    local response_size
    response_size=$(echo -n "$response" | wc -c)
    if [ "$response_size" -gt 4000000 ]; then
        echo "response too large" >&2
        return 1
    fi
    
    if ! echo "$response" | jq -e '.result' >/dev/null 2>&1; then
        echo "invalid gateway response" >&2
        return 1
    fi
    
    if [ -n "$device_id" ]; then
        local returned_device_id
        returned_device_id=$(echo "$response" | jq -r '.device_id // empty' 2>/dev/null)
        if [ "$returned_device_id" != "$device_id" ]; then
            echo "gateway device identity mismatch" >&2
            return 1
        fi
    fi
    
    echo "$response" | jq -c '.result'
}

available() {
    local result
    result=$(_request "node1" '{"operation": "availability"}') || return $?
    if ! echo "$result" | jq -e 'type == "object"' >/dev/null 2>&1; then
        echo "invalid node availability" >&2
        return 1
    fi
    echo "$result"
}

_release() {
    local original="$1"
    local entry="$2"
    
    if echo "$entry" | jq -e '.released // false' >/dev/null 2>&1; then
        return
    fi
    
    local job_id selected_node attempt_id selected_device_id target_language
    job_id=$(echo "$original" | jq -r '.job_id')
    selected_node=$(echo "$original" | jq -r '.selected_node')
    attempt_id=$(echo "$original" | jq -r '.attempt_id')
    selected_device_id=$(echo "$original" | jq -r '.selected_device_id')
    target_language=$(echo "$original" | jq -r '.target_language')
    
    local result
    if ! result=$(_request "$selected_node" "{\"operation\": \"release\", \"job_id\": \"$job_id\", \"attempt_id\": \"$attempt_id\"}" "$selected_device_id"); then
        return  # Retry cleanup later; the result is durable in manager state.
    fi
    
    local status returned_job_id returned_attempt_id returned_selected_node returned_target_language
    status=$(echo "$result" | jq -r '.status // empty' 2>/dev/null)
    returned_job_id=$(echo "$result" | jq -r '.job_id // empty' 2>/dev/null)
    returned_attempt_id=$(echo "$result" | jq -r '.attempt_id // empty' 2>/dev/null)
    returned_selected_node=$(echo "$result" | jq -r '.selected_node // empty' 2>/dev/null)
    returned_target_language=$(echo "$result" | jq -r '.target_language // empty' 2>/dev/null)
    
    if [ "$status" = "released" ] && \
       [ "$returned_job_id" = "$job_id" ] && \
       [ "$returned_attempt_id" = "$attempt_id" ] && \
       [ "$returned_selected_node" = "$selected_node" ] && \
       [ "$returned_target_language" = "$target_language" ]; then
        
        local updated_entry
        updated_entry=$(echo "$entry" | jq '.released = true')
        "$GATEWAY_SAVE_FUNCTION" "$GATEWAY_STATE_FILE" "$updated_entry"
    fi
}

release_pending() {
    local auftraege
    auftraege=$(jq -r '.auftraege // {}' "$GATEWAY_STATE_FILE" 2>/dev/null) || auftraege="{}"
    
    local keys
    keys=$(echo "$auftraege" | jq -r 'keys[]' 2>/dev/null) || return
    
    local key
    for key in $keys; do
        local entry
        entry=$(echo "$auftraege" | jq -c ".[\"$key\"]" 2>/dev/null) || continue
        
        local status
        status=$(echo "$entry" | jq -r '.status // empty' 2>/dev/null)
        
        if [[ "$status" =~ ^(completed|rejected|failed)$ ]]; then
            local job
            job=$(echo "$entry" | jq -c '.job // {}' 2>/dev/null) || continue
            
            _release "$job" "$entry"
        fi
    done
}

reject() {
    local job="$1"
    local reason="$2"
    
    local source_sha256 target_language
    source_sha256=$(echo "$job" | jq -r '.source_sha256 // empty' 2>/dev/null)
    target_language=$(echo "$job" | jq -r '.target_language // empty' 2>/dev/null)
    
    if [ -z "$source_sha256" ] || [ -z "$target_language" ]; then
        return
    fi
    
    local key="$source_sha256:$target_language"
    
    local entry
    entry=$(jq -c ".auftraege[\"$key\"] // null" "$GATEWAY_STATE_FILE" 2>/dev/null) || return
    
    local status
    status=$(echo "$entry" | jq -r '.status // empty' 2>/dev/null)
    if [ "$status" != "completed" ]; then
        return
    fi
    
    local current_attempt_id job_attempt_id
    current_attempt_id=$(echo "$entry" | jq -r '.job.attempt_id // empty' 2>/dev/null)
    job_attempt_id=$(echo "$job" | jq -r '.attempt_id // empty' 2>/dev/null)
    
    if [ "$current_attempt_id" != "$job_attempt_id" ]; then
        echo "rejected attempt identity mismatch" >&2
        return 1
    fi
    
    local truncated_reason
    truncated_reason=$(echo "$reason" | cut -c1-500)
    
    local updated_entry
    updated_entry=$(echo "$entry" | jq --arg reason "$truncated_reason" '.status = "rejected" | .validation_error = $reason')
    
    local state
    state=$(jq -c '.' "$GATEWAY_STATE_FILE" 2>/dev/null)
    local updated_state
    updated_state=$(echo "$state" | jq --argjson entry "$updated_entry" ".auftraege[\"$key\"] = \$entry")
    "$GATEWAY_SAVE_FUNCTION" "$GATEWAY_STATE_FILE" "$updated_state"
}

gateway_transport_call() {
    local job="$1"
    
    local source_sha256 target_language selected_device_id
    source_sha256=$(echo "$job" | jq -r '.source_sha256 // empty' 2>/dev/null)
    target_language=$(echo "$job" | jq -r '.target_language // empty' 2>/dev/null)
    selected_device_id=$(echo "$job" | jq -r '.selected_device_id // empty' 2>/dev/null)
    
    if [ -z "$source_sha256" ] || [ -z "$target_language" ] || [ -z "$selected_device_id" ]; then
        echo "missing source identity" >&2
        return 1
    fi
    
    local key="$source_sha256:$target_language"
    
    local state
    state=$(jq -c '.' "$GATEWAY_STATE_FILE" 2>/dev/null)
    
    local auftraege
    auftraege=$(echo "$state" | jq -c '.auftraege // {}')
    
    local entry
    entry=$(echo "$auftraege" | jq -c ".[\"$key\"] // null" 2>/dev/null) || entry="null"
    
    # Check if we need to retry based on model phase
    local next_phase=false
    local model_phase
    model_phase=$(echo "$job" | jq -r '.model_phase // empty' 2>/dev/null)
    
    if [ "$entry" != "null" ]; then
        local entry_status
        entry_status=$(echo "$entry" | jq -r '.status // empty' 2>/dev/null)
        
        if [ "$entry_status" = "rejected" ]; then
            next_phase=true
        else
            # Implement can_retry_failed logic here
            # For now, we'll assume it's checking if we should retry based on failure
            if [ "$entry_status" = "failed" ]; then
                next_phase=true
            fi
        fi
    fi
    
    local fresh=false
    if ([ "$entry" != "null" ] && [ "$next_phase" = true ]) || \
       ([ "$entry" != "null" ] && echo "$entry" | jq -r '.status // empty' 2>/dev/null | grep -q "rejected"); then
        
        local previous="$entry"
        local original
        original=$(echo "$job" | jq '. + {attempt_id: "\(uuidgen)"}')
        
        local prev_attempts
        prev_attempts=$(echo "$previous" | jq -c '.previous_attempts // []')
        
        local new_attempt
        new_attempt=$(jq -n --argjson prev "$previous" --argjson orig "$original" '{
            job_id: $prev.job.job_id,
            attempt_id: $prev.job.attempt_id,
            selected_node: $prev.job.selected_node,
            status: $prev.status,
            model_phase: $prev.job.model_phase,
            validation_error: $prev.validation_error
        }')
        
        local updated_prev_attempts
        updated_prev_attempts=$(echo "$prev_attempts" | jq -c ". + [$new_attempt]")
        
        local new_entry
        new_entry=$(jq -n --argjson orig "$original" --argjson prev_attempts "$updated_prev_attempts" '{
            job: $orig,
            status: "submitted",
            previous_attempts: $prev_attempts
        }')
        
        local updated_auftraege
        updated_auftraege=$(echo "$auftraege" | jq --argjson entry "$new_entry" ".[\"$key\"] = \$entry")
        
        local updated_state
        updated_state=$(echo "$state" | jq --argjson auftraege "$updated_auftraege" '.auftraege = $auftraege')
        
        "$GATEWAY_SAVE_FUNCTION" "$GATEWAY_STATE_FILE" "$updated_state"
        
        entry="$new_entry"
        fresh=true
    elif [ "$entry" = "null" ]; then
        local original
        original=$(echo "$job" | jq '. + {attempt_id: "\(uuidgen)"}')
        
        local new_entry
        new_entry=$(jq -n --argjson orig "$original" '{
            job: $orig,
            status: "submitted"
        }')
        
        local updated_auftraege
        updated_auftraege=$(echo "$auftraege" | jq --argjson entry "$new_entry" ".[\"$key\"] = \$entry")
        
        local updated_state
        updated_state=$(echo "$state" | jq --argjson auftraege "$updated_auftraege" '.auftraege = $auftraege')
        
        "$GATEWAY_SAVE_FUNCTION" "$GATEWAY_STATE_FILE" "$updated_state"
        
        entry="$new_entry"
        fresh=true
    fi
    
    local original
    original=$(echo "$entry" | jq -c '.job')
    
    # Update job with original values
    job="$original"
    
    local response
    response=$(echo "$entry" | jq -c '.response // null' 2>/dev/null)
    
    if [ "$response" != "null" ]; then
        _release "$original" "$entry"
        echo "$response"
        return
    fi
    
    local entry_status
    entry_status=$(echo "$entry" | jq -r '.status // empty' 2>/dev/null)
    
    if [ "$entry_status" = "failed" ]; then
        echo "attempt requires reconciliation" >&2
        return 1
    fi
    
    local status=""
    
    if [ "$fresh" = true ]; then
        local selected_node
        selected_node=$(echo "$original" | jq -r '.selected_node')
        local selected_device_id
        selected_device_id=$(echo "$original" | jq -r '.selected_device_id')
        
        if ! status=$(_request "$selected_node" "{\"operation\": \"execute\", \"job\": $original}" "$selected_device_id"); then
            status=""  # The request may have been accepted. Query, never resend.
        fi
    fi
    
    local start_time
    start_time=$(date +%s)
    local deadline=$((start_time + GATEWAY_TIMEOUT))
    
    while true; do
        if [ -z "$status" ]; then
            local job_id attempt_id selected_node selected_device_id
            job_id=$(echo "$original" | jq -r '.job_id')
            attempt_id=$(echo "$original" | jq -r '.attempt_id')
            selected_node=$(echo "$original" | jq -r '.selected_node')
            selected_device_id=$(echo "$original" | jq -r '.selected_device_id')
            
            if ! status=$(_request "$selected_node" "{\"operation\": \"status\", \"job_id\": \"$job_id\", \"attempt_id\": \"$attempt_id\"}" "$selected_device_id"); then
                echo "attempt is not known by the node" >&2
                return 1
            fi
        fi
        
        local job_id attempt_id selected_node target_language
        job_id=$(echo "$original" | jq -r '.job_id')
        attempt_id=$(echo "$original" | jq -r '.attempt_id')
        selected_node=$(echo "$original" | jq -r '.selected_node')
        target_language=$(echo "$original" | jq -r '.target_language')
        
        local returned_job_id returned_attempt_id returned_selected_node returned_target_language
        returned_job_id=$(echo "$status" | jq -r '.job_id // empty' 2>/dev/null)
        returned_attempt_id=$(echo "$status" | jq -r '.attempt_id // empty' 2>/dev/null)
        returned_selected_node=$(echo "$status" | jq -r '.selected_node // empty' 2>/dev/null)
        returned_target_language=$(echo "$status" | jq -r '.target_language // empty' 2>/dev/null)
        
        if [ "$returned_job_id" != "$job_id" ] || \
           [ "$returned_attempt_id" != "$attempt_id" ] || \
           [ "$returned_selected_node" != "$selected_node" ] || \
           [ "$returned_target_language" != "$target_language" ]; then
            echo "status identity mismatch" >&2
            return 1
        fi
        
        local state
        state=$(echo "$status" | jq -r '.status // empty' 2>/dev/null)
        
        if [ "$state" = "completed" ]; then
            local response
            response=$(echo "$status" | jq -c '.response // null' 2>/dev/null)
            
            local response_status code
            response_status=$(echo "$response" | jq -r '.status // empty' 2>/dev/null)
            code=$(echo "$response" | jq -r '.code // empty' 2>/dev/null)
            
            local resp_job_id resp_selected_node resp_target_language
            resp_job_id=$(echo "$response" | jq -r '.job_id // empty' 2>/dev/null)
            resp_selected_node=$(echo "$response" | jq -r '.selected_node // empty' 2>/dev/null)
            resp_target_language=$(echo "$response" | jq -r '.target_language // empty' 2>/dev/null)
            
            if [ "$response_status" != "ok" ] || \
               [ "$resp_job_id" != "$job_id" ] || \
               [ "$resp_selected_node" != "$selected_node" ] || \
               [ "$resp_target_language" != "$target_language" ] || \
               [ -z "$code" ] || [ -z "$(echo "$code" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//' )" ]; then
                echo "invalid translation result" >&2
                return 1
            fi
            
            local updated_entry
            updated_entry=$(echo "$entry" | jq --argjson response "$response" '.response = $response | .status = "completed"')
            
            local state_content
            state_content=$(jq -c '.' "$GATEWAY_STATE_FILE" 2>/dev/null)
            local updated_state
            updated_state=$(echo "$state_content" | jq --argjson entry "$updated_entry" ".auftraege[\"$key\"] = \$entry")
            "$GATEWAY_SAVE_FUNCTION" "$GATEWAY_STATE_FILE" "$updated_state"
            
            local selected_node
            selected_node=$(echo "$original" | jq -r '.selected_node')
            log_diagnostics "$selected_node" "$response"
            
            _release "$original" "$updated_entry"
            echo "$response"
            return
        fi
        
        if [[ "$state" == "failed" ]] || [[ "$state" == "unknown" ]]; then
            local failure_reason_val
            failure_reason_val=$(failure_reason "$status")
            
            local diagnostics
            diagnostics=$(safe_diagnostics "$status")
            
            local update_expr=".status = \"$state\" | .failure_reason = \"$failure_reason_val\" | .diagnostics = $diagnostics"
            if [ "$state" = "failed" ]; then
                update_expr="$update_expr | .failed_at = $(date +%s)"
            fi
            
            local updated_entry
            updated_entry=$(echo "$entry" | jq "$update_expr")
            
            local state_content
            state_content=$(jq -c '.' "$GATEWAY_STATE_FILE" 2>/dev/null)
            local updated_state
            updated_state=$(echo "$state_content" | jq --argjson entry "$updated_entry" ".auftraege[\"$key\"] = \$entry")
            "$GATEWAY_SAVE_FUNCTION" "$GATEWAY_STATE_FILE" "$updated_state"
            
            local selected_node
            selected_node=$(echo "$original" | jq -r '.selected_node')
            log_diagnostics "$selected_node" "$status"
            
            if [ "$state" = "failed" ]; then
                _release "$original" "$updated_entry"
            fi
            
            echo "worker_$state:$failure_reason_val" >&2
            return 1
        fi
        
        local current_time
        current_time=$(date +%s)
        if [ "$state" != "running" ] || [ "$current_time" -ge "$deadline" ]; then
            echo "attempt is unresolved" >&2
            return 1
        fi
        
        sleep "$GATEWAY_INTERVAL"
        status=""
    done
}
