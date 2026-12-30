#!/usr/bin/env bash
# abstraction-provenance: {"artifact_sha256": "ca6d3465627cfd92d9cb996c972979d7e6b97241b3b4169820110410f3d4f3fd", "source_sha256": "facf6bb54fcde84e25cd756a9234dc124fd68f3d9f0f68da5c77c0d64f0dea9a", "target_language": "shell"}
# model_phases.py — portiert nach shell
# Quelle: python, workspace@local:skills/script-abstractions-manager/scripts/model_phases.py
# Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

declare -a MODELS=()
declare -A PASS_RESULT=()
REPLY=

_model_error() {
    printf '%s\n' "$1" >&2
    return 2
}

_model_truthy() {
    case "${1-}" in
        ''|0|false|False|FALSE|null|None) return 1 ;;
        *) return 0 ;;
    esac
}

_model_number() {
    [[ ${1-} =~ ^-?([0-9]+([.][0-9]*)?|[.][0-9]+)([eE][+-]?[0-9]+)?$ ]]
}

_model_ge() {
    awk -v a="$1" -v b="$2" 'BEGIN { exit !(a >= b) }'
}

_model_gt() {
    awk -v a="$1" -v b="$2" 'BEGIN { exit !(a > b) }'
}

_model_le() {
    awk -v a="$1" -v b="$2" 'BEGIN { exit !(a <= b) }'
}

_model_eq() {
    awk -v a="$1" -v b="$2" 'BEGIN { exit !(a == b) }'
}

model_phases_clock() {
    REPLY=$(date +%s.%N)
}

model_phases_sleep() {
    sleep "$1"
}

models_for_phase() {
    local phase=${1-}
    local override=${2-}

    MODELS=()
    case "$phase" in
        external)
            MODELS=(
                "openrouter/deepseek/deepseek-v4.1-flash-1017"
                "openrouter/z-ai/glm-5.3"
                "openrouter/qwen/qwen3-coder-next"
                "openai/gpt-6-luna"
            )
            ;;
        hybrid)
            MODELS=(
                "ollama/gemma4:12b"
                "ollama/qwen3.5:9b"
                "openai/gpt-6-luna"
                "openrouter/auto-code"
            )
            ;;
        local)
            MODELS=(
                "ollama/mimo-v2.6:9b"
                "ollama/qwen3.5:9b"
                "ollama/gemma4:12b"
                "ollama/qwen3.5:4b"
                "ollama/gemma4:e4b"
            )
            ;;
        *)
            _model_error "unknown translation phase"
            return 2
            ;;
    esac

    if _model_truthy "$override"; then
        MODELS=("$override")
    fi
}

next_phase() {
    local node_state_name=${1:?}
    local cycle_end=${2:?}
    local now=${3:?}
    local -n _node_state=$node_state_name

    REPLY=
    if _model_ge "$now" "$cycle_end"; then
        return 0
    fi
    if ! _model_truthy "${_node_state[external_finished]-}"; then
        REPLY=external
    elif ! _model_truthy "${_node_state[hybrid_finished]-}"; then
        REPLY=hybrid
    else
        REPLY=local
    fi
}

finish_phase() {
    local node_state_name=${1:?}
    local phase=${2-}
    local -n _node_state=$node_state_name

    case "$phase" in
        external)
            _node_state[external_finished]=1
            ;;
        hybrid)
            if ! _model_truthy "${_node_state[external_finished]-}"; then
                _model_error "external phase has not finished"
                return 2
            fi
            _node_state[hybrid_finished]=1
            ;;
        local)
            ;;
        *)
            _model_error "unknown translation phase"
            return 2
            ;;
    esac
}

can_retry_failed() {
    local entry_name=${1:?}
    local phase=${2-}
    local now=${3-}
    local -n _entry=$entry_name

    REPLY=0
    [[ ${_entry[status]-} == failed ]] || return 0
    [[ ${_entry[job.present]-} == 1 ]] || return 0

    local old=${_entry[job.model_phase]-}
    if [[ $old == external && $phase == hybrid ]] ||
       [[ $old == hybrid && $phase == local ]]; then
        REPLY=1
        return 0
    fi

    local failed_at=${_entry[failed_at]-}
    local retryable_capacity=0
    [[ ${_entry[failure_reason]-} == worker_capacity ]] && retryable_capacity=1

    [[ $old == "$phase" ]] || return 0
    [[ $phase == local || $retryable_capacity == 1 ]] || return 0
    _model_number "$failed_at" || return 0

    if [[ -z $now ]]; then
        model_phases_clock
        now=$REPLY
    fi
    _model_number "$now" || return 0
    if awk -v n="$now" -v f="$failed_at" 'BEGIN { exit !((n - f) >= 300) }'; then
        REPLY=1
    fi
}

run_gateway_cycle() {
    local state_name=${1:?}
    local nodes_name=${2:?}
    local local_nodes_name=${3:?}
    local run_pass=${4:?}
    local save=${5:?}
    shift 5

    local clock=model_phases_clock
    local sleep_fn=model_phases_sleep
    local duration=21600
    local pending_collection=auftraege
    local priority_set=0
    local priority=
    local repeat_external_name=
    local option

    for option in "$@"; do
        case "$option" in
            clock=*) clock=${option#clock=} ;;
            sleep=*) sleep_fn=${option#sleep=} ;;
            duration=*) duration=${option#duration=} ;;
            pending_collection=*) pending_collection=${option#pending_collection=} ;;
            priority=*) priority_set=1; priority=${option#priority=} ;;
            repeat_external=*) repeat_external_name=${option#repeat_external=} ;;
            *) _model_error "unknown option: $option"; return 2 ;;
        esac
    done

    if ! _model_number "$duration" || ! _model_gt "$duration" 0; then
        _model_error "cycle duration must be positive"
        return 2
    fi

    local -n _state=$state_name
    local -n _nodes=$nodes_name
    local -n _local_nodes=$local_nodes_name
    local -a _repeat_external=()
    if [[ -n $repeat_external_name ]]; then
        local -n _repeat_ref=$repeat_external_name
        _repeat_external=("${_repeat_ref[@]}")
    fi

    "$clock"
    local now=$REPLY
    local cycle_start=${_state[modellzyklus.start]-}
    local cycle_end=${_state[modellzyklus.ende]-}

    if [[ -z $cycle_end ]] || _model_ge "$now" "$cycle_end"; then
        cycle_start=$now
        cycle_end=$(awk -v n="$now" -v d="$duration" 'BEGIN { printf "%.15g", n + d }')

        local -A seen_nodes=()
        local node index=0
        for node in "${_nodes[@]}"; do
            if [[ -z ${seen_nodes[$node]+x} ]]; then
                seen_nodes[$node]=1
                _state["modellzyklus.nodes.$index"]=$node
                ((index += 1))
            fi
        done

        _state[modellzyklus.start]=$cycle_start
        _state[modellzyklus.ende]=$cycle_end
        _state[modellzyklus.node_count]=$index
        _state[modellzyklus.status.present]=1
        if (( priority_set )); then
            _state[modellzyklus.prioritaet]=$priority
        else
            unset '_state[modellzyklus.prioritaet]'
        fi
        "$save" "$state_name"
    fi

    local erzeugt=0
    local uebersprungen=0
    local verworfen=0
    local dateien=0
    local unassigned=0

    _gateway_finish() {
        local pending_key prefix node idx phase status accepted job_cycle
        local unresolved=0
        local unfinished_nodes=0
        local pending_prefix="${pending_collection}."

        for pending_key in "${!_state[@]}"; do
            [[ $pending_key == "$pending_prefix"*".status" ]] || continue
            local entry_prefix=${pending_key%.status}
            [[ ${_state["$entry_prefix.job.present"]-} == 1 ]] || continue
            job_cycle=${_state["$entry_prefix.job.model_cycle"]-}
            _model_eq "${job_cycle:-nan}" "$cycle_start" || continue
            status=${_state[$pending_key]-}
            accepted=${_state["$entry_prefix.accepted"]-}
            if [[ $status != completed ]] || ! _model_truthy "$accepted"; then
                (( unresolved += 1 ))
            fi
        done

        local node_count=${_state[modellzyklus.node_count]-0}
        for ((idx = 0; idx < node_count; idx++)); do
            node=${_state["modellzyklus.nodes.$idx"]-}
            local all_finished=1
            for phase in external hybrid; do
                if ! _model_truthy "${_state["modellzyklus.status.$node.$phase"_finished]-}"; then
                    all_finished=0
                fi
            done
            (( all_finished )) || (( unfinished_nodes += 1 ))
        done

        verworfen=$((unassigned + unresolved + unfinished_nodes))
        printf 'erzeugt=%s\nuebersprungen=%s\nverworfen=%s\ndateien=%s\n' \
            "$erzeugt" "$uebersprungen" "$verworfen" "$dateien"
    }

    _gateway_add_result() {
        local key value
        for key in erzeugt uebersprungen verworfen dateien; do
            value=${PASS_RESULT[$key]-0}
            [[ $value =~ ^-?[0-9]+$ ]] || value=0
            case "$key" in
                erzeugt) erzeugt=$((erzeugt + value)) ;;
                uebersprungen) uebersprungen=$((uebersprungen + value)) ;;
                verworfen) verworfen=$((verworfen + value)) ;;
                dateien) dateien=$((dateien + value)) ;;
            esac
        done
        value=${PASS_RESULT[nicht_zugeordnet]-0}
        [[ $value =~ ^-?[0-9]+$ ]] || value=0
        unassigned=$((unassigned + value))
    }

    _gateway_has_node() {
        local needle=$1
        shift
        local candidate
        for candidate in "$@"; do
            [[ $candidate == "$needle" ]] && return 0
        done
        return 1
    }

    local idle_rounds=0
    local started progress failed node phase result_started result_progress result_flag
    local node_count=${_state[modellzyklus.node_count]-0}
    local i

    while :; do
        "$clock"
        now=$REPLY
        _model_ge "$now" "$cycle_end" && break

        started=0
        for phase in external hybrid; do
            for ((i = 0; i < node_count; i++)); do
                node=${_state["modellzyklus.nodes.$i"]-}
                "$clock"
                now=$REPLY
                if _model_ge "$now" "$cycle_end"; then
                    _gateway_finish
                    return 0
                fi

                local node_prefix="modellzyklus.status.$node."
                if _model_truthy "${_state["${node_prefix}${phase}_finished"]-}"; then
                    continue
                fi
                if [[ $phase == hybrid ]] &&
                   ! _model_truthy "${_state["${node_prefix}external_finished"]-}"; then
                    continue
                fi

                PASS_RESULT=()
                "$run_pass" "$node" "$phase" "$cycle_end"
                result_started=${PASS_RESULT[gestartet]-0}
                [[ $result_started =~ ^-?[0-9]+$ ]] || result_started=0
                started=$((started + result_started))
                _gateway_add_result

                if _model_truthy "${PASS_RESULT[zeitfenster_abgelaufen]-}"; then
                    _gateway_finish
                    return 0
                fi
                if ! _model_truthy "${PASS_RESULT[node_nicht_verfuegbar]-}"; then
                    local -A _phase_state=()
                    if _model_truthy "${_state["${node_prefix}external_finished"]-}"; then
                        _phase_state[external_finished]=1
                    fi
                    if _model_truthy "${_state["${node_prefix}hybrid_finished"]-}"; then
                        _phase_state[hybrid_finished]=1
                    fi
                    finish_phase _phase_state "$phase"
                    for result_flag in external_finished hybrid_finished; do
                        if _model_truthy "${_phase_state[$result_flag]-}"; then
                            _state["${node_prefix}${result_flag}"]=1
                        fi
                    done
                    "$save" "$state_name"
                fi
            done
        done

        progress=0
        failed=0
        for ((i = 0; i < node_count; i++)); do
            node=${_state["modellzyklus.nodes.$i"]-}
            "$clock"
            now=$REPLY
            _model_ge "$now" "$cycle_end" && break

            local is_local=0 is_repeat=0
            _gateway_has_node "$node" "${_local_nodes[@]}" && is_local=1
            _gateway_has_node "$node" "${_repeat_external[@]}" && is_repeat=1
            if (( ! is_local && ! is_repeat )); then
                continue
            fi
            if ! _model_truthy "${_state["modellzyklus.status.$node.hybrid_finished"]-}"; then
                continue
            fi

            phase=external
            (( is_local )) && phase=local
            PASS_RESULT=()
            "$run_pass" "$node" "$phase" "$cycle_end"
            result_started=${PASS_RESULT[gestartet]-0}
            [[ $result_started =~ ^-?[0-9]+$ ]] || result_started=0
            started=$((started + result_started))
            _gateway_add_result

            result_progress=${PASS_RESULT[erzeugt]-0}
            [[ $result_progress =~ ^-?[0-9]+$ ]] || result_progress=0
            progress=$((progress + result_progress))
            if _model_truthy "${PASS_RESULT[verworfen]-}" ||
               _model_truthy "${PASS_RESULT[node_nicht_verfuegbar]-}"; then
                failed=1
            fi
            if _model_truthy "${PASS_RESULT[zeitfenster_abgelaufen]-}"; then
                _gateway_finish
                return 0
            fi
        done

        if (( progress )); then
            idle_rounds=0
        else
            if (( started )); then
                idle_rounds=0
            else
                (( idle_rounds += 1 ))
            fi
            if (( idle_rounds >= 2 )); then
                break
            fi
            if (( ! started )); then
                "$clock"
                now=$REPLY
                local remaining
                remaining=$(awk -v e="$cycle_end" -v n="$now" 'BEGIN { r=e-n; if (r < 0) r=0; if (r > 15) r=15; printf "%.15g", r }')
                "$sleep_fn" "$remaining"
                continue
            fi

            "$clock"
            now=$REPLY
            local remaining
            remaining=$(awk -v e="$cycle_end" -v n="$now" 'BEGIN { printf "%.15g", e-n }')
            if ! _model_gt "$remaining" 0; then
                break
            fi
            if _model_gt "$remaining" 30; then
                remaining=30
            fi
            "$sleep_fn" "$remaining"
        fi
    done

    _gateway_finish
}
