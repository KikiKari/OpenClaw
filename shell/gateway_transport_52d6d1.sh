#!/usr/bin/env bash
# abstraction-provenance: {"artifact_sha256": "1b5906a8c0ac7da6d34ab11f8c24511d92bd8af4b4f3c36aac67ca637c2e4c18", "source_sha256": "52d6d1d4069d14384532b4ca2506e00e112ec0ca541ea1bfc373d6236bb45acf", "target_language": "shell"}
# gateway_transport.py — portiert nach shell
# Quelle: python, workspace@local:skills/script-abstractions-manager/scripts/gateway_transport.py
# Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# Gateway-authentifizierter Transport mit vom Manager verwalteten Versuchsdatensätzen.
# Ein Versuch wird vor dem Absenden gespeichert. Ist sein Ergebnis ungewiss,
# fragen spätere Aufrufe nur denselben Knoten und Versuch ab und senden ihn nicht erneut.

: "${GATEWAY_STATE_FILE:=${HOME}/.openclaw/gateway_transport_state.json}"
GATEWAY_STATE='{"auftraege":{},"modellzyklus":{}}'
GATEWAY_URL=''
GATEWAY_TOKEN=''
GATEWAY_TIMEOUT=3900
GATEWAY_INTERVAL=3
GATEWAY_LAST_JOB='{}'
declare -A GATEWAY_CURSOR=()

_gt_failure_reasons='provider_billing provider_authentication provider_permission provider_rate_limit provider_invalid_request provider_model_unavailable provider_server_error provider_timeout provider_transport provider_invalid_response provider_http_error provider_response_too_large provider_invalid_json provider_missing_fields provider_incomplete_finish provider_empty_content provider_usage_limit worker_failed worker_input_or_system worker_invalid_job worker_node_mismatch worker_credential_missing worker_invalid_settings worker_response_too_large worker_exit_nonzero worker_unavailable worker_job_already_admitted worker_capacity node_process_restarted worker_invalid_response source_correction_unsupported source_correction_source_hash_mismatch source_correction_corrected_hash_mismatch source_correction_rejected'

_gt_is_failure_reason() {
    local candidate=${1-} reason
    for reason in $_gt_failure_reasons; do
        [[ $candidate == "$reason" ]] && return 0
    done
    return 1
}

_gt_uuid() {
    if command -v uuidgen >/dev/null 2>&1; then
        uuidgen | tr '[:upper:]' '[:lower:]'
    else
        od -An -N16 -tx1 /dev/urandom | tr -d ' \n' |
            sed -E 's/^(.{8})(.{4})(.{4})(.{4})(.{12})$/\1-\2-\3-\4-\5/'
    fi
}

_gt_save() {
    local tmp
    tmp=$(mktemp "${GATEWAY_STATE_FILE}.XXXXXX")
    printf '%s\n' "$GATEWAY_STATE" >"$tmp"
    mv -f -- "$tmp" "$GATEWAY_STATE_FILE"
}

gateway_transport_init() {
    local state_file=${1:-$GATEWAY_STATE_FILE}
    local url=${2:?Gateway-URL fehlt}
    local token=${3:?Gateway-Token fehlt}
    local timeout=${4:-3900}
    local interval=${5:-3}
    local scheme host

    command -v jq >/dev/null 2>&1 || {
        printf '%s\n' 'jq wird benötigt.' >&2
        return 1
    }
    command -v curl >/dev/null 2>&1 || {
        printf '%s\n' 'curl wird benötigt.' >&2
        return 1
    }
    [[ $timeout =~ ^[0-9]+([.][0-9]+)?$ && $interval =~ ^[0-9]+([.][0-9]+)?$ ]] || {
        printf '%s\n' 'Ungültige Zeitüberschreitungen.' >&2
        return 1
    }
    awk -v t="$timeout" -v i="$interval" 'BEGIN { exit !(t > 0 && i > 0) }' || {
        printf '%s\n' 'Gateway-Token und positive Zeitüberschreitungen erforderlich.' >&2
        return 1
    }

    if [[ $url =~ ^(https?)://(\[[^]]+\]|[^/:?#]+)(:[0-9]+)?([/?#].*)?$ ]]; then
        scheme=${BASH_REMATCH[1]}
        host=${BASH_REMATCH[2]}
        host=${host#[}
        host=${host%]}
    else
        printf '%s\n' 'Ungültige Gateway-URL.' >&2
        return 1
    fi
    if [[ $scheme == http && $host != 127.0.0.1 && $host != localhost && $host != ::1 ]]; then
        printf '%s\n' 'Unverschlüsseltes Gateway muss Loopback verwenden.' >&2
        return 1
    fi
    [[ -n ${token//[[:space:]]/} ]] || {
        printf '%s\n' 'Gateway-Token und positive Zeitüberschreitungen erforderlich.' >&2
        return 1
    }

    GATEWAY_STATE_FILE=$state_file
    GATEWAY_URL=$url
    GATEWAY_TOKEN=${token//[$'\t\r\n ']/}
    GATEWAY_TIMEOUT=$timeout
    GATEWAY_INTERVAL=$interval

    if [[ -f $GATEWAY_STATE_FILE ]]; then
        GATEWAY_STATE=$(cat -- "$GATEWAY_STATE_FILE")
        jq -e 'type == "object"' >/dev/null <<<"$GATEWAY_STATE" || {
            printf '%s\n' 'Ungültiger Gateway-Zustand.' >&2
            return 1
        }
    else
        GATEWAY_STATE='{"auftraege":{},"modellzyklus":{}}'
    fi
}

gateway_token() {
    local token=${OPENCLAW_GATEWAY_TOKEN:-} config=${OPENCLAW_CONFIG_PATH:-}
    token=${token#"${token%%[![:space:]]*}"}
    token=${token%"${token##*[![:space:]]}"}
    if [[ -n $token ]]; then
        printf '%s' "$token"
        return 0
    fi
    if [[ -z $config ]]; then
        config=${HOME}/.openclaw/openclaw.json
    fi
    [[ -r $config ]] || return 0
    jq -er '
        .gateway.auth.token
        | select(type == "string" and (startswith("${") | not))
        | gsub("^\\s+|\\s+$"; "")
    ' "$config" 2>/dev/null || true
}

_gt_request() {
    local node=$1 request=$2 device_id=${3-}
    local payload response_file curl_rc timeout
    payload=$(jq -cn --arg node "$node" --arg device_id "$device_id" \
        --argjson request "$request" \
        '{node:$node,device_id:(if $device_id == "" then null else $device_id end),request:$request}')
    response_file=$(mktemp)
    if [[ $node == node4 ]]; then timeout=150; else timeout=40; fi
    if ! curl -sS -f --max-time "$timeout" --max-filesize 4000001 \
        -H "Authorization: Bearer $GATEWAY_TOKEN" \
        -H 'Content-Type: application/json' \
        --data-binary "$payload" "$GATEWAY_URL" -o "$response_file"; then
        rm -f -- "$response_file"
        return 75
    fi
    if [[ $(wc -c <"$response_file") -gt 4000000 ]]; then
        rm -f -- "$response_file"
        return 75
    fi
    if ! jq -e 'type == "object" and has("result")' "$response_file" >/dev/null 2>&1; then
        rm -f -- "$response_file"
        return 75
    fi
    if [[ -n $device_id ]] &&
        ! jq -e --arg id "$device_id" '.device_id == $id' "$response_file" >/dev/null 2>&1; then
        rm -f -- "$response_file"
        return 75
    fi
    jq -c '.result' "$response_file"
    rm -f -- "$response_file"
}

gateway_failure_reason() {
    local status=${1:-'{}'} reason
    reason=$(jq -r 'if type == "object" and (.reason|type) == "string" then .reason else "" end' <<<"$status")
    if _gt_is_failure_reason "$reason"; then printf '%s' "$reason"; else printf '%s' unspecified; fi
}

gateway_safe_diagnostics() {
    local status=${1:-'{}'}
    jq -c --argjson reasons "$(printf '%s\n' "$_gt_failure_reasons" | jq -Rsc 'split(" ")')" '
      def secret:
        test("^(sk[-_]|gh[pousr]_|github_pat_|tvly-|fc-|xox[baprs]-)"; "i");
      def valid_code:
        type == "string"
        and test("^[A-Za-z0-9_][A-Za-z0-9_:.-]{0,127}$")
        and (secret | not);
      if type != "object" or (.diagnostics | type) != "array" then []
      else
        [.diagnostics[:48][]
         | select(type == "object")
         | . as $item
         | select(($item.model|type) == "string")
         | select($item.model | test("^[A-Za-z0-9_.:/-]{1,160}$"))
         | select($item.provider == "openai" or $item.provider == "openrouter"
                  or $item.provider == "ollama" or $item.provider == "docker")
         | select(($reasons | index($item.reason)) != null)
         | {model:$item.model,provider:$item.provider,reason:$item.reason}
         + (if ($item.http_status|type) == "number"
               and ($item.http_status|floor) == $item.http_status
               and $item.http_status >= 100 and $item.http_status <= 599
            then {http_status:$item.http_status} else {} end)
         + (if ($item.error_code|type) == "number"
               and ($item.error_code|floor) == $item.error_code
               and $item.error_code >= -2147483648 and $item.error_code <= 2147483647
            then {error_code:$item.error_code}
            elif ($item.error_code|valid_code) then {error_code:$item.error_code}
            else {} end)
         + (if ($item.error_type|valid_code) then {error_type:$item.error_type} else {} end)]
      end
    ' <<<"$status"
}

gateway_log_diagnostics() {
    local node=$1 status=${2:-'{}'} diagnostics item model provider reason http code error_type kind
    case $node in node1|node2|node3|node4|node5|node6) ;; *) return 0 ;; esac
    diagnostics=$(gateway_safe_diagnostics "$status")
    while IFS= read -r item; do
        [[ -n $item ]] || continue
        model=$(jq -r '.model' <<<"$item")
        provider=$(jq -r '.provider' <<<"$item")
        reason=$(jq -r '.reason' <<<"$item")
        http=$(jq -r '.http_status // 0' <<<"$item")
        code=$(jq -r '.error_code // "unknown"' <<<"$item")
        error_type=$(jq -r '.error_type // "unknown"' <<<"$item")
        if jq -e '.error_code|type == "number"' >/dev/null <<<"$item"; then kind=integer; else kind=string; fi
        printf 'provider_detail node=%s model=%s provider=%s reason=%s http=%s code=%s error_type=%s code_kind=%s\n' \
            "$node" "$model" "$provider" "$reason" "$http" "$code" "$error_type" "$kind" >&2
    done < <(jq -c '.[]' <<<"$diagnostics")
}

gateway_available() {
    local result
    if ! result=$(_gt_request node1 '{"operation":"availability"}'); then
        printf '%s\n' 'Gateway-Anfrage fehlgeschlagen.' >&2
        return 75
    fi
    jq -e 'type == "object"' >/dev/null <<<"$result" || {
        printf '%s\n' 'Ungültige Knotenverfügbarkeit.' >&2
        return 75
    }
    printf '%s\n' "$result"
}

_gt_release() {
    local original=$1 key=$2 entry result expected
    entry=$(jq -c --arg key "$key" '.auftraege[$key] // {}' <<<"$GATEWAY_STATE")
    [[ $(jq -r '.released // false' <<<"$entry") == true ]] && return 0
    expected=$(jq -c '{job_id,attempt_id,selected_node,target_language}' <<<"$original")
    if ! result=$(_gt_request \
        "$(jq -r '.selected_node' <<<"$original")" \
        "$(jq -cn --arg job_id "$(jq -r '.job_id' <<<"$original")" \
            --arg attempt_id "$(jq -r '.attempt_id' <<<"$original")" \
            '{operation:"release",job_id:$job_id,attempt_id:$attempt_id}')" \
        "$(jq -r '.selected_device_id' <<<"$original")"); then
        return 0
    fi
    if jq -e --argjson expected "$expected" '
        type == "object" and .status == "released"
        and .job_id == $expected.job_id
        and .attempt_id == $expected.attempt_id
        and .selected_node == $expected.selected_node
        and .target_language == $expected.target_language
    ' >/dev/null <<<"$result"; then
        GATEWAY_STATE=$(jq -c --arg key "$key" '.auftraege[$key].released = true' <<<"$GATEWAY_STATE")
        _gt_save
    fi
}

_gt_can_retry_failed() {
    local entry=$1 phase=${2:-null}
    jq -e --argjson phase "$phase" '
      type == "object" and .status == "failed"
      and ($phase != null)
      and (.job.model_phase != $phase)
    ' >/dev/null <<<"$entry"
}

gateway_reject() {
    local job=$1 reason=$2 key entry
    key=$(jq -r '.source_sha256 + ":" + .target_language' <<<"$job")
    entry=$(jq -c --arg key "$key" '.auftraege[$key] // null' <<<"$GATEWAY_STATE")
    [[ $(jq -r '.status // ""' <<<"$entry") == completed ]] || return 0
    if ! jq -e --arg attempt "$(jq -r '.attempt_id // ""' <<<"$job")" \
        '.job.attempt_id == $attempt' >/dev/null <<<"$entry"; then
        printf '%s\n' 'Abgelehnte Versuchsidentität stimmt nicht überein.' >&2
        return 75
    fi
    GATEWAY_STATE=$(jq -c --arg key "$key" --arg reason "${reason:0:500}" \
        '.auftraege[$key].status = "rejected" |
         .auftraege[$key].validation_error = $reason' <<<"$GATEWAY_STATE")
    _gt_save
}

_gt_consume_terminal() {
    local original=$1 key=$2 status=$3 state response reason diagnostics
    state=$(jq -r '.status' <<<"$status")
    if [[ $state == completed ]]; then
        response=$(jq -c '.response // null' <<<"$status")
        if ! jq -e --argjson original "$original" '
            type == "object" and .status == "ok"
            and .job_id == $original.job_id
            and .selected_node == $original.selected_node
            and .target_language == $original.target_language
            and (.code|type) == "string" and (.code|test("\\S"))
        ' >/dev/null <<<"$response"; then
            printf '%s\n' 'Ungültiges Übersetzungsergebnis.' >&2
            return 75
        fi
        GATEWAY_STATE=$(jq -c --arg key "$key" --argjson response "$response" \
            '.auftraege[$key].response = $response | .auftraege[$key].status = "completed"' <<<"$GATEWAY_STATE")
        _gt_save
        gateway_log_diagnostics "$(jq -r '.selected_node' <<<"$original")" "$response"
        _gt_release "$original" "$key"
        printf '%s\n' "$response"
        return 0
    fi
    if [[ $state == failed || $state == unknown ]]; then
        reason=$(gateway_failure_reason "$status")
        diagnostics=$(gateway_safe_diagnostics "$status")
        if [[ $state == failed ]]; then
            GATEWAY_STATE=$(jq -c --arg key "$key" --arg state "$state" --arg reason "$reason" \
                --argjson diagnostics "$diagnostics" --argjson now "$(date +%s)" \
                '.auftraege[$key].status = $state |
                 .auftraege[$key].failure_reason = $reason |
                 .auftraege[$key].diagnostics = $diagnostics |
                 .auftraege[$key].failed_at = $now' <<<"$GATEWAY_STATE")
        else
            GATEWAY_STATE=$(jq -c --arg key "$key" --arg state "$state" --arg reason "$reason" \
                --argjson diagnostics "$diagnostics" \
                '.auftraege[$key].status = $state |
                 .auftraege[$key].failure_reason = $reason |
                 .auftraege[$key].diagnostics = $diagnostics' <<<"$GATEWAY_STATE")
        fi
        _gt_save
        gateway_log_diagnostics "$(jq -r '.selected_node' <<<"$original")" "$status"
        if [[ $state == failed ]]; then _gt_release "$original" "$key"; fi
        printf 'worker_%s:%s\n' "$state" "$reason" >&2
        return 75
    fi
    printf '%s\n' 'Versuch ist nicht abgeschlossen.' >&2
    return 75
}

gateway_transport_call() {
    local job=${1:?Job-JSON fehlt}
    local key entry original fresh=false next_phase authorized_missing previous attempt
    local result status state deadline now expected

    jq -e 'type == "object" and (.source_sha256|type == "string" and length > 0)
           and (.target_language|type == "string" and length > 0)
           and (.selected_device_id|type == "string" and length > 0)' >/dev/null <<<"$job" || {
        printf '%s\n' 'Quellidentität fehlt.' >&2
        return 1
    }
    key=$(jq -r '.source_sha256 + ":" + .target_language' <<<"$job")
    entry=$(jq -c --arg key "$key" '.auftraege[$key] // null' <<<"$GATEWAY_STATE")
    next_phase=$(jq -c '.model_phase // null' <<<"$job")
    authorized_missing=false
    if [[ $(jq -r '.status // ""' <<<"$entry") == retry_authorized_missing ]]; then
        authorized_missing=true
    fi

    if [[ $(jq -r '.status // ""' <<<"$entry") == rejected ]] ||
        _gt_can_retry_failed "$entry" "$next_phase" ||
        [[ $authorized_missing == true ]]; then
        if [[ $authorized_missing != true ]]; then
            previous=$(jq -c '.job' <<<"$entry")
            _gt_release "$previous" "$key"
            entry=$(jq -c --arg key "$key" '.auftraege[$key]' <<<"$GATEWAY_STATE")
            if [[ $(jq -r '.released // false' <<<"$entry") != true ]]; then
                printf '%s\n' 'Freigabe des vorherigen Versuchs ist ungeklärt.' >&2
                return 75
            fi
        fi
        previous=$entry
        attempt=$(_gt_uuid)
        original=$(jq -c --arg attempt "$attempt" '. + {attempt_id:$attempt}' <<<"$job")
        entry=$(jq -cn --argjson original "$original" --argjson previous "$previous" '
            {job:$original,status:"submitted",
             previous_attempts:(($previous.previous_attempts // []) + [{
                job_id:$previous.job.job_id,
                attempt_id:$previous.job.attempt_id,
                selected_node:$previous.job.selected_node,
                status:$previous.status,
                model_phase:$previous.job.model_phase,
                validation_error:$previous.validation_error,
                reconciliation:$previous.reconciliation
             }])}')
        GATEWAY_STATE=$(jq -c --arg key "$key" --argjson entry "$entry" \
            '.auftraege[$key] = $entry' <<<"$GATEWAY_STATE")
        _gt_save
        fresh=true
    else
        [[ $entry == null ]] && fresh=true
    fi

    if [[ $entry == null ]]; then
        attempt=$(_gt_uuid)
        original=$(jq -c --arg attempt "$attempt" '. + {attempt_id:$attempt}' <<<"$job")
        entry=$(jq -cn --argjson original "$original" '{job:$original,status:"submitted"}')
        GATEWAY_STATE=$(jq -c --arg key "$key" --argjson entry "$entry" \
            '.auftraege[$key] = $entry' <<<"$GATEWAY_STATE")
        _gt_save
    fi

    original=$(jq -c '.job' <<<"$entry")
    GATEWAY_LAST_JOB=$original
    job=$(jq -cn --argjson supplied "$job" --argjson original "$original" '$supplied * $original')

    if [[ $(jq -r '.released // false' <<<"$entry") == true &&
          $(jq -r '.status' <<<"$entry") == unknown ]]; then
        printf '%s\n' 'Versuch benötigt Abgleich.' >&2
        return 75
    fi
    result=$(jq -c '.response // null' <<<"$entry")
    if [[ $result != null ]]; then
        _gt_release "$original" "$key"
        printf '%s\n' "$result"
        return 0
    fi
    if [[ $(jq -r '.status' <<<"$entry") == failed ]]; then
        printf '%s\n' 'Versuch benötigt Abgleich.' >&2
        return 75
    fi

    status=null
    if [[ $fresh == true ]]; then
        if result=$(_gt_request "$(jq -r '.selected_node' <<<"$original")" \
            "$(jq -cn --argjson job "$original" '{operation:"execute",job:$job}')" \
            "$(jq -r '.selected_device_id' <<<"$original")"); then
            status=$result
        fi
    fi

    deadline=$(awk -v now="$(date +%s.%N)" -v timeout="$GATEWAY_TIMEOUT" 'BEGIN { printf "%.6f", now + timeout }')
    while :; do
        if [[ $status == null ]]; then
            if ! status=$(_gt_request "$(jq -r '.selected_node' <<<"$original")" \
                "$(jq -cn --arg job_id "$(jq -r '.job_id' <<<"$original")" \
                    --arg attempt_id "$(jq -r '.attempt_id' <<<"$original")" \
                    '{operation:"status",job_id:$job_id,attempt_id:$attempt_id}')" \
                "$(jq -r '.selected_device_id' <<<"$original")"); then
                printf '%s\n' 'Gateway-Anfrage fehlgeschlagen.' >&2
                return 75
            fi
        fi
        if ! jq -e 'type == "object"' >/dev/null <<<"$status"; then
            printf '%s\n' 'Versuch ist dem Knoten nicht bekannt.' >&2
            return 75
        fi
        expected=$(jq -c '{job_id,attempt_id,selected_node,target_language}' <<<"$original")
        if ! jq -e --argjson expected "$expected" '
            .job_id == $expected.job_id and .attempt_id == $expected.attempt_id
            and .selected_node == $expected.selected_node
            and .target_language == $expected.target_language
        ' >/dev/null <<<"$status"; then
            printf '%s\n' 'Statusidentität stimmt nicht überein.' >&2
            return 75
        fi
        state=$(jq -r '.status // ""' <<<"$status")
        if [[ $state == completed || $state == failed || $state == unknown ]]; then
            _gt_consume_terminal "$original" "$key" "$status"
            return $?
        fi
        now=$(date +%s.%N)
        if [[ $state != running ]] || awk -v now="$now" -v deadline="$deadline" 'BEGIN { exit !(now < deadline) }'; then
            printf '%s\n' 'Versuch ist ungeklärt.' >&2
            return 75
        fi
        sleep "$GATEWAY_INTERVAL"
        status=null
    done
}

gateway_release_pending() {
    local entry original key
    while IFS= read -r entry; do
        [[ -n $entry ]] || continue
        if jq -e '
            type == "object"
            and (.status == "completed" or .status == "rejected" or .status == "failed")
            and (.job|type) == "object"
        ' >/dev/null <<<"$entry"; then
            original=$(jq -c '.job' <<<"$entry")
            key=$(jq -r '.job.source_sha256 + ":" + .job.target_language' <<<"$entry")
            _gt_release "$original" "$key"
        fi
    done < <(jq -c '.auftraege[]?' <<<"$GATEWAY_STATE")
}

gateway_reconcile_node() {
    local node=${1:?Knoten fehlt} device=${2:?Gerät fehlt} budget=${3:-8}
    local current candidates old_count start busy=0 processed=0 row key entry job
    local required src status state expected result now
    [[ $budget =~ ^[0-9]+$ ]] || return 1

    current=$(jq -c '.modellzyklus.start // null' <<<"$GATEWAY_STATE")
    candidates=$(jq -c --arg node "$node" --arg device "$device" --argjson current "$current" '
      [.auftraege | to_entries[]
       | select(.value|type == "object")
       | select((.value.released // false) != true)
       | . as $row
       | select(($row.value.job.selected_node == $node)
          and ($row.value.job.selected_device_id == $device)
          and ($row.value.status == "submitted" or $row.value.status == "unknown"
               or $row.value.status == "completed" or $row.value.status == "failed"
               or $row.value.status == "rejected"))
       | {key:$row.key,entry:$row.value,job:$row.value.job,
          current:(if $current == null then false else $row.value.job.model_cycle == $current end)}]
      | reverse
      | if $current == null then . else sort_by(if .current then 0 else 1 end) end
    ' <<<"$GATEWAY_STATE")

    old_count=$(jq 'length' <<<"$candidates")
    if (( old_count > 4 )); then old_count=$((old_count - 4)); else old_count=0; fi
    start=${GATEWAY_CURSOR[$node]:-0}
    if (( old_count > 0 )); then start=$((start % old_count)); else start=0; fi
    GATEWAY_CURSOR[$node]=$((start + (budget > 4 ? budget - 4 : 1)))

    candidates=$(jq -c --argjson start "$start" --argjson budget "$budget" '
      . as $all
      | ($all[4:] // []) as $old
      | (($old[$start:] // []) + ($old[:$start] // [])) as $rotated
      | (($all[:4] // []) + $rotated)[:$budget]
      | .[]
    ' <<<"$candidates")

    while IFS= read -r row; do
        [[ -n $row ]] || continue
        key=$(jq -r '.key' <<<"$row")
        entry=$(jq -c '.entry' <<<"$row")
        job=$(jq -c '.job' <<<"$row")
        required=$(jq -e '
          all(["source_sha256","target_language","attempt_id","job_id","selected_node"][];
              . as $k | (.[$k] // null) != null and (.[$k]|tostring|length > 0))
        ' >/dev/null 2>&1 <<<"$job" && printf true || printf false)
        [[ $required == true ]] || continue
        [[ $key == "$(jq -r '.source_sha256 + ":" + .target_language' <<<"$job")" ]] || continue
        src=$(jq -r '.original_source_text // .source_text // empty' <<<"$job")
        [[ $(printf '%s' "$src" | sha256sum | awk '{print $1}') == "$(jq -r '.source_sha256' <<<"$job")" ]] || continue

        if ! status=$(_gt_request "$node" \
            "$(jq -cn --arg job_id "$(jq -r '.job_id' <<<"$job")" \
                --arg attempt_id "$(jq -r '.attempt_id' <<<"$job")" \
                '{operation:"status",job_id:$job_id,attempt_id:$attempt_id}')" "$device"); then
            printf '4\n'
            return 0
        fi
        expected=$(jq -c '{target_language,attempt_id,job_id,selected_node}' <<<"$job")
        if ! jq -e --argjson expected "$expected" '
            type == "object" and .target_language == $expected.target_language
            and .attempt_id == $expected.attempt_id and .job_id == $expected.job_id
            and .selected_node == $expected.selected_node
        ' >/dev/null <<<"$status"; then
            continue
        fi
        state=$(jq -r '.status // ""' <<<"$status")
        if [[ $state == running ]]; then
            busy=$((busy + 1))
            continue
        fi
        if [[ $state == released ]]; then
            if jq -e '.status == "completed" or .status == "failed" or .status == "unknown" or .status == "rejected"' >/dev/null <<<"$entry"; then
                GATEWAY_STATE=$(jq -c --arg key "$key" '.auftraege[$key].released = true' <<<"$GATEWAY_STATE")
                _gt_save
            fi
            continue
        fi
        if [[ $state == unknown ]] &&
            [[ $(jq -r '.reason // ""' <<<"$status") != node_process_restarted ]]; then
            busy=$((busy + 1))
            continue
        fi
        [[ $state == completed || $state == failed || $state == unknown ]] || continue

        if jq -e '.status == "submitted" or .status == "unknown"' >/dev/null <<<"$entry"; then
            if _gt_consume_terminal "$job" "$key" "$status" >/dev/null 2>&1; then
                :
            else
                entry=$(jq -c --arg key "$key" '.auftraege[$key]' <<<"$GATEWAY_STATE")
                [[ $(jq -r '.status' <<<"$entry") == "$state" ]] || continue
            fi
            if [[ $state == unknown ]]; then
                GATEWAY_STATE=$(jq -c --arg key "$key" --argjson now "$(date +%s)" \
                    '.auftraege[$key].reconciliation =
                     {worker_status:"unknown",reason:"node_process_restarted",observed_at:$now}' \
                    <<<"$GATEWAY_STATE")
                _gt_save
            fi
        fi
        entry=$(jq -c --arg key "$key" '.auftraege[$key]' <<<"$GATEWAY_STATE")
        if [[ $(jq -r '.status' <<<"$entry") == "$state" ]] ||
            [[ $state == completed && $(jq -r '.status' <<<"$entry") == rejected ]]; then
            _gt_release "$job" "$key"
        fi
        processed=$((processed + 1))
        (( processed >= budget )) && break
    done <<<"$candidates"
    printf '%s\n' "$busy"
}
