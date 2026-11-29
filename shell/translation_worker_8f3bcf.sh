#!/bin/bash
# abstraction-provenance: {"artifact_sha256": "d06c5104aa20c617d8ac99966251b7f3111223b26b132a82b894aa968ebc04f0", "source_sha256": "8f3bcfeb907857210afe8682d8b39371aa2b135cef0d4ae2ff8cc04bbf3eef79", "target_language": "shell"}
# translation_worker.py — portiert nach shell
# Quelle: python, workspace@local:abstraction-manager/development/translation_worker.py
# Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# Experimental JSON/stdin translation worker; not the historical runner.
#
# The launcher must execute this process on the authorized node. --node is an
# operator configuration check, not cryptographic proof of execution location.

readonly API_URL="https://openrouter.ai/api/v1/chat/completions"
readonly MODELS=("qwen/qwen3-coder" "deepseek/deepseek-chat-v3.1" "z-ai/glm-4.6" "mistralai/codestral-2508" "qwen/qwen-2.5-coder-32b-instruct")
readonly ATTEMPTS=3
readonly MODEL_TIMEOUT=240
readonly MAX_REQUEST_BYTES=1048576
readonly MAX_RESPONSE_BYTES=1048576

# Function to validate job structure
validate_job() {
    local job="$1"
    
    # Check if job is a valid JSON object
    if ! jq -e 'type == "object"' >/dev/null <<<"$job"; then
        return 1
    fi
    
    # Check required identity and input fields
    local required_fields=("id" "source_name" "source_language" "target_description" "system_prompt" "source_text" "selected_node")
    for field in "${required_fields[@]}"; do
        if ! jq -e --arg f "$field" '.[$f] | type == "string" and (. | length > 0)' >/dev/null <<<"$job"; then
            return 1
        fi
    done
    
    # Validate optional markup_hint if present
    if jq -e '.markup_hint | type != "string"' >/dev/null <<<"$job" 2>/dev/null; then
        return 1
    fi
    
    return 0
}

translate() {
    local job="$1"
    local node="$2"
    local api_key="$3"
    
    # Validate job
    if ! validate_job "$job"; then
        echo "invalid job" >&2
        return 1
    fi
    
    # Check node match
    local selected_node
    selected_node=$(jq -r '.selected_node' <<<"$job")
    if [[ "$selected_node" != "$node" ]]; then
        echo "job does not match configured node" >&2
        return 1
    fi
    
    # Check API key
    if [[ -z "${api_key// }" ]]; then
        echo "OPENROUTER_API_KEY is missing" >&2
        return 1
    fi
    
    # Build prompt
    local source_name source_language target_description system_prompt source_text
    source_name=$(jq -r '.source_name' <<<"$job")
    source_language=$(jq -r '.source_language' <<<"$job")
    target_description=$(jq -r '.target_description' <<<"$job")
    system_prompt=$(jq -r '.system_prompt' <<<"$job")
    source_text=$(jq -r '.source_text' <<<"$job")
    
    local prompt="Portiere die folgende Datei $source_name von $source_language nach $target_description."
    
    local markup_hint
    markup_hint=$(jq -r '.markup_hint // ""' <<<"$job")
    if [[ -n "$markup_hint" ]]; then
        prompt+=$'\n'"$markup_hint"
    fi
    
    prompt+=$'\n\n----- Beginn '"$source_name"$' -----\n'"$source_text"$'\n----- Ende '"$source_name"$' -----'
    
    # Get model settings
    local models=("${MODELS[@]}")
    local attempts="$ATTEMPTS"
    local model_timeout="$MODEL_TIMEOUT"
    
    if jq -e '.model_settings != null' >/dev/null <<<"$job"; then
        local settings
        settings=$(jq -c '.model_settings' <<<"$job")
        
        # Validate settings structure
        if ! jq -e 'type == "object"' >/dev/null <<<"$settings"; then
            echo "invalid model settings" >&2
            return 1
        fi
        
        # Validate models array
        if jq -e '.models | type == "array" and (length > 0) and (length <= 10)' >/dev/null <<<"$settings"; then
            local model_count
            model_count=$(jq '.models | length' <<<"$settings")
            for ((i=0; i<model_count; i++)); do
                if ! jq -e --argjson idx "$i" '.models[$idx] | type == "string" and (. | length > 0)' >/dev/null <<<"$settings"; then
                    echo "invalid model settings" >&2
                    return 1
                fi
            done
        else
            echo "invalid model settings" >&2
            return 1
        fi
        
        # Validate attempts
        if ! jq -e '.attempts | type == "number" and (. >= 1) and (. <= 3)' >/dev/null <<<"$settings"; then
            echo "invalid model settings" >&2
            return 1
        fi
        
        # Validate timeout
        if ! jq -e '.timeout_seconds | type == "number" and (. >= 1) and (. <= 240)' >/dev/null <<<"$settings"; then
            echo "invalid model settings" >&2
            return 1
        fi
        
        # Extract values
        readarray -t models < <(jq -r '.models[]' <<<"$settings")
        attempts=$(jq '.attempts' <<<"$settings")
        model_timeout=$(jq '.timeout_seconds' <<<"$settings")
    elif [[ -n "${ABSTRACTIONS_MODELL:-}" ]]; then
        models=("$ABSTRACTIONS_MODELL")
    fi
    
    # Try each model
    local model
    for model in "${models[@]}"; do
        for ((attempt=1; attempt<=attempts; attempt++)); do
            # Create payload
            local payload
            payload=$(jq -cn --arg model "$model" --arg system_prompt "$system_prompt" --arg prompt "$prompt" '{
                model: $model,
                messages: [
                    {role: "system", content: $system_prompt},
                    {role: "user", content: $prompt}
                ],
                temperature: 0.1,
                max_tokens: 8000
            }')
            
            # Make request
            local response_file response_code
            response_file=$(mktemp)
            trap "rm -f '$response_file'" EXIT
            
            if response_code=$(curl \
                --silent \
                --show-error \
                --write-out "%{http_code}" \
                --request POST \
                --header "Authorization: Bearer ${api_key// }" \
                --header "Content-Type: application/json" \
                --header "HTTP-Referer: https://github.com/KikiKari/Projects" \
                --header "X-Title: Abstractions Manager" \
                --data "$payload" \
                --max-time "$model_timeout" \
                --output "$response_file" \
                "$API_URL"); then
                
                # Check response size
                local response_size
                response_size=$(stat -c%s "$response_file" 2>/dev/null || echo 0)
                if (( response_size > MAX_RESPONSE_BYTES )); then
                    rm -f "$response_file"
                    continue
                fi
                
                # Process response
                if [[ "$response_code" -eq 200 ]]; then
                    local content finish_reason
                    content=$(jq -r '.choices[0].message.content // empty' "$response_file" 2>/dev/null || echo "")
                    finish_reason=$(jq -r '.choices[0].finish_reason // empty' "$response_file" 2>/dev/null || echo "")
                    
                    if [[ "$finish_reason" == "stop" ]] && [[ -n "${content// }" ]]; then
                        # Build success response
                        local id_val
                        id_val=$(jq -r '.id' <<<"$job")
                        local response
                        response=$(jq -n --arg id "$id_val" --arg code "$content" '{
                            id: $id,
                            status: "ok",
                            code: $code
                        }')
                        
                        echo "$response"
                        rm -f "$response_file"
                        return 0
                    fi
                elif [[ "$response_code" -ge 400 ]] && [[ "$response_code" -le 404 ]]; then
                    # Break on client errors
                    rm -f "$response_file"
                    break
                fi
            fi
            
            rm -f "$response_file"
            
            # Exponential backoff
            local sleep_time=$((2**attempt))
            if (( sleep_time > 20 )); then
                sleep_time=20
            fi
            sleep "$sleep_time"
        done
    done
    
    echo "no model returned a complete response" >&2
    return 1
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
                echo "Unknown argument: $1" >&2
                return 1
                ;;
        esac
    done
    
    if [[ -z "$node" ]]; then
        echo "Missing required argument --node" >&2
        return 1
    fi
    
    # Read input
    local raw_input
    raw_input=$(dd bs="$((MAX_REQUEST_BYTES + 1))" count=1 2>/dev/null)
    
    # Check input size
    local input_size=${#raw_input}
    if (( input_size > MAX_REQUEST_BYTES )); then
        echo "request exceeds limit" >&2
        return 1
    fi
    
    # Process job
    local response
    if response=$(translate "$raw_input" "$node" "${OPENROUTER_API_KEY:-}"); then
        # Check response size
        local response_bytes
        response_bytes=$(echo -n "$response" | wc -c)
        if (( response_bytes > MAX_RESPONSE_BYTES )); then
            echo "response exceeds limit" >&2
            return 1
        fi
        
        echo "$response"
        return 0
    else
        echo "translation worker failed" >&2
        return 1
    fi
}

main "$@"
