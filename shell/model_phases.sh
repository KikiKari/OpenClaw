#!/usr/bin/env bash
# abstraction-provenance: {"artifact_sha256": "3602a27aaa045a3ae2455dd89c0e9347a33a2d3846101fa94ead663538a876d2", "source_sha256": "5bf001ff6b0527b1a03b42a9ae02210c2ace62c9ee2fe6a52ff79da926cb43ba", "target_language": "shell"}
# model_phases.py — portiert nach shell
# Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/model_phases.py
# Erzeugt: 2026-11-30 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# Configured translation model chains for each execution phase.

declare -A PHASE_MODELS=(
    ["external"]="openai/gpt-6.1-terra openrouter/qwen/qwen3-coder openrouter/deepseek/deepseek-v3 openrouter/qwen/qwen3-235b-a22b-2507 openai/gpt-5.6-terra openrouter/meta-llama/llama-4-maverick openai/gpt-5.4-mini openai/gpt-5.6-luna openai/gpt-5.6-sol openrouter/auto"
    ["hybrid"]="openrouter/qwen/qwen3-235b-a22b-2507 openrouter/qwen/qwen3-coder openrouter/deepseek/deepseek-v3 openai/gpt-6.1-terra openai/gpt-5.6-terra ollama/deepcoder:14b-preview-q4_K_M ollama/gemma4:12b ollama/ministral-3:14b ollama/deepseek-r1:8b ollama/ministral-3:8b ollama/nemotron-3-nano:4b openrouter/auto"
    ["local"]="ollama/deepcoder:14b-preview-q4_K_M ollama/gemma4:12b ollama/ministral-3:14b ollama/deepseek-r1:8b ollama/ministral-3:8b ollama/qwen3:8b ollama/nemotron-3-nano:4b ollama/gemma4:e4b ollama/llama3.2:3b"
)

models_for_phase() {
    local phase="$1"
    local override="${2:-}"

    if [[ ! -v PHASE_MODELS["$phase"] ]]; then
        echo "unknown translation phase" >&2
        return 1
    fi

    if [[ -n "$override" ]]; then
        echo "$override"
    else
        echo "${PHASE_MODELS[$phase]}"
    fi
}

next_phase() {
    local node_state="$1"
    local cycle_end="$2"
    local now="$3"

    if (( $(echo "$now >= $cycle_end" | bc -l) )); then
        echo "null"
        return
    fi

    if [[ "$(jq -r '.external_finished // false' <<<"$node_state")" == "false" ]]; then
        echo "external"
        return
    fi

    if [[ "$(jq -r '.hybrid_finished // false' <<<"$node_state")" == "false" ]]; then
        echo "hybrid"
        return
    fi

    echo "local"
}

finish_phase() {
    local node_state_file="$1"
    local phase="$2"

    case "$phase" in
        "external")
            jq '.external_finished = true' "$node_state_file" > /tmp/node_state_tmp.json && mv /tmp/node_state_tmp.json "$node_state_file"
            ;;
        "hybrid")
            if [[ "$(jq -r '.external_finished // false' "$node_state_file")" == "false" ]]; then
                echo "external phase has not finished" >&2
                return 1
            fi
            jq '.hybrid_finished = true' "$node_state_file" > /tmp/node_state_tmp.json && mv /tmp/node_state_tmp.json "$node_state_file"
            ;;
        "local")
            ;;
        *)
            echo "unknown translation phase" >&2
            return 1
            ;;
    esac
}

can_retry_failed() {
    local entry="$1"
    local phase="$2"
    local now="${3:-$(date +%s)}"

    if [[ "$(jq -r 'type' <<<"$entry")" != "object" ]] || [[ "$(jq -r '.status // empty' <<<"$entry")" != "failed" ]]; then
        echo "false"
        return
    fi

    local job
    job="$(jq -r '.job // empty' <<<"$entry")"
    if [[ "$(jq -r 'type' <<<"$job")" != "object" ]]; then
        echo "false"
        return
    fi

    local old
    old="$(jq -r '.job.model_phase // empty' <<<"$entry")"
    if [[ ("$old" == "external" && "$phase" == "hybrid") || ("$old" == "hybrid" && "$phase" == "local") ]]; then
        echo "true"
        return
    fi

    local failed_at reason
    failed_at="$(jq -r '.failed_at // empty' <<<"$entry")"
    reason="$(jq -r '.failure_reason // empty' <<<"$entry")"
    
    local retryable_capacity
    if [[ "$reason" == "worker_capacity" ]]; then
        retryable_capacity="true"
    else
        retryable_capacity="false"
    fi

    if [[ "$old" == "$phase" ]] && ([[ "$phase" == "local" ]] || [[ "$retryable_capacity" == "true" ]]) &&
       [[ "$failed_at" =~ ^[0-9]+(\.[0-9]+)?$ ]] && (( $(echo "$now - $failed_at >= 300" | bc -l) )); then
        echo "true"
    else
        echo "false"
    fi
}

run_gateway_cycle() {
    local state_file="$1"
    local nodes_file="$2"
    local local_nodes_file="$3"
    local run_pass_cmd="$4"
    local save_cmd="$5"
    local clock="${6:-$(date +%s)}"
    local sleep_cmd="${7:-sleep}"
    local duration="${8:-21600}"
    local pending_collection="${9:-auftraege}"
    local priority="${10:-}"

    if (( duration <= 0 )); then
        echo "cycle duration must be positive" >&2
        return 1
    fi

    local now
    now="$clock"
    
    local cycle
    cycle="$(jq -r '.modellzyklus // empty' "$state_file")"
    
    if [[ "$(jq -r 'type' <<<"$cycle")" != "object" ]] || (( $(echo "$now >= ($cycle | .ende // 0)" | bc -l) )); then
        local nodes_json
        nodes_json="$(jq -c 'unique' "$nodes_file")"
        cycle=$(jq -n --argjson start "$now" --argjson end "$((now + duration))" --argjson nodes "$nodes_json" '{start: $start, ende: $end, nodes: $nodes, status: {}}')
        if [[ -n "$priority" ]]; then
            cycle=$(jq --arg priority "$priority" '. + {prioritaet: $priority}' <<<"$cycle")
        fi
        jq --argjson cycle "$cycle" '.modellzyklus = $cycle' "$state_file" > /tmp/state_tmp.json && mv /tmp/state_tmp.json "$state_file"
        eval "$save_cmd"
    fi

    declare -A totals=(["erzeugt"]=0 ["uebersprungen"]=0 ["verworfen"]=0 ["dateien"]=0)
    local unassigned=0

    add() {
        local result="$1"
        for key in erzeugt uebersprungen verworfen dateien; do
            totals["$key"]=$((totals["$key"] + $(jq -r ".$key // 0" <<<"$result")))
        done
        unassigned=$((unassigned + $(jq -r ".nicht_zugeordnet // 0" <<<"$result")))
    }

    finish() {
        local unresolved=0
        local entries
        entries="$(jq -r --arg collection "$pending_collection" '.[$collection] // {} | to_entries[]' "$state_file" 2>/dev/null || echo "")"
        
        while IFS= read -r line; do
            if [[ -z "$line" ]]; then continue; fi
            
            local entry
            entry="$(jq -r '.value' <<<"$line")"
            
            if [[ "$(jq -r 'type' <<<"$entry")" != "object" ]] || [[ "$(jq -r '.job | type' <<<"$entry" 2>/dev/null)" != "object" ]]; then
                continue
            fi
            
            local job_cycle
            job_cycle="$(jq -r '.job.model_cycle // empty' <<<"$entry")"
            local cycle_start
            cycle_start="$(jq -r '.modellzyklus.start' "$state_file")"
            
            if [[ "$job_cycle" != "$cycle_start" ]]; then
                continue
            fi
            
            local status accepted
            status="$(jq -r '.status // empty' <<<"$entry")"
            accepted="$(jq -r '.accepted // false' <<<"$entry")"
            
            if [[ "$status" != "completed" ]] || [[ "$accepted" != "true" ]]; then
                unresolved=$((unresolved + 1))
            fi
        done <<< "$entries"

        local unfinished_nodes=0
        local cycle_nodes
        cycle_nodes="$(jq -r '.modellzyklus.nodes[]' "$state_file" 2>/dev/null || true)"
        
        while IFS= read -r node; do
            if [[ -z "$node" ]]; then continue; fi
            
            local external_finished hybrid_finished
            external_finished="$(jq -r --arg node "$node" '.modellzyklus.status[$node].external_finished // false' "$state_file")"
            hybrid_finished="$(jq -r --arg node "$node" '.modellzyklus.status[$node].hybrid_finished // false' "$state_file")"
            
            if [[ "$external_finished" != "true" ]] || [[ "$hybrid_finished" != "true" ]]; then
                unfinished_nodes=$((unfinished_nodes + 1))
            fi
        done <<< "$cycle_nodes"

        totals["verworfen"]=$((unassigned + unresolved + unfinished_nodes))
        
        jq -n --argjson totals "$(printf '{"%s": %d}' $(printf '%s ' "${!totals[@]}") $(printf '%s ' "${totals[@]}"))" '$totals'
    }

    while (( $(echo "$clock < ($(jq -r '.modellzyklus.ende' "$state_file") // 0)" | bc -l) )); do
        for phase in external hybrid; do
            local cycle_nodes
            cycle_nodes="$(jq -r '.modellzyklus.nodes[]' "$state_file" 2>/dev/null || true)"
            
            while IFS= read -r node; do
                if [[ -z "$node" ]]; then continue; fi
                
                if (( $(echo "$clock >= ($(jq -r '.modellzyklus.ende' "$state_file") // 0)" | bc -l) )); then
                    finish
                    return
                fi
                
                local node_state_file="/tmp/node_state_$node.json"
                jq -r --arg node "$node" '.modellzyklus.status[$node] // {}' "$state_file" > "$node_state_file"
                
                local phase_finished
                phase_finished="$(jq -r --arg phase "${phase}_finished" '.[$phase] // false' "$node_state_file")"
                
                if [[ "$phase_finished" == "true" ]]; then
                    rm -f "$node_state_file"
                    continue
                fi
                
                if [[ "$phase" == "hybrid" ]]; then
                    local external_finished
                    external_finished="$(jq -r '.external_finished // false' "$node_state_file")"
                    if [[ "$external_finished" != "true" ]]; then
                        rm -f "$node_state_file"
                        continue
                    fi
                fi
                
                local result
                result="$($run_pass_cmd "$node" "$phase" "$(jq -r '.modellzyklus.ende' "$state_file")")"
                add "$result"
                
                local zeitfenster_abgelaufen
                zeitfenster_abgelaufen="$(jq -r '.zeitfenster_abgelaufen // false' <<<"$result")"
                if [[ "$zeitfenster_abgelaufen" == "true" ]]; then
                    finish
                    return
                fi
                
                local node_nicht_verfuegbar gestartet
                node_nicht_verfuegbar="$(jq -r '.node_nicht_verfuegbar // false' <<<"$result")"
                gestartet="$(jq -r '.gestartet // 1' <<<"$result")"
                
                if [[ "$node_nicht_verfuegbar" != "true" ]] && (( gestartet > 0 )); then
                    finish_phase "$node_state_file" "$phase"
                    
                    local updated_node_state
                    updated_node_state="$(cat "$node_state_file")"
                    jq --argjson state "$updated_node_state" --arg node "$node" '.modellzyklus.status[$node] = $state' "$state_file" > /tmp/state_tmp.json && mv /tmp/state_tmp.json "$state_file"
                    eval "$save_cmd"
                fi
                
                rm -f "$node_state_file"
            done <<< "$cycle_nodes"
        done
        
        local progress=0
        local failed=false
        
        local cycle_nodes
        cycle_nodes="$(jq -r '.modellzyklus.nodes[]' "$state_file" 2>/dev/null || true)"
        
        while IFS= read -r node; do
            if [[ -z "$node" ]]; then continue; fi
            
            if (( $(echo "$clock >= ($(jq -r '.modellzyklus.ende' "$state_file") // 0)" | bc -l) )); then
                break
            fi
            
            if ! grep -q "^$node$" "$local_nodes_file" 2>/dev/null; then
                continue
            fi
            
            local hybrid_finished
            hybrid_finished="$(jq -r --arg node "$node" '.modellzyklus.status[$node].hybrid_finished // false' "$state_file")"
            if [[ "$hybrid_finished" != "true" ]]; then
                continue
            fi
            
            local result
            result="$($run_pass_cmd "$node" "local" "$(jq -r '.modellzyklus.ende' "$state_file")")"
            add "$result"
            
            progress=$((progress + $(jq -r '.erzeugt // 0' <<<"$result")))
            
            local verworfen node_nicht_verfuegbar
            verworfen="$(jq -r '.verworfen // 0' <<<"$result")"
            node_nicht_verfuegbar="$(jq -r '.node_nicht_verfuegbar // false' <<<"$result")"
            
            if (( verworfen > 0 )) || [[ "$node_nicht_verfuegbar" == "true" ]]; then
                failed=true
            fi
            
            local zeitfenster_abgelaufen
            zeitfenster_abgelaufen="$(jq -r '.zeitfenster_abgelaufen // false' <<<"$result")"
            if [[ "$zeitfenster_abgelaufen" == "true" ]]; then
                finish
                return
            fi
        done <<< "$cycle_nodes"
        
        if (( progress == 0 )); then
            local pending=false
            local entries
            entries="$(jq -r --arg collection "$pending_collection" '.[$collection] // {} | to_entries[]' "$state_file" 2>/dev/null || echo "")"
            
            while IFS= read -r line; do
                if [[ -z "$line" ]]; then continue; fi
                
                local entry
                entry="$(jq -r '.value' <<<"$line")"
                
                if [[ "$(jq -r 'type' <<<"$entry")" != "object" ]] || [[ "$(jq -r '.status // empty' <<<"$entry")" != "failed" ]]; then
                    continue
                fi
                
                if [[ "$(jq -r '.job | type' <<<"$entry" 2>/dev/null)" != "object" ]]; then
                    continue
                fi
                
                local model_phase
                model_phase="$(jq -r '.job.model_phase // empty' <<<"$entry")"
                if [[ ! " external hybrid local " =~ " $model_phase " ]]; then
                    continue
                fi
                
                local failed_at
                failed_at="$(jq -r '.failed_at // empty' <<<"$entry")"
                local cycle_start
                cycle_start="$(jq -r '.modellzyklus.start' "$state_file")"
                
                if [[ "$failed_at" =~ ^[0-9]+(\.[0-9]+)?$ ]] && (( $(echo "$failed_at >= $cycle_start" | bc -l) )); then
                    pending=true
                    break
                fi
            done <<< "$entries"
            
            if [[ "$failed" != "true" ]] && [[ "$pending" != "true" ]]; then
                break
            fi
            
            local remaining
            remaining=$(($(jq -r '.modellzyklus.ende' "$state_file") - clock))
            if (( remaining <= 0 )); then
                break
            fi
            
            local sleep_time
            sleep_time=$((remaining < 300 ? remaining : 300))
            $sleep_cmd "$sleep_time"
        fi
    done
    
    finish
}
