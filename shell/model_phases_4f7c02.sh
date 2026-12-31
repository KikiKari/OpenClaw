#!/usr/bin/env bash
# abstraction-provenance: {"artifact_sha256": "1d4d7fbccff7b9946cca893fd18cbb16201213f80af46a085e552a945304ed11", "source_sha256": "4f7c02e40f39e055582e8bf8c5fdbe0a2ca122768754bf98dad962b82951d657", "target_language": "shell"}
# model_phases.py — portiert nach shell
# Quelle: python, Manager: model_phases.py
# Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# Associative-array representation:
# - State and node-state dictionaries are Bash associative arrays.
# - Cycle nodes are stored in modellzyklus.nodes.count and
#   modellzyklus.nodes.<index>.
# - Pending-entry IDs are stored in <collection>.count and
#   <collection>.id.<index>; entry fields use <collection>.<id>.<field>.
# - run_pass receives node, phase, and cycle end, then populates PASS_RESULT.
# - save receives the name of the state associative array.
declare -gA PHASE_MODELS_EXTERNAL=(
    [0]="openrouter/deepseek/deepseek-v4.1-flash-1017"
    [1]="openrouter/z-ai/glm-5.3"
    [2]="openrouter/qwen/qwen3-coder-next"
    [3]="openai/gpt-6-luna"
)
declare -gA PHASE_MODELS_HYBRID=(
    [0]="ollama/gemma4:e4b"
    [1]="ollama/qwen3.5:9b"
    [2]="openai/gpt-6-luna"
    [3]="openrouter/auto-code"
)
declare -gA PHASE_MODELS_LOCAL=(
    [0]="ollama/mimo-v2.6:9b"
    [1]="ollama/qwen3.5:9b"
    [2]="ollama/gemma4:e4b"
    [3]="ollama/qwen3.5:4b"
)
declare -gA PASS_RESULT=()
declare -gA GATEWAY_TOTALS=()

gateway_clock() {
    date +%s
}

gateway_sleep() {
    sleep "$1"
}

gateway_truthy() {
    case "${1-}" in
        ""|0|false|False|FALSE|null|None) return 1 ;;
        *) return 0 ;;
    esac
}

gateway_is_number() {
    [[ ${1-} =~ ^[+-]?([0-9]+([.][0-9]*)?|[.][0-9]+)([eE][+-]?[0-9]+)?$ ]]
}

gateway_num_lt() {
    awk -v a="$1" -v b="$2" 'BEGIN { exit !(a < b) }'
}

gateway_num_ge() {
    awk -v a="$1" -v b="$2" 'BEGIN { exit !(a >= b) }'
}

gateway_num_add() {
    awk -v a="${1:-0}" -v b="${2:-0}" 'BEGIN { printf "%.15g", a + b }'
}

gateway_num_sub() {
    awk -v a="$1" -v b="$2" 'BEGIN { printf "%.15g", a - b }'
}

models_for_phase() {
    if (($# < 2 || $# > 3)); then
        printf '%s\n' "models_for_phase: expected phase, output-array-name, and optional override" >&2
        return 2
    fi

    local phase=$1
    local output_name=$2
    local override=${3-}
    local -n output_ref=$output_name

    case "$phase" in
        external) local -n models_ref=PHASE_MODELS_EXTERNAL ;;
        hybrid)   local -n models_ref=PHASE_MODELS_HYBRID ;;
        local)    local -n models_ref=PHASE_MODELS_LOCAL ;;
        *)
            printf '%s\n' "unknown translation phase" >&2
            return 2
            ;;
    esac

    output_ref=()
    if (($# == 3)) && gateway_truthy "$override"; then
        output_ref[0]=$override
        return 0
    fi

    local i
    for i in "${!models_ref[@]}"; do
        output_ref[${#output_ref[@]}]=${models_ref[$i]}
    done
}

next_phase() {
    if (($# != 3)); then
        printf '%s\n' "next_phase: expected node-state-array-name, cycle-end, and now" >&2
        return 2
    fi

    local node_state_name=$1
    local cycle_end=$2
    local now=$3
    local -n node_state_ref=$node_state_name

    if gateway_num_ge "$now" "$cycle_end"; then
        return 0
    fi
    if ! gateway_truthy "${node_state_ref[external_finished]-}"; then
        printf '%s' "external"
    elif ! gateway_truthy "${node_state_ref[hybrid_finished]-}"; then
        printf '%s' "hybrid"
    else
        printf '%s' "local"
    fi
}

finish_phase() {
    if (($# != 2)); then
        printf '%s\n' "finish_phase: expected node-state-array-name and phase" >&2
        return 2
    fi

    local node_state_name=$1
    local phase=$2
    local -n node_state_ref=$node_state_name

    case "$phase" in
        external)
            node_state_ref[external_finished]=1
            ;;
        hybrid)
            if ! gateway_truthy "${node_state_ref[external_finished]-}"; then
                printf '%s\n' "external phase has not finished" >&2
                return 2
            fi
            node_state_ref[hybrid_finished]=1
            ;;
        local)
            ;;
        *)
            printf '%s\n' "unknown translation phase" >&2
            return 2
            ;;
    esac
}

can_retry_failed() {
    if (($# < 2 || $# > 3)); then
        printf '%s\n' "can_retry_failed: expected entry-array-name, phase, and optional now" >&2
        return 2
    fi

    local entry_name=$1
    local phase=$2
    local now=${3-}
    local -n entry_ref=$entry_name

    if [[ ${entry_ref[status]-} != failed ]]; then
        return 1
    fi

    local old=${entry_ref[job.model_phase]-}
    if [[ $old == external && $phase == hybrid ]] ||
       [[ $old == hybrid && $phase == local ]]; then
        return 0
    fi

    local retryable_capacity=0
    [[ ${entry_ref[failure_reason]-} == worker_capacity ]] && retryable_capacity=1

    if [[ $old != "$phase" ]] ||
       { [[ $phase != local ]] && ((retryable_capacity == 0)); }; then
        return 1
    fi

    local failed_at=${entry_ref[failed_at]-}
    if [[ -z $failed_at || $failed_at == true || $failed_at == false ]] ||
       ! gateway_is_number "$failed_at"; then
        return 1
    fi

    if (($# == 2)); then
        now=$(gateway_clock)
    fi
    gateway_is_number "$now" || return 1

    awk -v current="$now" -v failed="$failed_at" \
        'BEGIN { exit !((current - failed) >= 300) }'
}

run_gateway_cycle() {
    if (($# < 5 || $# > 11)); then
        printf '%s\n' "run_gateway_cycle: expected state, nodes, local-nodes, run-pass, save, and optional settings" >&2
        return 2
    fi

    local state_name=$1
    local nodes_name=$2
    local local_nodes_name=$3
    local run_pass=$4
    local save=$5
    local clock=${6:-gateway_clock}
    local sleeper=${7:-gateway_sleep}
    local duration=${8:-21600}
    local pending_collection=${9:-auftraege}
    local priority=${10-}
    local -n state_ref=$state_name
    local -n nodes_ref=$nodes_name
    local -n local_nodes_ref=$local_nodes_name

    if ! gateway_num_lt 0 "$duration"; then
        printf '%s\n' "cycle duration must be positive" >&2
        return 2
    fi

    local now
    now=$("$clock")
    local cycle_start=${state_ref[modellzyklus.start]-}
    local cycle_end=${state_ref[modellzyklus.ende]-}
    local cycle_count=${state_ref[modellzyklus.nodes.count]-}
    local valid_cycle=0

    if gateway_is_number "$cycle_end" &&
       gateway_is_number "$cycle_start" &&
       [[ $cycle_count =~ ^[0-9]+$ ]] &&
       ! gateway_num_ge "$now" "$cycle_end"; then
        valid_cycle=1
    fi

    if ((valid_cycle == 0)); then
        cycle_start=$now
        cycle_end=$(gateway_num_add "$now" "$duration")
        cycle_count=0
        state_ref[modellzyklus.start]=$cycle_start
        state_ref[modellzyklus.ende]=$cycle_end
        state_ref[modellzyklus.status]=1

        local -A seen_nodes=()
        local node
        for node in "${nodes_ref[@]}"; do
            if [[ ! ${seen_nodes["node:$node"]+present} ]]; then
                seen_nodes["node:$node"]=1
                state_ref[modellzyklus.nodes.$cycle_count]=$node
                cycle_count=$((cycle_count + 1))
            fi
        done
        state_ref[modellzyklus.nodes.count]=$cycle_count

        if (($# >= 10)); then
            state_ref[modellzyklus.prioritaet]=$priority
        fi
        "$save" "$state_name"
    fi

    GATEWAY_TOTALS=(
        [erzeugt]=0
        [uebersprungen]=0
        [verworfen]=0
        [dateien]=0
    )
    local unassigned=0

    gateway_add_result() {
        local result_name=$1
        local -n result_ref=$result_name
        local key
        for key in erzeugt uebersprungen verworfen dateien; do
            GATEWAY_TOTALS[$key]=$(gateway_num_add \
                "${GATEWAY_TOTALS[$key]}" "${result_ref[$key]-0}")
        done
        unassigned=$(gateway_num_add "$unassigned" "${result_ref[nicht_zugeordnet]-0}")
    }

    gateway_finish_cycle() {
        local unresolved=0
        local pending_count=${state_ref[$pending_collection.count]-0}
        local i entry_id status accepted model_cycle job_model_cycle
        if [[ ! $pending_count =~ ^[0-9]+$ ]]; then
            pending_count=0
        fi

        for ((i = 0; i < pending_count; i++)); do
            entry_id=${state_ref[$pending_collection.id.$i]-}
            [[ -n $entry_id ]] || continue
            status=${state_ref[$pending_collection.$entry_id.status]-}
            model_cycle=${state_ref[$pending_collection.$entry_id.job.model_cycle]-}
            [[ -n ${state_ref[$pending_collection.$entry_id.job.present]-} ]] || continue
            [[ $model_cycle == "$cycle_start" ]] || continue
            accepted=${state_ref[$pending_collection.$entry_id.accepted]-}
            if [[ $status != completed ]] || ! gateway_truthy "$accepted"; then
                unresolved=$((unresolved + 1))
            fi
        done

        local unfinished_nodes=0 node node_key external_finished hybrid_finished
        for ((i = 0; i < cycle_count; i++)); do
            node=${state_ref[modellzyklus.nodes.$i]-}
            node_key="modellzyklus.status.$node."
            external_finished=${state_ref[${node_key}external_finished]-}
            hybrid_finished=${state_ref[${node_key}hybrid_finished]-}
            if ! gateway_truthy "$external_finished" ||
               ! gateway_truthy "$hybrid_finished"; then
                unfinished_nodes=$((unfinished_nodes + 1))
            fi
        done

        GATEWAY_TOTALS[verworfen]=$(gateway_num_add \
            "$unassigned" "$((unresolved + unfinished_nodes))")
    }

    while ! gateway_num_ge "$("$clock")" "$cycle_end"; do
        local started=0
        local phase node node_key result_key

        for phase in external hybrid; do
            for ((i = 0; i < cycle_count; i++)); do
                if gateway_num_ge "$("$clock")" "$cycle_end"; then
                    gateway_finish_cycle
                    return 0
                fi

                node=${state_ref[modellzyklus.nodes.$i]-}
                node_key="modellzyklus.status.$node."
                if gateway_truthy "${state_ref[${node_key}${phase}_finished]-}"; then
                    continue
                fi
                if [[ $phase == hybrid ]] &&
                   ! gateway_truthy "${state_ref[${node_key}external_finished]-}"; then
                    continue
                fi

                PASS_RESULT=()
                "$run_pass" "$node" "$phase" "$cycle_end"
                for result_key in "${!PASS_RESULT[@]}"; do
                    :
                done
                started=$(gateway_num_add "$started" "${PASS_RESULT[gestartet]-0}")
                gateway_add_result PASS_RESULT

                if gateway_truthy "${PASS_RESULT[zeitfenster_abgelaufen]-}"; then
                    gateway_finish_cycle
                    return 0
                fi
                if ! gateway_truthy "${PASS_RESULT[node_nicht_verfuegbar]-}"; then
                    if [[ $phase == external ]]; then
                        state_ref[${node_key}external_finished]=1
                    else
                        state_ref[${node_key}hybrid_finished]=1
                    fi
                    "$save" "$state_name"
                fi
            done
        done

        local progress=0
        local failed=0
        local local_node is_local pending_count entry_id selected_node model_cycle status accepted has_collect
        for ((i = 0; i < cycle_count; i++)); do
            if gateway_num_ge "$("$clock")" "$cycle_end"; then
                break
            fi

            node=${state_ref[modellzyklus.nodes.$i]-}
            node_key="modellzyklus.status.$node."
            if ! gateway_truthy "${state_ref[${node_key}hybrid_finished]-}"; then
                continue
            fi

            is_local=0
            for local_node in "${local_nodes_ref[@]}"; do
                if [[ $local_node == "$node" ]]; then
                    is_local=1
                    break
                fi
            done

            phase=local
            if ((is_local == 0)); then
                phase=collect
                has_collect=0
                pending_count=${state_ref[$pending_collection.count]-0}
                if [[ ! $pending_count =~ ^[0-9]+$ ]]; then
                    pending_count=0
                fi
                for ((j = 0; j < pending_count; j++)); do
                    entry_id=${state_ref[$pending_collection.id.$j]-}
                    [[ -n $entry_id ]] || continue
                    selected_node=${state_ref[$pending_collection.$entry_id.job.selected_node]-}
                    model_cycle=${state_ref[$pending_collection.$entry_id.job.model_cycle]-}
                    status=${state_ref[$pending_collection.$entry_id.status]-}
                    accepted=${state_ref[$pending_collection.$entry_id.accepted]-}
                    if [[ $selected_node == "$node" &&
                          $model_cycle == "$cycle_start" ]] &&
                       { [[ $status == submitted ]] ||
                         { [[ $status == completed ]] &&
                           ! gateway_truthy "$accepted"; }; }; then
                        has_collect=1
                        break
                    fi
                done
                ((has_collect == 1)) || continue
            fi

            PASS_RESULT=()
            "$run_pass" "$node" "$phase" "$cycle_end"
            started=$(gateway_num_add "$started" "${PASS_RESULT[gestartet]-0}")
            gateway_add_result PASS_RESULT
            progress=$(gateway_num_add "$progress" "${PASS_RESULT[erzeugt]-0}")
            if gateway_truthy "${PASS_RESULT[verworfen]-0}" ||
               gateway_truthy "${PASS_RESULT[node_nicht_verfuegbar]-}"; then
                failed=1
            fi
            if gateway_truthy "${PASS_RESULT[zeitfenster_abgelaufen]-}"; then
                gateway_finish_cycle
                return 0
            fi
        done

        if ! gateway_truthy "$progress"; then
            local remaining pause_for
            remaining=$(gateway_num_sub "$cycle_end" "$("$clock")")
            if gateway_num_lt 30 "$remaining"; then
                pause_for=30
            elif gateway_num_lt "$remaining" 0; then
                pause_for=0
            else
                pause_for=$remaining
            fi
            "$sleeper" "$pause_for"
        fi
    done

    gateway_finish_cycle
}
