#!/usr/bin/env bash
# abstraction-provenance: {"artifact_sha256": "70ad6f57d916133799da006a3ab29851c28671e29cd39b279601044772c2904d", "source_sha256": "50bb3fe2acd882b26beec86755b206d48c75bbe3836b8334e23872916c063ab9", "target_language": "shell"}
# translation_worker.py — portiert nach shell
# Quelle: python, workspace@local:plugins/abstractions-transport/translation_worker.py
# Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# Experimental JSON/stdin translation worker; not the historical runner.
#
# The launcher must execute this process on the authorized node. --node is an
# operator configuration check, not cryptographic proof of execution location.

readonly API_URL="https://openrouter.ai/api/v1/chat/completions"
readonly MODELS=("qwen/qwen3-coder" "deepseek/deepseek-chat-v3.1" "z-ai/glm-4.6" \
                 "mistralai/codestral-2508" "qwen/qwen-2.5-coder-32b-instruct")
readonly ATTEMPTS=3
readonly MODEL_TIMEOUT=240
readonly MAX_REQUEST_BYTES=1048576
readonly MAX_RESPONSE_BYTES=1048576

# Identity fields that must exist in job
readonly IDENTITY=("job_id" "source_name" "source_language" "target_description")
# Input fields that must exist in job
readonly INPUTS=("system_prompt" "source_text")

# Load missing provider settings from the existing node environment file.
load_provider_environment() {
    local path="${1:-}"
    if [[ -z "$path" ]]; then
        local state_dir="${OPENCLAW_STATE_DIR:-$HOME/.openclaw}"
        path="$state_dir/.env"
    fi
    
    if [[ ! -f "$path" ]]; then
        return
    fi
    
    local allowed_keys=("OPENROUTER_API_KEY" "OPENAI_API_KEY" "OLLAMA_API_KEY" \
                        "ABSTRACTIONS_LOCAL_PROVIDER" "ABSTRACTIONS_LOCAL_API_BASE")
    
    while IFS= read -r line || [[ -n "$line" ]]; do
        # Skip empty lines and comments
        [[ -z "$line" ]] && continue
        [[ "$line" =~ ^[[:space:]]*#.*$ ]] && continue
        
        # Parse key=value pairs
        if [[ "$line" == *"="* ]]; then
            local key="${line%%=*}"
            local value="${line#*=}"
            
            # Check if key is allowed and value is not empty
            for allowed in "${allowed_keys[@]}"; do
                if [[ "$key" == "$allowed" && -n "$value" ]]; then
                    # Set only if not already set
                    if [[ -z "${!key:-}" ]]; then
                        export "$key=$value"
                    fi
                    break
                fi
            done
        fi
    done < "$path"
}

# Custom error handling for translation failures
translation_failure() {
    local category="$1"
    echo "{\"status\":\"error\",\"reason\":\"$category\",\"diagnostic_contract\":\"provider-errors-v2\"}" >&2
    exit 1
}

validate_job() {
    local job="$1"
    local node="$2"
    
    # Check if job is a valid JSON object
    if ! jq -e 'type == "object"' <<<"$job" >/dev/null 2>&1; then
        translation_failure "worker_invalid_job"
    fi
    
    # Check identity and input fields
    local required_fields=("${IDENTITY[@]}" "${INPUTS[@]}")
    for field in "${required_fields[@]}"; do
        if ! jq -e ".${field} | type == \"string\" and (. != null) and (. | length > 0)" <<<"$job" >/dev/null 2>&1; then
            translation_failure "worker_invalid_job"
        fi
    done
    
    # Check selected_node
    local selected_node
    selected_node=$(jq -r '.selected_node' <<<"$job")
    if [[ "$selected_node" != "$node" ]]; then
        translation_failure "worker_node_mismatch"
    fi
    
    # Check markup_hint if present
    if jq -e '.markup_hint | type == "string"' <<<"$job" >/dev/null 2>&1; then
        :
    elif jq -e '.markup_hint | type != "string"' <<<"$job" >/dev/null 2>&1; then
        translation_failure "worker_invalid_job"
    fi
}

resolve_model() {
    local model="$1"
    local api_key="$2"
    
    # This is a simplified version - in practice you'd need to implement
    # the full logic from model_provider.py
    case "$model" in
        openai/*)
            echo "$API_URL" "${model#openai/}" "$api_key" "openai"
            ;;
        *)
            echo "$API_URL" "$model" "$api_key" "openrouter"
            ;;
    esac
}

translate() {
    local job="$1"
    local node="$2"
    local api_key="$3"
    
    validate_job "$job" "$node"
    
    # Extract fields
    local source_name source_language target_description system_prompt source_text selected_node
    source_name=$(jq -r '.source_name' <<<"$job")
    source_language=$(jq -r '.source_language' <<<"$job")
    target_description=$(jq -r '.target_description' <<<"$job")
    system_prompt=$(jq -r '.system_prompt' <<<"$job")
    source_text=$(jq -r '.source_text' <<<"$job")
    selected_node=$(jq -r '.selected_node' <<<"$job")
    
    local markup_hint=""
    if jq -e '.markup_hint' <<<"$job" >/dev/null 2>&1; then
        markup_hint=$(jq -r '.markup_hint // ""' <<<"$job")
    fi
    
    # Build prompt
    local prompt="Portiere die folgende Datei $source_name von $source_language nach $target_description."
    if [[ -n "$markup_hint" ]]; then
        prompt+=$'\n'"$markup_hint"
    fi
    prompt+=$'\n\n----- Beginn '"$source_name"$' -----\n'"$source_text"$'\n----- Ende '"$source_name"$' -----'
    
    # Get model settings
    local models=("${MODELS[@]}")
    local attempts="$ATTEMPTS"
    local model_timeout="$MODEL_TIMEOUT"
    
    if jq -e '.model_settings' <<<"$job" >/dev/null 2>&1; then
        local settings
        settings=$(jq -c '.model_settings' <<<"$job")
        
        if ! jq -e 'type == "object"' <<<"$settings" >/dev/null 2>&1; then
            translation_failure "worker_invalid_settings"
        fi
        
        # Extract models array
        if jq -e '.models | type == "array" and (length > 0) and (length <= 16)' <<<"$settings" >/dev/null 2>&1; then
            mapfile -t models < <(jq -r '.models[]' <<<"$settings")
            for model in "${models[@]}"; do
                if ! jq -e 'type == "string" and (. != null) and (. | length > 0)' <<<"\"$model\"" >/dev/null 2>&1; then
                    translation_failure "worker_invalid_settings"
                fi
            done
        else
            translation_failure "worker_invalid_settings"
        fi
        
        # Extract attempts
        if jq -e '.attempts | type == "number" and (. >= 1) and (. <= 3)' <<<"$settings" >/dev/null 2>&1; then
            attempts=$(jq -r '.attempts' <<<"$settings")
        else
            translation_failure "worker_invalid_settings"
        fi
        
        # Extract timeout
        if jq -e '.timeout_seconds | type == "number" and (. >= 1) and (. <= '"$MODEL_TIMEOUT"')' <<<"$settings" >/dev/null 2>&1; then
            model_timeout=$(jq -r '.timeout_seconds' <<<"$settings")
        else
            translation_failure "worker_invalid_settings"
        fi
    elif [[ -n "${ABSTRACTIONS_MODELL:-}" ]]; then
        models=("$ABSTRACTIONS_MODELL")
    fi
    
    # Track failures
    declare -A failures
    
    # Try each model
    for model in "${models[@]}"; do
        local url provider_model credential provider
        IFS=' ' read -r url provider_model credential provider < <(resolve_model "$model" "$api_key")
        
        if [[ ("$provider" == "openai" || "$provider" == "openrouter") && -z "$credential" ]]; then
            failures["provider_authentication"]=1
            continue
        fi
        
        # Try each attempt
        for ((attempt=1; attempt<=attempts; attempt++)); do
            # Build payload
            local payload
            payload=$(jq -n --arg model "$provider_model" \
                          --arg system_prompt "$system_prompt" \
                          --arg prompt "$prompt" \
                          '{model: $model, messages: [{role: "system", content: $system_prompt}, {role: "user", content: $prompt}], temperature: 0.1, max_tokens: 8000}')
            
            # Build headers
            local headers=(-H "Content-Type: application/json")
            if [[ -n "$credential" ]] && [[ "$provider" == "openai" || "$provider" == "openrouter" ]]; then
                headers+=(-H "Authorization: Bearer $credential")
            fi
            if [[ "$provider" == "openrouter" ]]; then
                headers+=(-H "HTTP-Referer: https://github.com/KikiKari/Projects" -H "X-Title: Abstractions Manager")
            fi
            
            # Make request
            local temp_response temp_headers temp_status
            temp_response=$(mktemp)
            temp_headers=$(mktemp)
            
            local curl_cmd=(curl -sSL --request POST --url "$url" \
                           --data "$payload" \
                           --dump-header "$temp_headers" \
                           --output "$temp_response" \
                           --max-time "$model_timeout" \
                           "${headers[@]}")
            
            if "${curl_cmd[@]}" 2>/dev/null; then
                # Check response size
                if [[ $(stat -c%s "$temp_response" 2>/dev/null || stat -f%z "$temp_response" 2>/dev/null) -gt $MAX_RESPONSE_BYTES ]]; then
                    failures["provider_response_too_large"]=1
                    rm -f "$temp_response" "$temp_headers"
                    continue
                fi
                
                # Parse response
                local raw
                raw=$(cat "$temp_response")
                rm -f "$temp_response" "$temp_headers"
                
                # Validate JSON
                if ! jq -e 'type == "object"' <<<"$raw" >/dev/null 2>&1; then
                    failures["provider_invalid_json"]=1
                    continue
                fi
                
                # Extract content
                local choice code finish
                if choice=$(jq -c '.choices[0]' <<<"$raw" 2>/dev/null) && [[ -n "$choice" ]] && [[ "$choice" != "null" ]]; then
                    if code=$(jq -r '.message.content // empty' <<<"$choice" 2>/dev/null) && [[ -n "$code" ]]; then
                        if finish=$(jq -r '.finish_reason // empty' <<<"$choice" 2>/dev/null) && [[ -n "$finish" ]]; then
                            if [[ "$finish" == "stop" ]] && [[ -n "${code// }" ]]; then
                                # Success - build response
                                local response_fields=""
                                for field in "${IDENTITY[@]}"; do
                                    local value
                                    value=$(jq -r ".${field}" <<<"$job")
                                    response_fields+=",\"${field}\":$(printf '%q' "$value")"
                                done
                                echo "{${response_fields#,},\"status\":\"ok\",\"code\":$(printf '%q' "$code")}"
                                return 0
                            elif [[ "$finish" != "stop" ]]; then
                                failures["provider_incomplete_finish"]=1
                            else
                                failures["provider_empty_content"]=1
                            fi
                        else
                            failures["provider_incomplete_finish"]=1
                        fi
                    else
                        failures["provider_empty_content"]=1
                    fi
                else
                    failures["provider_missing_fields"]=1
                fi
            else
                # Handle curl errors
                local http_code
                http_code=$(grep -i "^http/" "$temp_headers" | cut -d' ' -f2 2>/dev/null || echo "0")
                rm -f "$temp_response" "$temp_headers"
                
                case "$http_code" in
                    400) failures["provider_invalid_request"]=1 ;;
                    401) failures["provider_authentication"]=1 ;;
                    402) failures["provider_billing"]=1 ;;
                    403) failures["provider_permission"]=1 ;;
                    404) failures["provider_model_unavailable"]=1 ;;
                    429) failures["provider_rate_limit"]=1 ;;
                    *)
                        if [[ ${http_code} -ge 500 ]]; then
                            failures["provider_server_error"]=1
                        else
                            failures["provider_http_error"]=1
                        fi
                        ;;
                esac
                
                # Break on certain errors
                if [[ "$http_code" =~ ^(400|401|402|404)$ ]]; then
                    break
                fi
            fi
            
            # Sleep before retry
            local sleep_time=$((2**attempt))
            [[ $sleep_time -gt 20 ]] && sleep_time=20
            sleep "$sleep_time" 2>/dev/null || true
        done
    done
    
    # Determine final failure reason
    local precedence=("provider_usage_limit" "provider_billing" "provider_authentication" "provider_permission" "provider_rate_limit" \
                      "provider_invalid_request" "provider_model_unavailable" "provider_server_error" \
                      "provider_timeout" "provider_transport" "provider_response_too_large" "provider_invalid_json" \
                      "provider_missing_fields" "provider_incomplete_finish" "provider_empty_content" \
                      "provider_invalid_response" "provider_http_error")
    
    for reason in "${precedence[@]}"; do
        if [[ -n "${failures[$reason]:-}" ]]; then
            translation_failure "$reason"
        fi
    done
    
    translation_failure "worker_failed"
}

main() {
    local node=""
    
    # Parse arguments
    while [[ $# -gt 0 ]]; do
        case $1 in
            --node)
                node="$2"
                shift 2
                ;;
            *)
                echo "Unknown option: $1" >&2
                exit 1
                ;;
        esac
    done
    
    if [[ -z "$node" ]]; then
        echo "Error: --node is required" >&2
        exit 1
    fi
    
    # Load environment
    if [[ "$node" == "node5" ]] && [[ "${OSTYPE:-}" == "msys" || "${OSTYPE:-}" == "win32" ]] && [[ -n "${LOCALAPPDATA:-}" ]]; then
        load_provider_environment "$LOCALAPPDATA/OpenClawNode5Abstractions/.env"
    else
        load_provider_environment
    fi
    
    # Read input
    local raw
    raw=$(dd bs=$MAX_REQUEST_BYTES count=1 2>/dev/null)
    
    # Check size
    if [[ ${#raw} -gt $MAX_REQUEST_BYTES ]]; then
        translation_failure "request exceeds limit"
    fi
    
    # Parse JSON
    if ! jq -e 'type == "object"' <<<"$raw" >/dev/null 2>&1; then
        translation_failure "worker_input_or_system"
    fi
    
    # Translate
    local response
    response=$(translate "$raw" "$node" "${OPENROUTER_API_KEY:-}")
    
    # Add diagnostic contract
    response=$(jq -c '. + {"diagnostic_contract":"provider-errors-v2"}' <<<"$response")
    
    # Check response size
    local response_size
    response_size=$(jq -c <<<"$response" | wc -c)
    if [[ $response_size -gt $MAX_RESPONSE_BYTES ]]; then
        translation_failure "response exceeds limit"
    fi
    
    # Output response
    echo "$response"
    exit 0
}

# Run main function
main "$@"
