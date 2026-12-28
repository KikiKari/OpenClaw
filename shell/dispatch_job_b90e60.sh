#!/usr/bin/env bash
# abstraction-provenance: {"artifact_sha256": "2c789b4ecde45dd4d564effcd048328d4090f16e864dc39e90291382c0311232", "source_sha256": "b90e6088073aafc8bfc77b52ab627566c84180d458ce85805f058c9c9482dc0a", "target_language": "shell"}
# dispatch_job.py — portiert nach shell
# Quelle: python, workspace@local:skills/multi-nodes-utils/scripts/dispatch_job.py
# Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# Job Dispatcher - Verteilt Jobs auf passende Nodes

# Node-Konfiguration
declare -A NODE_ALWAYS_AVAILABLE=(
    [node1]=true
    [node2]=false
    [node3]=false
    [node4]=false
    [node5]=false
    [node6]=false
)
declare -A NODE_CAPACITY=(
    [node1]=medium
    [node2]=high
    [node3]=medium
    [node4]=low
    [node5]=high
)
declare -A NODE_PRIORITY=(
    [node1]=3
    [node2]=1
    [node3]=4
    [node4]=5
    [node5]=2
)
declare -A NODE_DESCRIPTION=(
    [node1]=Gateway
    [node2]="ARM Server"
    [node3]="AMD Server"
)
declare -A NODE_DEVICE=(
    [node4]="Redmi Note 11S"
    [node5]="openclaw-node5-abstractions (Lenovo)"
    [node6]="Lenovo (Docker)"
)

# Arbeitsvolumen: Dateigröße × Anzahl der Zielsprachen.
_job_weight_bytes() {
    local script_path=$1
    local target_langs_count=$2
    local size

    size=$(stat -c '%s' -- "$script_path")
    printf '%s\n' "$((size * target_langs_count))"
}

# Liefert den Status der bekannten Nodes als JSON oder null bei einem Fehler.
fetch_node_status() {
    local payload

    if ! payload=$(timeout 10 openclaw nodes status --json 2>/dev/null); then
        printf 'null\n'
        return 0
    fi

    if ! jq -e '
        if type != "object" or (.nodes | type) != "array" then
            false
        else
            true
        end
    ' >/dev/null 2>&1 <<<"$payload"; then
        printf 'null\n'
        return 0
    fi

    jq -c '
        . as $payload
        | {
            node1: true,
            node2: false,
            node3: false,
            node4: false,
            node5: false,
            node6: false
        }
        | reduce $payload.nodes[] as $item (.;
            if ($item | type) != "object" then
                .
            else
                ($item | [
                    (.displayName // "" | tostring | ascii_downcase),
                    (.nodeId // "" | tostring | ascii_downcase),
                    (.remoteIp // "" | tostring | ascii_downcase)
                ]) as $names
                | if $item.connected == true and
                    ($names | any(. == "openclaw-node2"
                        or . == "arm64-node"
                        or . == "v2202604104722449961"
                        or . == "v2202604104722449961.taild25fea.ts.net"
                        or . == "100.82.198.122")) then
                    .node2 = true
                  else . end
                | if $item.connected == true and
                    ($names | any(. == "openclaw-node3"
                        or . == "openclaw-node3.taild25fea.ts.net"
                        or . == "100.73.154.125")) then
                    .node3 = true
                  else . end
                | if $item.connected == true and
                    ($names | any(. == "openclaw-node4"
                        or . == "redmi-note-11s"
                        or . == "redmi-note-11s.taild25fea.ts.net"
                        or . == "100.94.134.39")) then
                    .node4 = true
                  else . end
                | if $item.connected == true and
                    ($names | any(. == "openclaw-node5-abstractions"
                        or . == "7d874bdba2feb66572397b38f6749ac5f910c1e3ba28f85c27929a3ad9103202")) then
                    .node5 = true
                  else . end
                | if $item.connected == true and
                    ($names | any(. == "openclaw-node6")) then
                    .node6 = true
                  else . end
            end
        )
    ' <<<"$payload"
}

get_job_weight() {
    local script_path=$1
    local target_langs_count=${2:-1}
    local total_work

    if [[ ! -e $script_path ]]; then
        printf 'medium\n'
        return 0
    fi

    total_work=$(_job_weight_bytes "$script_path" "$target_langs_count")

    if (( total_work > 50000 )); then
        printf 'heavy\n'
    elif (( total_work > 10000 )); then
        printf 'medium\n'
    else
        printf 'light\n'
    fi
}

select_node() {
    local job_weight=$1
    local states
    local node

    case $job_weight in
        heavy)
            local -a preferred=(node1 node2 node5 node6)
            ;;
        medium)
            local -a preferred=(node1 node2 node3 node6)
            ;;
        light)
            local -a preferred=(node2 node1 node3 node4)
            ;;
        *)
            printf 'Unknown job weight: %s\n' "$job_weight" >&2
            return 1
            ;;
    esac

    states=$(fetch_node_status)
    [[ $states != null ]] || return 0

    for node in "${preferred[@]}"; do
        if [[ $(jq -r --arg node "$node" '.[$node] // false' <<<"$states") == true ]]; then
            printf '%s\n' "$node"
            return 0
        fi
    done
}

check_node_available() {
    local node_id=$1
    local states

    states=$(fetch_node_status)
    [[ $states != null ]] || return 1
    [[ $(jq -r --arg node "$node_id" '.[$node] // false' <<<"$states") == true ]]
}

_check_mobile_online() {
    check_node_available node4
}

_new_uuid() {
    if [[ -r /proc/sys/kernel/random/uuid ]]; then
        cat /proc/sys/kernel/random/uuid
    elif command -v uuidgen >/dev/null 2>&1; then
        uuidgen
    else
        local hex
        hex=$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')
        printf '%s-%s-%s-%s-%s\n' \
            "${hex:0:8}" "${hex:8:4}" "${hex:12:4}" "${hex:16:4}" "${hex:20:12}"
    fi
}

# Erstellt eine Node-Auswahl und je (Skript, Sprache) einen Auftrag.
# Aufruf: dispatch SCRIPT [SPRACHE ...] [--source-text TEXT] [--source-language SPRACHE]
dispatch() {
    local job_script=$1
    shift
    local -a target_langs=()
    local source_text_set=false
    local source_language_set=false
    local source_text=''
    local source_language=''
    local weight selected_node node_json
    local -a jobs=()
    local language job_id

    while (($#)); do
        case $1 in
            --source-text)
                (($# >= 2)) || {
                    printf '%s\n' '--source-text benötigt einen Wert' >&2
                    return 2
                }
                source_text=$2
                source_text_set=true
                shift 2
                ;;
            --source-language)
                (($# >= 2)) || {
                    printf '%s\n' '--source-language benötigt einen Wert' >&2
                    return 2
                }
                source_language=$2
                source_language_set=true
                shift 2
                ;;
            *)
                target_langs+=("$1")
                shift
                ;;
        esac
    done

    if ((${#target_langs[@]} == 0)); then
        target_langs=(perl5)
    fi

    weight=$(get_job_weight "$job_script" "${#target_langs[@]}")
    selected_node=$(select_node "$weight" || true)
    node_json=null
    if [[ -n $selected_node ]]; then
        node_json=$(jq -Rn --arg value "$selected_node" '$value')
    fi

    for language in "${target_langs[@]}"; do
        job_id=$(_new_uuid)
        jobs+=("$(
            jq -cn \
                --arg job_id "$job_id" \
                --arg source "$job_script" \
                --arg target_language "$language" \
                --argjson selected_node "$node_json" \
                --arg source_text "$source_text" \
                --arg source_language "$source_language" \
                --argjson source_text_set "$source_text_set" \
                --argjson source_language_set "$source_language_set" '
                {
                    job_id: $job_id,
                    source: $source,
                    target_language: $target_language,
                    selected_node: $selected_node
                }
                + (if $source_text_set then {source_text: $source_text} else {} end)
                + (if $source_language_set then {source_language: $source_language} else {} end)
            '
        )")
    done

    jq -cn \
        --arg job "$job_script" \
        --arg weight "$weight" \
        --argjson selected_node "$node_json" \
        --argjson target_langs "$(printf '%s\n' "${target_langs[@]}" | jq -R . | jq -s .)" \
        --argjson translation_jobs "$(printf '%s\n' "${jobs[@]}" | jq -s .)" '
        {
            job: $job,
            weight: $weight,
            selected_node: $selected_node,
            target_langs: $target_langs,
            translation_jobs: $translation_jobs,
            status: (if $selected_node then "selected" else "unavailable" end)
        }
    '
}

dispatch_abstraction_job() {
    local job_script=$1
    shift
    dispatch "$job_script" "$@"
}

# Führt einen Auftrag über ein Transportprogramm aus und prüft dessen Antwort.
# Das Transportprogramm erhält das Job-JSON als einzelnes Argument und gibt JSON aus.
execute_translation() {
    local job_json=$1
    local transport=$2
    local response

    if [[ $(jq -r '.selected_node // empty' <<<"$job_json") == '' || -z $transport ]]; then
        printf '%s\n' 'no verified node or authorized translation transport' >&2
        return 1
    fi

    if ! response=$("$transport" "$job_json"); then
        printf '%s\n' 'invalid transport response' >&2
        return 1
    fi

    if ! jq -e --argjson job "$job_json" '
        if type != "object" then
            false
        elif any(["job_id", "selected_node", "target_language"][];
            . as $key | .[$key] != $job[$key]) then
            false
        elif .status != "ok" or (.code | type) != "string" or (.code | test("\\S") | not) then
            false
        else
            true
        end
    ' >/dev/null 2>&1 <<<"$response"; then
        printf '%s\n' 'transport response does not match job or translation did not complete with code' >&2
        return 1
    fi

    jq -r '.code' <<<"$response"
}

gateway_pass_limit() {
    local node=$1
    local available=$2
    local current=$3
    local busy=$4

    jq -nr \
        --arg node "$node" \
        --arg current "$current" \
        --argjson available "$available" \
        --argjson busy "$busy" '
        if (["node1", "node2", "node3", "node4", "node5", "node6"] | index($node)) == null
            or $available[$node] != true then
            0
        else
            ($available.node_ids[$node] // null) as $device
            | if ($device == null or $device == "" or $device != $current
                  or (($busy | type) != "number" and ($busy | type) != "boolean")
                  or $busy < 0
                  or ($busy | floor) != $busy) then
                0
              else
                ([0, (4 - ($busy | if type == "boolean" then (if . then 1 else 0 end) else . end))] | max)
              end
        end
    '
}

usage() {
    cat <<'EOF'
Usage: dispatch_job.sh --job PATH [--langs LANGS] [--weight light|medium|heavy] [--execute]
  -j, --job       Pfad zum Job-Skript (erforderlich)
  -l, --langs     Zielsprachen, durch Kommas getrennt (Standard: perl5)
  -w, --weight    Job-Gewicht erzwingen
  -x, --execute   Auftrag tatsächlich ausführen
  -h, --help      Diese Hilfe anzeigen
EOF
}

main() {
    local job_path=''
    local langs=perl5
    local forced_weight=''
    local execute=false
    local weight selected_node display_node size
    local -a target_langs

    while (($#)); do
        case $1 in
            --job|-j)
                (($# >= 2)) || { usage >&2; return 2; }
                job_path=$2
                shift 2
                ;;
            --langs|-l)
                (($# >= 2)) || { usage >&2; return 2; }
                langs=$2
                shift 2
                ;;
            --weight|-w)
                (($# >= 2)) || { usage >&2; return 2; }
                forced_weight=$2
                shift 2
                ;;
            --execute|-x)
                execute=true
                shift
                ;;
            --help|-h)
                usage
                return 0
                ;;
            *)
                usage >&2
                printf 'Unrecognized arguments: %s\n' "$1" >&2
                return 2
                ;;
        esac
    done

    if [[ -z $job_path ]]; then
        usage >&2
        printf '%s\n' 'the following arguments are required: --job/-j' >&2
        return 2
    fi

    if [[ ! -e $job_path ]]; then
        printf '❌ Job not found: %s\n' "$job_path"
        return 1
    fi

    if [[ -n $forced_weight ]]; then
        case $forced_weight in
            light|medium|heavy) weight=$forced_weight ;;
            *)
                usage >&2
                printf 'argument --weight/-w: invalid choice: %s\n' "$forced_weight" >&2
                return 2
                ;;
        esac
    fi

    IFS=',' read -r -a target_langs <<< "$langs"
    if [[ -z $forced_weight ]]; then
        weight=$(get_job_weight "$job_path" "${#target_langs[@]}")
    fi

    selected_node=$(select_node "$weight" || true)
    display_node=${selected_node:-None}
    size=$(stat -c '%s' -- "$job_path")

    printf '📦 Job Dispatch Information\n'
    printf '%s\n' '=================================================='
    printf 'Job: %s\n' "$job_path"
    printf 'Size: %s bytes\n' "$size"
    printf 'Target langs: %s\n' "$(IFS=', '; printf '%s' "${target_langs[*]}")"
    printf 'Job weight: %s\n' "$weight"
    printf 'Selected node: %s\n' "$display_node"
    printf '%s\n' '=================================================='

    if [[ $execute == true ]]; then
        printf '\nTranslation dispatch on %s is not implemented.\n' "$display_node" >&2
        return 1
    fi

    printf '\n💡 To execute: %s --job %s --execute\n' "${BASH_SOURCE[0]}" "$job_path"
    return 0
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
    main "$@"
fi
