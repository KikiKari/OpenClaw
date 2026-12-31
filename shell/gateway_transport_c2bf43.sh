#!/usr/bin/env bash
# abstraction-provenance: {"artifact_sha256": "9b0e4eb9cff533768683e4c637949d4a8592d8d9cffccafadf0241a2f08cc89b", "source_sha256": "c2bf4314bea1e57db0eeef7f1f016888c3b4d90cdcde00ddf26f1214eb23cdaa", "target_language": "shell"}
# gateway_transport.py — portiert nach shell
# Quelle: python, Manager: gateway_transport.py
# Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# Gateway-authenticated transport with manager-owned attempt records.
# An attempt is saved before submission. If its outcome is uncertain, subsequent
# calls only query the same node and attempt; they do not submit it again.

FAILURE_REASONS='provider_billing provider_authentication provider_permission provider_rate_limit provider_invalid_request provider_model_unavailable provider_server_error provider_timeout provider_transport provider_invalid_response provider_http_error provider_response_too_large provider_invalid_json provider_missing_fields provider_incomplete_finish provider_empty_content provider_usage_limit worker_failed worker_input_or_system worker_invalid_job worker_node_mismatch worker_credential_missing worker_invalid_settings worker_response_too_large worker_exit_nonzero worker_unavailable worker_job_already_admitted worker_capacity node_process_restarted worker_invalid_response source_correction_unsupported source_correction_source_hash_mismatch source_correction_corrected_hash_mismatch source_correction_rejected'

GATEWAY_STATE='{}'
GATEWAY_URL=''
GATEWAY_TOKEN=''
GATEWAY_TIMEOUT=3900
GATEWAY_INTERVAL=3
GATEWAY_STATE_FILE=${GATEWAY_STATE_FILE:-}
REQUEST_RESULT=''
REQUEST_ERROR=''

gateway_now() {
    date +%s
}

gateway_save() {
    if [[ -n "$GATEWAY_STATE_FILE" ]]; then
        local tmp
        tmp="${GATEWAY_STATE_FILE}.tmp.$$"
        printf '%s\n' "$GATEWAY_STATE" > "$tmp"
        mv -f -- "$tmp" "$GATEWAY_STATE_FILE"
    fi
}

failure_reason() {
    local status=${1:-null} reason
    reason=$(jq -r '
        if type == "object" and (.reason | type) == "string"
        then .reason else "" end
    ' <<<"$status")
    if [[ " $FAILURE_REASONS " == *" $reason "* ]]; then
        printf '%s\n' "$reason"
    else
        printf '%s\n' unspecified
    fi
}

safe_diagnostics() {
    local status=${1:-null}
    jq -c --arg reasons "$FAILURE_REASONS" '
        def valid_reason:
            . == "provider_success" or (($reasons | split(" ")) | index(.) != null);
        def safe_code:
            type == "string"
            and test("^[A-Za-z0-9_][A-Za-z0-9_:.-]{0,127}$")
            and (test("^(sk[-_]|gh[pousr]_|github_pat_|tvly-|fc-|xox[baprs]-)"; "i") | not);
        (if type == "object" and (.diagnostics | type) == "array"
         then .diagnostics[:48] else [] end)
        | map(select(type == "object")
            | . as $item
            | select(($item.model | type) == "string")
            | select($item.model | test("^[A-Za-z0-9_.:/-]{1,160}$"))
            | select($item.provider == "openai" or $item.provider == "openrouter"
                     or $item.provider == "ollama" or $item.provider == "docker")
            | select(($item.reason | valid_reason))
            | {
                model: $item.model,
                provider: $item.provider,
                reason: $item.reason
              }
              + (if ($item.http_status | type) == "number"
                    and ($item.http_status | floor) == $item.http_status
                    and $item.http_status >= 100 and $item.http_status <= 599
                 then {http_status: $item.http_status} else {} end)
              + (if ($item.error_code | type) == "number"
                    and ($item.error_code | floor) == $item.error_code
                    and $item.error_code >= -2147483648 and $item.error_code <= 2147483647
                 then {error_code: $item.error_code}
                 elif ($item.error_code | safe_code)
                 then {error_code: $item.error_code} else {} end)
              + (if ($item.error_type | safe_code)
                 then {error_type: $item.error_type} else {} end))
    ' <<<"$status"
}

available_models() {
    local state=$1 node=$2 models=$3 now=${4:-$(gateway_now)}
    jq -c --arg node "$node" --argjson now "$now" --argjson models "$models" '
        (.provider_retry_after[$node] // {}) as $blocked
        | [$models[] | select(endswith(":free")
            or (($blocked[(split("/")[0])] // 0) <= $now))]
    ' <<<"$state"
}

record_attempt() {
    local key=$1 original=$2 status=$3 now=${4:-$(gateway_now)}
    local diagnostics
    diagnostics=$(safe_diagnostics "$status")
    GATEWAY_STATE=$(jq -c --arg key "$key" --argjson diagnostics "$diagnostics" \
        --argjson now "$now" '
        .auftraege[$key].diagnostics = $diagnostics
        | .auftraege[$key].observed_at = $now
        ' <<<"$GATEWAY_STATE")

    local count i detail provider model reason code
    count=$(jq 'length' <<<"$diagnostics")
    for ((i=0; i<count; i++)); do
        detail=$(jq -c ".[$i]" <<<"$diagnostics")
        provider=$(jq -r '.provider' <<<"$detail")
        model=$(jq -r '.model' <<<"$detail")
        reason=$(jq -r '.reason' <<<"$detail")
        [[ "$provider" == openrouter || "$provider" == openai ]] || continue
        [[ "$model" == *:free ]] && continue
        code=$(jq -r '.error_code // ""' <<<"$detail")
        if [[ $(jq -r '.http_status // 0' <<<"$detail") == 402 ]] ||
           [[ "$reason" == provider_billing ]] ||
           [[ "$code" == insufficient_quota || "$code" == credit_balance_exhausted ||
              "$code" == project_spend_limit_exceeded || "$code" == organization_spend_limit_exceeded ]]; then
            GATEWAY_STATE=$(jq -c --arg key "$key" --arg provider "$provider" \
                --argjson until "$((now + 300))" '
                .provider_retry_after //= {}
                | .provider_retry_after[(.auftraege[$key].job.selected_node)] //= {}
                | .provider_retry_after[(.auftraege[$key].job.selected_node)][$provider] = $until
                ' <<<"$GATEWAY_STATE")
        elif [[ "$reason" == provider_success ]]; then
            GATEWAY_STATE=$(jq -c --arg key "$key" --arg provider "$provider" '
                del(.provider_retry_after[(.auftraege[$key].job.selected_node)][$provider])
                ' <<<"$GATEWAY_STATE")
        fi
    done
}

log_diagnostics() {
    local node=$1 status=$2 diagnostics count i item reason model provider http code error_type kind
    case "$node" in node1|node2|node3|node4|node5|node6) ;; *) return 0 ;; esac
    diagnostics=$(safe_diagnostics "$status")
    count=$(jq 'length' <<<"$diagnostics")
    for ((i=0; i<count; i++)); do
        item=$(jq -c ".[$i]" <<<"$diagnostics")
        reason=$(jq -r '.reason' <<<"$item")
        [[ "$reason" == provider_success ]] && continue
        model=$(jq -r '.model' <<<"$item")
        provider=$(jq -r '.provider' <<<"$item")
        http=$(jq -r '.http_status // 0' <<<"$item")
        code=$(jq -r '.error_code // "unknown"' <<<"$item")
        error_type=$(jq -r '.error_type // "unknown"' <<<"$item")
        kind=$(jq -r 'if (.error_code | type) == "number" then "integer" else "string" end' <<<"$item")
        printf 'provider_detail node=%s model=%s provider=%s reason=%s http=%s code=%s error_type=%s code_kind=%s\n' \
            "$node" "$model" "$provider" "$reason" "$http" "$code" "$error_type" "$kind" >&2
    done
}

gateway_token() {
    local token config
    token=${OPENCLAW_GATEWAY_TOKEN:-}
    token=${token#"${token%%[![:space:]]*}"}
    token=${token%"${token##*[![:space:]]}"}
    if [[ -n "$token" ]]; then
        printf '%s\n' "$token"
        return 0
    fi
    config=${OPENCLAW_CONFIG_PATH:-"${HOME}/.openclaw/openclaw.json"}
    [[ -r "$config" ]] || return 0
    token=$(jq -r '
        if (.gateway.auth.token | type) == "string" then .gateway.auth.token else "" end
    ' "$config" 2>/dev/null || true)
    [[ "$token" == '${'* ]] && token=''
    token=${token#"${token%%[![:space:]]*}"}
    token=${token%"${token##*[![:space:]]}"}
    printf '%s\n' "$token"
}

gateway_transport_init() {
    local url=$1 token=$2 timeout=${3:-3900} interval=${4:-3}
    local scheme host
    scheme=${url%%://*}
    [[ "$url" == *://* ]] || { printf '%s\n' 'invalid Gateway URL' >&2; return 1; }
    [[ "$scheme" == http || "$scheme" == https ]] || { printf '%s\n' 'invalid Gateway URL' >&2; return 1; }
    host=${url#*://}
    host=${host%%/*}
    host=${host%%:*}
    if [[ "$scheme" == http && "$host" != 127.0.0.1 && "$host" != localhost && "$host" != '[::1]' && "$host" != ::1 ]]; then
        printf '%s\n' 'unencrypted Gateway must use loopback' >&2
        return 1
    fi
    [[ -n "${token//[[:space:]]/}" && "$timeout" =~ ^[0-9]+([.][0-9]+)?$ &&
       "$interval" =~ ^[0-9]+([.][0-9]+)?$ ]] || {
        printf '%s\n' 'Gateway token and positive timeouts required' >&2
        return 1
    }
    awk -v t="$timeout" -v i="$interval" 'BEGIN { exit !(t > 0 && i > 0) }' || {
        printf '%s\n' 'Gateway token and positive timeouts required' >&2
        return 1
    }
    GATEWAY_URL=$url
    GATEWAY_TOKEN=${token#"${token%%[![:space:]]*}"}
    GATEWAY_TOKEN=${GATEWAY_TOKEN%"${GATEWAY_TOKEN##*[![:space:]]}"}
    GATEWAY_TIMEOUT=$timeout
    GATEWAY_INTERVAL=$interval
}

_gateway_request() {
    local node=$1 request=$2 device_id=${3-} payload timeout tmp result
    REQUEST_RESULT=''
    REQUEST_ERROR='Gateway request failed'
    payload=$(jq -cn --arg node "$node" --arg device "$device_id" --argjson request "$request" '
        {node:$node, device_id:(if $device == "" then null else $device end), request:$request}
    ') || return 1
    timeout=40
    [[ "$node" == node4 ]] && timeout=150
    tmp=$(mktemp)
    if ! curl --silent --show-error --fail --max-time "$timeout" \
        -H "Authorization: Bearer $GATEWAY_TOKEN" \
        -H 'Content-Type: application/json' \
        --data-binary "$payload" "$GATEWAY_URL" -o "$tmp" 2>/dev/null; then
        rm -f -- "$tmp"
        return 1
    fi
    if [[ $(wc -c < "$tmp") -gt 4000000 ]]; then
        rm -f -- "$tmp"
        return 1
    fi
    if ! jq -e 'type == "object" and has("result")' "$tmp" >/dev/null 2>&1; then
        rm -f -- "$tmp"
        return 1
    fi
    if [[ -n "$device_id" ]] && ! jq -e --arg device "$device_id" '.device_id == $device' "$tmp" >/dev/null 2>&1; then
        rm -f -- "$tmp"
        return 1
    fi
    result=$(jq -c '.result' "$tmp")
    rm -f -- "$tmp"
    REQUEST_RESULT=$result
    return 0
}

gateway_available() {
    _gateway_request node1 '{"operation":"availability"}' || {
        printf '%s\n' 'Gateway request failed' >&2
        return 1
    }
    jq -e 'type == "object"' <<<"$REQUEST_RESULT" >/dev/null || {
        printf '%s\n' 'invalid node availability' >&2
        return 1
    }
    printf '%s\n' "$REQUEST_RESULT"
}

_gateway_release() {
    local original=$1 key=$2 entry result request
    entry=$(jq -c --arg key "$key" '.auftraege[$key] // {}' <<<"$GATEWAY_STATE")
    [[ $(jq -r '.released // false' <<<"$entry") == true ]] && return 0
    request=$(jq -cn --arg job "$(jq -r '.job_id' <<<"$original")" \
        --arg attempt "$(jq -r '.attempt_id' <<<"$original")" \
        '{operation:"release",job_id:$job,attempt_id:$attempt}')
    if ! _gateway_request "$(jq -r '.selected_node' <<<"$original")" "$request" \
        "$(jq -r '.selected_device_id' <<<"$original")"; then
        return 0
    fi
    result=$REQUEST_RESULT
    if jq -e --argjson original "$original" '
        type == "object" and .status == "released"
        and .job_id == $original.job_id
        and .attempt_id == $original.attempt_id
        and .selected_node == $original.selected_node
        and .target_language == $original.target_language
    ' <<<"$result" >/dev/null; then
        GATEWAY_STATE=$(jq -c --arg key "$key" '.auftraege[$key].released = true' <<<"$GATEWAY_STATE")
        gateway_save
    fi
}

gateway_release_pending() {
    local jobs count i job key
    jobs=$(jq -c '[.auftraege // {} | to_entries[]
        | select(.value | type == "object")
        | select(.value.status == "completed" or .value.status == "rejected" or .value.status == "failed")
        | select(.value.job | type == "object")
        | {key:.key,job:.value.job}]' <<<"$GATEWAY_STATE")
    count=$(jq 'length' <<<"$jobs")
    for ((i=0; i<count; i++)); do
        job=$(jq -c ".[$i].job" <<<"$jobs")
        key=$(jq -r ".[$i].key" <<<"$jobs")
        _gateway_release "$job" "$key"
    done
}

gateway_reject() {
    local job=$1 reason=$2 key entry
    key="$(jq -r '.source_sha256' <<<"$job"):$(jq -r '.target_language' <<<"$job")"
    entry=$(jq -c --arg key "$key" '.auftraege[$key] // null' <<<"$GATEWAY_STATE")
    [[ $(jq -r '.status // ""' <<<"$entry") == completed ]] || return 0
    if ! jq -e --argjson job "$job" '.job.attempt_id == $job.attempt_id' <<<"$entry" >/dev/null; then
        printf '%s\n' 'rejected attempt identity mismatch' >&2
        return 1
    fi
    GATEWAY_STATE=$(jq -c --arg key "$key" --arg reason "${reason:0:500}" '
        .auftraege[$key].status = "rejected"
        | .auftraege[$key].validation_error = $reason
    ' <<<"$GATEWAY_STATE")
    gateway_save
}

gateway_can_retry_failed() {
    local entry=$1 phase=${2-}
    jq -e --arg phase "$phase" '
        type == "object" and .status == "failed"
        and ($phase != "") and ($phase != (.job.model_phase // ""))
    ' <<<"$entry" >/dev/null 2>&1
}

_gateway_uuid() {
    if command -v uuidgen >/dev/null 2>&1; then
        uuidgen | tr '[:upper:]' '[:lower:]'
    else
        od -An -N16 -tx1 /dev/urandom | tr -d ' \n' |
            sed -E 's/^(.{8})(.{4})(.{4})(.{4})(.{12})$/\1-\2-\3-\4-\5/'
    fi
}

_gateway_consume_terminal() {
    local original=$1 key=$2 status=$3 state response reason
    state=$(jq -r '.status // ""' <<<"$status")
    if [[ "$state" == completed ]]; then
        response=$(jq -c '.response // null' <<<"$status")
        if ! jq -e --argjson original "$original" '
            type == "object" and .status == "ok"
            and .job_id == $original.job_id
            and .selected_node == $original.selected_node
            and .target_language == $original.target_language
            and (.code | type == "string") and (.code | gsub("^\\s+|\\s+$";"") | length > 0)
        ' <<<"$response" >/dev/null; then
            printf '%s\n' 'invalid translation result' >&2
            return 1
        fi
        record_attempt "$key" "$original" "$response"
        GATEWAY_STATE=$(jq -c --arg key "$key" --argjson response "$response" '
            .auftraege[$key].response = $response
            | .auftraege[$key].status = "completed"
        ' <<<"$GATEWAY_STATE")
        gateway_save
        log_diagnostics "$(jq -r '.selected_node' <<<"$original")" "$response"
        _gateway_release "$original" "$key"
        printf '%s\n' "$response"
        return 0
    fi
    if [[ "$state" == failed || "$state" == unknown ]]; then
        reason=$(failure_reason "$status")
        record_attempt "$key" "$original" "$status"
        GATEWAY_STATE=$(jq -c --arg key "$key" --arg state "$state" --arg reason "$reason" \
            --argjson now "$(gateway_now)" '
            .auftraege[$key].status = $state
            | .auftraege[$key].failure_reason = $reason
            | if $state == "failed" then .auftraege[$key].failed_at = $now else . end
        ' <<<"$GATEWAY_STATE")
        gateway_save
        log_diagnostics "$(jq -r '.selected_node' <<<"$original")" "$status"
        if [[ "$state" == failed ]]; then
            _gateway_release "$original" "$key"
        fi
        printf 'worker_%s:%s\n' "$state" "$reason" >&2
        return 1
    fi
    return 1
}

gateway_transport_call() {
    local job=$1 key entry status fresh=false original next_phase authorized_missing
    local deadline now request response
    if ! jq -e '
        (.source_sha256 // "") != "" and (.target_language // "") != ""
        and (.selected_device_id // "") != ""
    ' <<<"$job" >/dev/null; then
        printf '%s\n' 'missing source identity' >&2
        return 1
    fi
    key="$(jq -r '.source_sha256' <<<"$job"):$(jq -r '.target_language' <<<"$job")"
    GATEWAY_STATE=$(jq -c '.auftraege //= {}' <<<"$GATEWAY_STATE")
    entry=$(jq -c --arg key "$key" '.auftraege[$key] // null' <<<"$GATEWAY_STATE")
    next_phase=$(jq -r '.model_phase // ""' <<<"$job")
    authorized_missing=false
    if [[ $(jq -r '.status // ""' <<<"$entry") == retry_authorized_missing ]]; then
        authorized_missing=true
    fi

    if [[ $(jq -r '.status // ""' <<<"$entry") == rejected ]] ||
       gateway_can_retry_failed "$entry" "$next_phase" ||
       [[ "$authorized_missing" == true ]]; then
        if [[ "$authorized_missing" != true ]]; then
            original=$(jq -c '.job' <<<"$entry")
            _gateway_release "$original" "$key"
            entry=$(jq -c --arg key "$key" '.auftraege[$key]' <<<"$GATEWAY_STATE")
            if [[ $(jq -r '.released // false' <<<"$entry") != true ]]; then
                printf '%s\n' 'previous attempt release is unresolved' >&2
                return 1
            fi
        fi
        original=$(jq -c --arg attempt "$(_gateway_uuid)" --argjson job "$job" \
            '$job + {attempt_id:$attempt}' <<<"null")
        entry=$(jq -cn --argjson original "$original" --argjson previous "$entry" '
            {job:$original,status:"submitted",
             previous_attempts: (($previous.previous_attempts // []) + [{
                job_id:$previous.job.job_id,
                attempt_id:$previous.job.attempt_id,
                selected_node:$previous.job.selected_node,
                status:$previous.status,
                model_phase:$previous.job.model_phase,
                diagnostics:($previous.diagnostics // []),
                observed_at:$previous.observed_at,
                accepted:($previous.accepted // false),
                released:($previous.released // false),
                validation_error:$previous.validation_error,
                reconciliation:$previous.reconciliation
             }])}
        ')
        GATEWAY_STATE=$(jq -c --arg key "$key" --argjson entry "$entry" \
            '.auftraege[$key] = $entry' <<<"$GATEWAY_STATE")
        gateway_save
        fresh=true
    elif [[ "$entry" == null ]]; then
        original=$(jq -c --arg attempt "$(_gateway_uuid)" --argjson job "$job" \
            '$job + {attempt_id:$attempt}' <<<"null")
        entry=$(jq -cn --argjson original "$original" '{job:$original,status:"submitted"}')
        GATEWAY_STATE=$(jq -c --arg key "$key" --argjson entry "$entry" \
            '.auftraege[$key] = $entry' <<<"$GATEWAY_STATE")
        # Persist before any remote submission.
        gateway_save
        fresh=true
    fi

    entry=$(jq -c --arg key "$key" '.auftraege[$key]' <<<"$GATEWAY_STATE")
    original=$(jq -c '.job' <<<"$entry")
    job=$(jq -cn --argjson job "$job" --argjson original "$original" '$job + $original')
    if [[ $(jq -r '.released // false' <<<"$entry") == true &&
          $(jq -r '.status' <<<"$entry") == unknown ]]; then
        printf '%s\n' 'attempt requires reconciliation' >&2
        return 1
    fi
    response=$(jq -c '.response // null' <<<"$entry")
    if [[ "$response" != null ]]; then
        _gateway_release "$original" "$key"
        printf '%s\n' "$response"
        return 0
    fi
    if [[ $(jq -r '.status' <<<"$entry") == failed ]]; then
        printf '%s\n' 'attempt requires reconciliation' >&2
        return 1
    fi

    status=null
    if [[ "$fresh" == true ]]; then
        request=$(jq -cn --argjson original "$original" '{operation:"execute",job:$original}')
        if _gateway_request "$(jq -r '.selected_node' <<<"$original")" "$request" \
            "$(jq -r '.selected_device_id' <<<"$original")"; then
            status=$REQUEST_RESULT
        fi
    fi
    now=$(date +%s)
    deadline=$(awk -v now="$now" -v timeout="$GATEWAY_TIMEOUT" 'BEGIN {printf "%.6f",now+timeout}')
    while true; do
        if [[ "$status" == null ]]; then
            request=$(jq -cn --arg job "$(jq -r '.job_id' <<<"$original")" \
                --arg attempt "$(jq -r '.attempt_id' <<<"$original")" \
                '{operation:"status",job_id:$job,attempt_id:$attempt}')
            _gateway_request "$(jq -r '.selected_node' <<<"$original")" "$request" \
                "$(jq -r '.selected_device_id' <<<"$original")" || {
                printf '%s\n' 'Gateway request failed' >&2
                return 1
            }
            status=$REQUEST_RESULT
        fi
        if ! jq -e 'type == "object"' <<<"$status" >/dev/null; then
            printf '%s\n' 'attempt is not known by the node' >&2
            return 1
        fi
        if ! jq -e --argjson original "$original" '
            .job_id == $original.job_id and .attempt_id == $original.attempt_id
            and .selected_node == $original.selected_node
            and .target_language == $original.target_language
        ' <<<"$status" >/dev/null; then
            printf '%s\n' 'status identity mismatch' >&2
            return 1
        fi
        local worker_state
        worker_state=$(jq -r '.status // ""' <<<"$status")
        if [[ "$worker_state" == completed || "$worker_state" == failed || "$worker_state" == unknown ]]; then
            _gateway_consume_terminal "$original" "$key" "$status"
            return $?
        fi
        now=$(date +%s)
        if [[ "$worker_state" != running ]] ||
           awk -v now="$now" -v deadline="$deadline" 'BEGIN {exit !(now < deadline)}'; then
            printf '%s\n' 'attempt is unresolved' >&2
            return 1
        fi
        sleep "$GATEWAY_INTERVAL"
        status=null
    done
}

gateway_reconcile_node() {
    local node=$1 device=$2 budget=${3:-8}
    local current candidates candidate_count ordered start old_count cursor start_at busy=0
    local i row key entry job source digest request status state required_ok
    current=$(jq -r '.modellzyklus.start // ""' <<<"$GATEWAY_STATE")
    candidates=$(jq -c --arg node "$node" --arg device "$device" --arg current "$current" '
        [.auftraege // {} | to_entries[]
         | select(.value | type == "object")
         | select((.value.released // false) != true)
         | select(.value.status == "submitted" or .value.status == "unknown"
                  or .value.status == "completed" or .value.status == "failed"
                  or .value.status == "rejected")
         | select(.value.job.selected_node == $node
                  and .value.job.selected_device_id == $device)
         | {key:.key,entry:.value,job:.value.job}]
        | reverse
        | if $current != "" then sort_by(.job.model_cycle != $current) else . end
    ' <<<"$GATEWAY_STATE")
    candidate_count=$(jq 'length' <<<"$candidates")
    old_count=$((candidate_count > 4 ? candidate_count - 4 : 0))
    cursor=$(jq -r --arg node "$node" '.reconcile_cursor[$node] // 0' <<<"$GATEWAY_STATE")
    start_at=0
    if (( old_count > 0 )); then
        start_at=$((cursor % old_count))
    fi
    GATEWAY_STATE=$(jq -c --arg node "$node" --argjson next "$((start_at + (budget > 4 ? budget - 4 : 1)))" '
        .reconcile_cursor //= {} | .reconcile_cursor[$node] = $next
    ' <<<"$GATEWAY_STATE")
    ordered=$(jq -c --argjson start "$start_at" --argjson budget "$budget" '
        . as $all
        | ($all[:4]) + ([$all[4:][($start):]] + [$all[4:][:($start)]]) | add
        | .[:$budget]
    ' <<<"$candidates")
    candidate_count=$(jq 'length' <<<"$ordered")

    for ((i=0; i<candidate_count; i++)); do
        row=$(jq -c ".[$i]" <<<"$ordered")
        key=$(jq -r '.key' <<<"$row")
        entry=$(jq -c '.entry' <<<"$row")
        job=$(jq -c '.job' <<<"$row")
        if ! jq -e --arg key "$key" '
            all(.source_sha256,.target_language,.attempt_id,.job_id,.selected_node; . != null and . != "")
            and $key == (.source_sha256 + ":" + .target_language)
        ' <<<"$job" >/dev/null; then
            continue
        fi
        source=$(jq -r '.original_source_text // .source_text // ""' <<<"$job")
        digest=$(printf '%s' "$source" | sha256sum | awk '{print $1}')
        [[ "$digest" == "$(jq -r '.source_sha256' <<<"$job")" ]] || continue
        request=$(jq -cn --arg job "$(jq -r '.job_id' <<<"$job")" \
            --arg attempt "$(jq -r '.attempt_id' <<<"$job")" \
            '{operation:"status",job_id:$job,attempt_id:$attempt}')
        if ! _gateway_request "$node" "$request" "$device"; then
            printf '%s\n' 4
            return 0
        fi
        status=$REQUEST_RESULT
        required_ok=$(jq -r --argjson job "$job" '
            if type == "object"
               and .source_sha256 == $job.source_sha256
               and .target_language == $job.target_language
               and .attempt_id == $job.attempt_id
               and .job_id == $job.job_id
               and .selected_node == $job.selected_node
            then "yes" else "no" end
        ' <<<"$status")
        [[ "$required_ok" == yes ]] || continue
        state=$(jq -r '.status // ""' <<<"$status")
        if [[ "$state" == running ]]; then
            busy=$((busy + 1))
            continue
        fi
        if [[ "$state" == released ]]; then
            case "$(jq -r '.status' <<<"$entry")" in
                completed|failed|unknown|rejected)
                    GATEWAY_STATE=$(jq -c --arg key "$key" \
                        '.auftraege[$key].released = true' <<<"$GATEWAY_STATE")
                    gateway_save
                    ;;
            esac
            continue
        fi
        if [[ "$state" == unknown && $(jq -r '.reason // ""' <<<"$status") != node_process_restarted ]]; then
            busy=$((busy + 1))
            continue
        fi
        [[ "$state" == completed || "$state" == failed || "$state" == unknown ]] || continue
        case "$(jq -r '.status' <<<"$entry")" in
            submitted|unknown)
                if _gateway_consume_terminal "$job" "$key" "$status" >/dev/null 2>&1; then
                    :
                elif [[ "$state" == unknown ]]; then
                    GATEWAY_STATE=$(jq -c --arg key "$key" --argjson now "$(gateway_now)" '
                        .auftraege[$key].reconciliation = {
                            worker_status:"unknown",
                            reason:"node_process_restarted",
                            observed_at:$now
                        }
                    ' <<<"$GATEWAY_STATE")
                    gateway_save
                fi
                ;;
        esac
        entry=$(jq -c --arg key "$key" '.auftraege[$key]' <<<"$GATEWAY_STATE")
        if [[ $(jq -r '.status' <<<"$entry") == "$state" ]] ||
           [[ "$state" == completed && $(jq -r '.status' <<<"$entry") == rejected ]]; then
            _gateway_release "$job" "$key"
        fi
    done
    printf '%s\n' "$busy"
}
