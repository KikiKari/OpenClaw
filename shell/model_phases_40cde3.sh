#!/usr/bin/env bash
# abstraction-provenance: {"artifact_sha256": "71b7c51b190bd03e31402ed63fde6bd59dadccb995724601f36a08d69a2216ed", "source_sha256": "40cde3c3a7763544b296ef10a0cfe4d0183d3e7346b66c01eaaeb8f52ebfdf2a", "target_language": "shell"}
# model_phases.py — portiert nach shell
# Quelle: python, workspace@local:skills/script-abstractions-manager/scripts/model_phases.py
# Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

PHASE_MODELS_EXTERNAL=(
    "openrouter/deepseek/deepseek-v4.1-flash-1017"
    "openrouter/z-ai/glm-5.3"
    "openrouter/qwen/qwen3-coder-next"
    "openai/gpt-6-luna"
)
PHASE_MODELS_HYBRID=(
    "ollama/gemma4:12b"
    "ollama/qwen3.5:9b"
    "openai/gpt-6-luna"
    "openrouter/auto-code"
)
PHASE_MODELS_LOCAL=(
    "ollama/mimo-v2.6:9b"
    "ollama/qwen3.5:9b"
    "ollama/gemma4:12b"
    "ollama/qwen3.5:4b"
    "ollama/gemma4:e4b"
)

_mp_error() {
    printf '%s\n' "$1" >&2
    return 1
}

_mp_clock() {
    date +%s.%N
}

_mp_sleep() {
    sleep "$1"
}

_mp_phase_known() {
    case "$1" in
        external|hybrid|local) return 0 ;;
        *) return 1 ;;
    esac
}

_mp_json_truthy() {
    jq -e 'if . == null or . == false then false
           elif type == "number" then . != 0
           elif type == "string" then length != 0
           elif type == "array" or type == "object" then length != 0
           else true end' <<<"$1" >/dev/null
}

_mp_ge() {
    jq -en --argjson left "$1" --argjson right "$2" \
        '$left >= $right' >/dev/null
}

_mp_node_phase_finished() {
    local state_json=$1 node=$2 phase=$3
    jq -r --arg node "$node" --arg key "${phase}_finished" \
        '((.status // {})[$node] // {})[$key] // false' <<<"$state_json"
}

_mp_array_contains() {
    local wanted=$1 array_name=$2 item
    local -n _mp_array_ref=$array_name
    for item in "${_mp_array_ref[@]}"; do
        [[ "$item" == "$wanted" ]] && return 0
    done
    return 1
}

models_for_phase() {
    local phase=${1-} override=${2-}
    local -a models

    case "$phase" in
        external) models=("${PHASE_MODELS_EXTERNAL[@]}") ;;
        hybrid) models=("${PHASE_MODELS_HYBRID[@]}") ;;
        local) models=("${PHASE_MODELS_LOCAL[@]}") ;;
        *) _mp_error "unknown translation phase" ;;
    esac

    if [[ -n "$override" ]]; then
        jq -cn --arg model "$override" '[$model]'
    else
        printf '%s\n' "${models[@]}" | jq -Rsc 'split("\n")[:-1]'
    fi
}

next_phase() {
    local node_state=${1-} cycle_end=${2-} now=${3-}
    [[ -n "$node_state" && -n "$cycle_end" && -n "$now" ]] ||
        _mp_error "next_phase requires node state, cycle end, and current time"

    if _mp_ge "$now" "$cycle_end"; then
        printf 'null\n'
    elif [[ "$(jq -r '.external_finished // false' <<<"$node_state")" != true ]]; then
        printf '"external"\n'
    elif [[ "$(jq -r '.hybrid_finished // false' <<<"$node_state")" != true ]]; then
        printf '"hybrid"\n'
    else
        printf '"local"\n'
    fi
}

finish_phase() {
    local node_state_name=${1-} phase=${2-}
    [[ -n "$node_state_name" ]] || _mp_error "finish_phase requires a node-state variable"
    local -n _mp_node_state_ref=$node_state_name

    case "$phase" in
        external)
            _mp_node_state_ref=$(jq -c '. + {"external_finished": true}' <<<"$_mp_node_state_ref")
            ;;
        hybrid)
            if [[ "$(jq -r '.external_finished // false' <<<"$_mp_node_state_ref")" != true ]]; then
                _mp_error "external phase has not finished"
            fi
            _mp_node_state_ref=$(jq -c '. + {"hybrid_finished": true}' <<<"$_mp_node_state_ref")
            ;;
        local) ;;
        *) _mp_error "unknown translation phase" ;;
    esac
}

can_retry_failed() {
    local entry=${1-} phase=${2-} now=${3-}
    local current_time failed_at old retryable_capacity

    if ! jq -e 'type == "object" and .status == "failed"' <<<"$entry" >/dev/null; then
        printf 'false\n'
        return 0
    fi
    if ! jq -e '.job | type == "object"' <<<"$entry" >/dev/null; then
        printf 'false\n'
        return 0
    fi

    old=$(jq -r '.job.model_phase // ""' <<<"$entry")
    if [[ "$old" == external && "$phase" == hybrid ]] ||
       [[ "$old" == hybrid && "$phase" == local ]]; then
        printf 'true\n'
        return 0
    fi

    failed_at=$(jq -c '.failed_at // null' <<<"$entry")
    retryable_capacity=$(jq -r '.failure_reason == "worker_capacity"' <<<"$entry")

    if [[ "$old" != "$phase" ]] ||
       { [[ "$phase" != local ]] && [[ "$retryable_capacity" != true ]]; } ||
       ! jq -e 'type == "number"' <<<"$failed_at" >/dev/null; then
        printf 'false\n'
        return 0
    fi

    if [[ -n "$now" ]]; then
        current_time=$now
    else
        current_time=$(_mp_clock)
    fi

    if jq -en --argjson current "$current_time" --argjson failed "$failed_at" \
        '($current - $failed) >= 300' >/dev/null; then
        printf 'true\n'
    else
        printf 'false\n'
    fi
}

run_gateway_cycle() {
    if (($# < 5)); then
        _mp_error "run_gateway_cycle requires state variable, node arrays, pass callback, and save callback"
    fi

    local state_name=$1
    local nodes_name=$2
    local local_nodes_name=$3
    local run_pass=$4
    local save=$5
    shift 5

    local clock=_mp_clock
    local sleep_fn=_mp_sleep
    local duration=21600
    local pending_collection=auftraege
    local priority_set=false
    local priority_json=null
    local repeat_external_name=
    local option

    while (($#)); do
        option=$1
        shift
        case "$option" in
            --clock)
                (($#)) || _mp_error "--clock requires a function name"
                clock=$1
                shift
                ;;
            --sleep)
                (($#)) || _mp_error "--sleep requires a function name"
                sleep_fn=$1
                shift
                ;;
            --duration)
                (($#)) || _mp_error "--duration requires a number"
                duration=$1
                shift
                ;;
            --pending-collection)
                (($#)) || _mp_error "--pending-collection requires a name"
                pending_collection=$1
                shift
                ;;
            --priority)
                (($#)) || _mp_error "--priority requires a JSON value"
                priority_json=$1
                priority_set=true
                shift
                ;;
            --repeat-external)
                (($#)) || _mp_error "--repeat-external requires an array variable name"
                repeat_external_name=$1
                shift
                ;;
            *)
                _mp_error "unknown run_gateway_cycle option: $option"
                ;;
        esac
    done

    jq -en --argjson duration "$duration" '$duration > 0' >/dev/null ||
        _mp_error "cycle duration must be positive"

    local -n state_ref=$state_name
    local -n nodes_ref=$nodes_name
    local -n local_nodes_ref=$local_nodes_name
    local -a cycle_nodes=()
    local node phase result cycle_json now cycle_end
    local totals='{"erzeugt":0,"uebersprungen":0,"verworfen":0,"dateien":0}'
    local unassigned=0
    local progress failed pending remaining result_value
    local key
    local -a phases=(external hybrid)

    local -A seen_nodes=()
    for node in "${nodes_ref[@]}"; do
        if [[ ! ${seen_nodes["$node"]+_} ]]; then
            seen_nodes["$node"]=1
            cycle_nodes+=("$node")
        fi
    done
    local cycle_nodes_json
    cycle_nodes_json=$(printf '%s\n' "${cycle_nodes[@]}" | jq -Rsc 'split("\n")[:-1]')

    now=$("$clock")
    cycle_json=$(jq -c '.modellzyklus // null' <<<"$state_ref")
    if ! jq -e 'type == "object"' <<<"$cycle_json" >/dev/null ||
       _mp_ge "$now" "$(jq -r '.ende // 0' <<<"$cycle_json")"; then
        cycle_json=$(jq -cn \
            --argjson start "$now" \
            --argjson duration "$duration" \
            --argjson nodes "$cycle_nodes_json" \
            --argjson priority "$priority_json" \
            --argjson include_priority "$([[ "$priority_set" == true ]] && printf true || printf false)" \
            '({start:$start, ende:($start + $duration), nodes:$nodes, status:{}})
             + (if $include_priority then {prioritaet:$priority} else {} end)')
        state_ref=$(jq -c --argjson cycle "$cycle_json" '. + {modellzyklus:$cycle}' <<<"$state_ref")
        "$save" "$state_ref"
    fi

    cycle_end=$(jq -r '.ende' <<<"$cycle_json")

    _mp_finish_cycle() {
        local unresolved unfinished
        unresolved=$(jq -r --arg collection "$pending_collection" \
            --argjson start "$(jq -c '.start' <<<"$cycle_json")" '
            [((.[$collection] // {}) | .[]?)
             | select(type == "object")
             | select(.job | type == "object")
             | select(.job.model_cycle == $start)
             | select(.status != "completed" or (.accepted | not))]
            | length' <<<"$state_ref")
        unfinished=$(jq -r --argjson nodes "$cycle_nodes_json" '
            [$nodes[] as $node
             | select(
                 (((.status // {})[$node] // {}).external_finished // false | not)
                 or
                 (((.status // {})[$node] // {}).hybrid_finished // false | not)
               )]
            | length' <<<"$cycle_json")
        totals=$(jq -c --argjson discarded "$((unassigned + unresolved + unfinished))" \
            '.verworfen = $discarded' <<<"$totals")
        printf '%s\n' "$totals"
    }

    while ! _mp_ge "$("$clock")" "$cycle_end"; do
        for phase in "${phases[@]}"; do
            for node in "${cycle_nodes[@]}"; do
                now=$("$clock")
                if _mp_ge "$now" "$cycle_end"; then
                    _mp_finish_cycle
                    return 0
                fi

                cycle_json=$(jq -c --arg node "$node" \
                    '.status = (.status // {}) | .status[$node] = (.status[$node] // {})' \
                    <<<"$cycle_json")
                local node_state
                node_state=$(jq -c --arg node "$node" '.status[$node]' <<<"$cycle_json")

                if [[ "$(jq -r --arg key "${phase}_finished" '.[$key] // false' <<<"$node_state")" == true ]]; then
                    continue
                fi
                if [[ "$phase" == hybrid ]] &&
                   [[ "$(jq -r '.external_finished // false' <<<"$node_state")" != true ]]; then
                    continue
                fi

                result=$("$run_pass" "$node" "$phase" "$cycle_end")
                totals=$(jq -c --argjson result "$result" '
                    reduce ["erzeugt","uebersprungen","verworfen","dateien"][] as $key
                    (. ; .[$key] = (.[$key] + ($result[$key] // 0)))
                ' <<<"$totals")
                unassigned=$(jq -r --argjson result "$result" \
                    '. + ($result.nicht_zugeordnet // 0)' <<<"$unassigned")

                if [[ "$(jq -r '.zeitfenster_abgelaufen // false' <<<"$result")" == true ]]; then
                    _mp_finish_cycle
                    return 0
                fi

                if [[ "$(jq -r '.node_nicht_verfuegbar // false' <<<"$result")" != true ]] &&
                   jq -en --argjson started "$(jq -c '.gestartet // 1' <<<"$result")" \
                       '$started > 0' >/dev/null; then
                    node_state=$(jq -c --arg phase "$phase" \
                        '. + {(( $phase + "_finished" )): true}' <<<"$node_state")
                    cycle_json=$(jq -c --arg node "$node" --argjson value "$node_state" \
                        '.status[$node] = $value' <<<"$cycle_json")
                    state_ref=$(jq -c --argjson cycle "$cycle_json" \
                        '.modellzyklus = $cycle' <<<"$state_ref")
                    "$save" "$state_ref"
                fi
            done
        done

        progress=0
        failed=false
        for node in "${cycle_nodes[@]}"; do
            now=$("$clock")
            if _mp_ge "$now" "$cycle_end"; then
                break
            fi

            local eligible=false
            if [[ -n "$repeat_external_name" ]] &&
               _mp_array_contains "$node" "$repeat_external_name"; then
                eligible=true
            fi
            local is_local=false
            if _mp_array_contains "$node" "$local_nodes_name"; then
                is_local=true
            fi
            if [[ "$is_local" != true && "$eligible" != true ]] ||
               [[ "$(_mp_node_phase_finished "$cycle_json" "$node" hybrid)" != true ]]; then
                continue
            fi

            if [[ "$is_local" == true ]]; then
                phase=local
            else
                phase=external
            fi

            result=$("$run_pass" "$node" "$phase" "$cycle_end")
            totals=$(jq -c --argjson result "$result" '
                reduce ["erzeugt","uebersprungen","verworfen","dateien"][] as $key
                (. ; .[$key] = (.[$key] + ($result[$key] // 0)))
            ' <<<"$totals")
            unassigned=$(jq -r --argjson result "$result" \
                '. + ($result.nicht_zugeordnet // 0)' <<<"$unassigned")
            progress=$(jq -r --argjson current "$progress" --argjson result "$result" \
                '$current + ($result.erzeugt // 0)' <<< /dev/null 2>/dev/null || true)
            progress=$(jq -r --argjson current "$progress" --argjson amount "$(jq -c '.erzeugt // 0' <<<"$result")" \
                '$current + $amount' <<<"null")
            if jq -e '(.verworfen // 0) != 0 or (.node_nicht_verfuegbar // false)' \
                <<<"$result" >/dev/null; then
                failed=true
            fi
            if [[ "$(jq -r '.zeitfenster_abgelaufen // false' <<<"$result")" == true ]]; then
                _mp_finish_cycle
                return 0
            fi
        done

        if jq -en --argjson progress "$progress" '$progress == 0' >/dev/null; then
            pending=$(jq -r --arg collection "$pending_collection" \
                --argjson start "$(jq -c '.start' <<<"$cycle_json")" '
                any((.[$collection] // {}) | .[]?;
                    type == "object"
                    and .status == "failed"
                    and (.job | type == "object")
                    and (.job.model_phase == "external"
                         or .job.model_phase == "hybrid"
                         or .job.model_phase == "local")
                    and (.failed_at | type == "number")
                    and .failed_at >= $start)
                ' <<<"$state_ref")

            if [[ "$failed" != true && "$pending" != true ]]; then
                break
            fi
            now=$("$clock")
            remaining=$(jq -r --argjson end "$cycle_end" --argjson now "$now" \
                '$end - $now' <<<"null")
            if jq -en --argjson remaining "$remaining" '$remaining <= 0' >/dev/null; then
                break
            fi
            if jq -en --argjson remaining "$remaining" '$remaining > 300' >/dev/null; then
                "$sleep_fn" 300
            else
                "$sleep_fn" "$remaining"
            fi
        fi
    done

    _mp_finish_cycle
}
