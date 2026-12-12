#!/usr/bin/env bash
# abstraction-provenance: {"artifact_sha256": "e6b2b30042fcce369584713764833be20265dcfab03d980a6833e507d561675b", "source_sha256": "7e97c2943a2a98c7793d10409722083d11d54efdb0bda40c99be12efcff72f21", "target_language": "shell"}
# model_phases.py — portiert nach shell
# Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/model_phases.py
# Erzeugt: 2026-12-12 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# Configured translation model chains for each execution phase.
declare -A PHASE_MODELS=(
    ["external"]="openrouter/deepseek/deepseek-v4.1-flash-1017 openrouter/z-ai/glm-5.3 openrouter/qwen/qwen3-coder-next openrouter/nvidia/nemotron-3-ultra-550b-a55b:free openai/gpt-6-luna"
    ["hybrid"]="ollama/gemma4:12b ollama/qwen3.5:9b openai/gpt-6-luna openrouter/nvidia/nemotron-3-ultra-550b-a55b:free openrouter/auto-code"
    ["local"]="ollama/mimo-v2.6:9b ollama/qwen3.5:9b ollama/gemma4:12b ollama/qwen3.5:4b ollama/gemma4:e4b"
)

# models_for_phase phase [override]
# Returns space-separated list of models for the given phase.
models_for_phase() {
    local phase="$1"
    local override="${2:-}"

    if [[ -z "${PHASE_MODELS[$phase]:-}" ]]; then
        echo "unknown translation phase" >&2
        return 1
    fi

    if [[ -n "$override" ]]; then
        echo "$override"
    else
        echo "${PHASE_MODELS[$phase]}"
    fi
}

# next_phase node_state_json cycle_end now
# Returns the next eligible phase for a node within a single cycle.
next_phase() {
    local node_state_json="$1"
    local cycle_end="$2"
    local now="$3"

    if (( now >= cycle_end )); then
        echo ""
        return 0
    fi

    # Check external_finished
    if ! echo "$node_state_json" | jq -e '.external_finished // false' >/dev/null 2>&1; then
        echo "external"
        return 0
    fi

    # Check hybrid_finished
    if ! echo "$node_state_json" | jq -e '.hybrid_finished // false' >/dev/null 2>&1; then
        echo "hybrid"
        return 0
    fi

    echo "local"
}

# finish_phase node_state_json phase
# Marks an external or hybrid pass complete, including terminal failure.
finish_phase() {
    local node_state_json="$1"
    local phase="$2"

    case "$phase" in
        external)
            echo "$node_state_json" | jq '.external_finished = true'
            ;;
        hybrid)
            if ! echo "$node_state_json" | jq -e '.external_finished == true' >/dev/null 2>&1; then
                echo "external phase has not finished" >&2
                return 1
            fi
            echo "$node_state_json" | jq '.hybrid_finished = true'
            ;;
        local)
            echo "$node_state_json"
            ;;
        *)
            echo "unknown translation phase" >&2
            return 1
            ;;
    esac
}

# can_retry_failed entry_json phase [now]
# Returns 0 if retry is allowed, 1 otherwise.
can_retry_failed() {
    local entry_json="$1"
    local phase="$2"
    local now="${3:-$(date +%s)}"

    # Check status == 'failed'
    if ! echo "$entry_json" | jq -e '.status == "failed"' >/dev/null 2>&1; then
        return 1
    fi

    # Check job exists
    if ! echo "$entry_json" | jq -e '.job | type == "object"' >/dev/null 2>&1; then
        return 1
    fi

    local old_phase
    old_phase=$(echo "$entry_json" | jq -r '.job.model_phase // empty')

    # Check phase transition rules
    if [[ "$old_phase" == "external" && "$phase" == "hybrid" ]] || \
       [[ "$old_phase" == "hybrid" && "$phase" == "local" ]]; then
        return 0
    fi

    # Check capacity rejection retry
    local failure_reason
    failure_reason=$(echo "$entry_json" | jq -r '.failure_reason // empty')
    local retryable_capacity=false
    if [[ "$failure_reason" == "worker_capacity" ]]; then
        retryable_capacity=true
    fi

    # Check same phase retry conditions
    if [[ "$old_phase" == "$phase" ]] && \
       { [[ "$phase" == "local" ]] || [[ "$retryable_capacity" == "true" ]]; }; then
        local failed_at
        failed_at=$(echo "$entry_json" | jq -r '.failed_at // empty')
        # Ensure failed_at is numeric and not boolean
        if [[ "$failed_at" =~ ^[0-9]+\.?[0-9]*$ ]] && \
           ! echo "$failed_at" | jq -e 'type == "boolean"' >/dev/null 2>&1; then
            local diff
            diff=$(echo "$now $failed_at" | awk '{print $1 - $2}')
            if (( $(echo "$diff >= 300" | bc -l) )); then
                return 0
            fi
        fi
    fi

    return 1
}

# run_gateway_cycle state_json nodes_json local_nodes_json run_pass_func save_func
# Simulates the gateway cycle logic in bash.
# Note: This is a conceptual translation; actual run_pass and save callbacks
# must be implemented externally or via helper functions.
run_gateway_cycle() {
    local state_json="$1"
    local nodes_json="$2"
    local local_nodes_json="$3"
    local run_pass_func="$4"
    local save_func="$5"
    local clock_func="${6:-date +%s}"
    local sleep_func="${7:-sleep}"
    local duration="${8:-$((6 * 60 * 60))}"
    local pending_collection="${9:-auftraege}"
    local priority="${10:-}"

    # Validate duration
    if (( duration <= 0 )); then
        echo "cycle duration must be positive" >&2
        return 1
    fi

    local now
    now=$($clock_func)
    local cycle_json
    cycle_json=$(echo "$state_json" | jq -r '.modellzyklus // empty')

    # Initialize cycle if missing or expired
    if [[ -z "$cycle_json" ]] || \
       ! echo "$cycle_json" | jq -e '.ende // 0' >/dev/null 2>&1 || \
       (( now >= $(echo "$cycle_json" | jq -r '.ende') )); then
        local start="$now"
        local end=$((now + duration))
        local nodes_list
        nodes_list=$(echo "$nodes_json" | jq -r '. | unique | .[]')
        cycle_json=$(jq -n \
            --argjson start "$start" \
            --argjson end "$end" \
            --argjson nodes "$(echo "$nodes_json" | jq -c '.')" \
            '{start: $start, ende: $end, nodes: $nodes, status: {}}')
        if [[ -n "$priority" ]]; then
            cycle_json=$(echo "$cycle_json" | jq --arg p "$priority" '.prioritaet = $p')
        fi
        state_json=$(echo "$state_json" | jq --argjson cycle "$cycle_json" '.modellzyklus = $cycle')
        $save_func "$state_json"
    fi

    local totals_erzeugt=0
    local totals_uebersprungen=0
    local totals_verworfen=0
    local totals_dateien=0
    local unassigned=0

    # Helper to add result to totals
    add_result() {
        local result_json="$1"
        totals_erzeugt=$((totals_erzeugt + $(echo "$result_json" | jq -r '.erzeugt // 0')))
        totals_uebersprungen=$((totals_uebersprungen + $(echo "$result_json" | jq -r '.uebersprungen // 0')))
        totals_verworfen=$((totals_verworfen + $(echo "$result_json" | jq -r '.verworfen // 0')))
        totals_dateien=$((totals_dateien + $(echo "$result_json" | jq -r '.dateien // 0')))
        unassigned=$((unassigned + $(echo "$result_json" | jq -r '.nicht_zugeordnet // 0')))
    }

    # Helper to compute final totals
    finish_cycle() {
        local unresolved=0
        local pending_entries
        pending_entries=$(echo "$state_json" | jq -r --arg col "$pending_collection" '.[$col] // {} | to_entries[] | .value // empty')
        while IFS= read -r entry; do
            [[ -z "$entry" ]] && continue
            local job
            job=$(echo "$entry" | jq -r '.job // empty')
            [[ "$job" == "null" || -z "$job" ]] && continue
            local job_model_cycle
            job_model_cycle=$(echo "$entry" | jq -r '.job.model_cycle // empty')
            [[ "$job_model_cycle" != "$(echo "$cycle_json" | jq -r '.start')" ]] && continue
            local status
            status=$(echo "$entry" | jq -r '.status // empty')
            local accepted
            accepted=$(echo "$entry" | jq -r '.accepted // false')
            if [[ "$status" != "completed" ]] || [[ "$accepted" != "true" ]]; then
                unresolved=$((unresolved + 1))
            fi
        done <<< "$pending_entries"

        local unfinished_nodes=0
        for node in $(echo "$cycle_json" | jq -r '.nodes[]'); do
            local ext_finished hybrid_finished
            ext_finished=$(echo "$cycle_json" | jq -r --arg n "$node" '.status[$n].external_finished // false')
            hybrid_finished=$(echo "$cycle_json" | jq -r --arg n "$node" '.status[$n].hybrid_finished // false')
            if [[ "$ext_finished" != "true" ]] || [[ "$hybrid_finished" != "true" ]]; then
                unfinished_nodes=$((unfinished_nodes + 1))
            fi
        done

        totals_verworfen=$((unassigned + unresolved + unfinished_nodes))
        echo "{\"erzeugt\": $totals_erzeugt, \"uebersprungen\": $totals_uebersprungen, \"verworfen\": $totals_verworfen, \"dateien\": $totals_dateien}"
    }

    # Main loop
    while (( now < $(echo "$cycle_json" | jq -r '.ende') )); do
        for phase in external hybrid; do
            for node in $(echo "$cycle_json" | jq -r '.nodes[]'); do
                now=$($clock_func)
                if (( now >= $(echo "$cycle_json" | jq -r '.ende') )); then
                    finish_cycle
                    return 0
                fi

                local node_status
                node_status=$(echo "$cycle_json" | jq -r --arg n "$node" '.status[$n] // {}')
                local phase_finished
                phase_finished=$(echo "$node_status" | jq -r --arg p "$phase" ".${p}_finished // false")
                if [[ "$phase_finished" == "true" ]]; then
                    continue
                fi

                if [[ "$phase" == "hybrid" ]] && [[ "$(echo "$node_status" | jq -r '.external_finished // false')" != "true" ]]; then
                    continue
                fi

                # Call run_pass_func with node, phase, cycle_end
                local result_json
                result_json=$($run_pass_func "$node" "$phase" "$(echo "$cycle_json" | jq -r '.ende')")
                add_result "$result_json"

                # Check for time window expired
                if [[ "$(echo "$result_json" | jq -r '.zeitfenster_abgelaufen // false')" == "true" ]]; then
                    finish_cycle
                    return 0
                fi

                # Check if we should finish the phase
                if [[ "$(echo "$result_json" | jq -r '.node_nicht_verfuegbar // false')" != "true" ]] && \
                   [[ "$(echo "$result_json" | jq -r '.gestartet // 1')" -gt 0 ]]; then
                    node_status=$(finish_phase "$node_status" "$phase")
                    cycle_json=$(echo "$cycle_json" | jq --arg n "$node" --argjson s "$node_status" '.status[$n] = $s')
                    state_json=$(echo "$state_json" | jq --argjson c "$cycle_json" '.modellzyklus = $c')
                    $save_func "$state_json"
                fi
            done
        done

        local progress=0
        local failed=false
        for node in $(echo "$cycle_json" | jq -r '.nodes[]'); do
            now=$($clock_func)
            if (( now >= $(echo "$cycle_json" | jq -r '.ende') )); then
                break
            fi

            # Check if node is in local_nodes and hybrid_finished
            if ! echo "$local_nodes_json" | jq -e --arg n "$node" '.[] | . == $n' >/dev/null 2>&1; then
                continue
            fi
            if [[ "$(echo "$cycle_json" | jq -r --arg n "$node" '.status[$n].hybrid_finished // false')" != "true" ]]; then
                continue
            fi

            local result_json
            result_json=$($run_pass_func "$node" "local" "$(echo "$cycle_json" | jq -r '.ende')")
            add_result "$result_json"
            progress=$((progress + $(echo "$result_json" | jq -r '.erzeugt // 0')))
            if [[ "$(echo "$result_json" | jq -r '.verworfen // false')" == "true" ]] || \
               [[ "$(echo "$result_json" | jq -r '.node_nicht_verfuegbar // false')" == "true" ]]; then
                failed=true
            fi
            if [[ "$(echo "$result_json" | jq -r '.zeitfenster_abgelaufen // false')" == "true" ]]; then
                finish_cycle
                return 0
            fi
        done

        if (( progress == 0 )); then
            local pending=false
            local pending_entries
            pending_entries=$(echo "$state_json" | jq -r --arg col "$pending_collection" '.[$col] // {} | to_entries[] | .value // empty')
            while IFS= read -r entry; do
                [[ -z "$entry" ]] && continue
                if [[ "$(echo "$entry" | jq -r '.status // empty')" == "failed" ]] && \
                   [[ "$(echo "$entry" | jq -r '.job // empty')" != "null" ]] && \
                   [[ "$(echo "$entry" | jq -r '.job.model_phase // empty')" =~ ^(external|hybrid|local)$ ]] && \
                   [[ "$(echo "$entry" | jq -r '.failed_at // empty')" =~ ^[0-9]+\.?[0-9]*$ ]]; then
                    pending=true
                    break
                fi
            done <<< "$pending_entries"

            if [[ "$failed" != "true" ]] && [[ "$pending" != "true" ]]; then
                break
            fi

            local remaining=$(( $(echo "$cycle_json" | jq -r '.ende') - now ))
            if (( remaining <= 0 )); then
                break
            fi
            $sleep_func $(( remaining < 300 ? remaining : 300 ))
        fi
    done

    finish_cycle
}
