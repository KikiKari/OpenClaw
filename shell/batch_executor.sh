#!/usr/bin/env bash
# abstraction-provenance: {"artifact_sha256": "d5b1630d19b98385f911d1156e3f5a9c36d79f1505678da2259021447bca333d", "source_sha256": "e586d4db5d99e8557c494f921bc7b731de30fced80a0edf945027fc98bc1cea0", "target_language": "shell"}
# batch_executor.py — portiert nach shell
# Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_executor.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# shellcheck source=batch_state.sh
source "$(dirname "${BASH_SOURCE[0]}")/batch_state.sh"

# shellcheck source=dependabot_monitor.sh
source "$(dirname "${BASH_SOURCE[0]}")/dependabot_monitor.sh"

# shellcheck source=github_actions_inbox.sh
source "$(dirname "${BASH_SOURCE[0]}")/github_actions_inbox.sh"

LANGUAGES=("${GITHUB_ACTIONS_INBOX_LANGUAGES[@]}")

# Release only after saving the outcome; retry cleanup without resubmitting.
release_terminal() {
    local run_id="$1"
    local run_attempt="$2"
    local record_status="$3"
    local record_released="$4"
    local job_selected_node="$5"
    local job_job_id="$6"
    local job_attempt_id="$7"
    local job_selected_device_id="$8"
    local transport_ref="$9"

    if [[ "$record_status" != "completed" && "$record_status" != "failed" ]] || [[ "$record_released" == "1" ]]; then
        return 0
    fi

    local response
    response=$(transport_request "$transport_ref" "$job_selected_node" \
        "{\"operation\":\"release\",\"job_id\":\"$job_job_id\",\"attempt_id\":\"$job_attempt_id\"}" \
        "$job_selected_device_id" 2>/dev/null) || return 0

    if [[ $(echo "$response" | jq -r '.status') == "released" ]] &&
       [[ $(echo "$response" | jq -r '.job_id') == "$job_job_id" ]] &&
       [[ $(echo "$response" | jq -r '.attempt_id') == "$job_attempt_id" ]] &&
       [[ $(echo "$response" | jq -r '.selected_node') == "$job_selected_node" ]] &&
       [[ $(echo "$response" | jq -r '.target_language') == * ]]; then
        batch_state_record_release "$run_id" "$run_attempt" "$job_job_id" "$job_attempt_id"
        batch_state_get_job "$run_id" "$run_attempt" "$job_job_id"
        return 0
    fi
}

# Submit once; after an uncertain result query the same node and attempt.
execute_or_resume() {
    local run_id="$1"
    local run_attempt="$2"
    local job_json="$3"
    local transport_ref="$4"

    local required_keys=("job_id" "attempt_id" "selected_node" "selected_device_id"
                         "target_language" "source_text" "source_sha256")
    
    for key in "${required_keys[@]}"; do
        if ! echo "$job_json" | jq -e ".${key}" >/dev/null 2>&1 || [[ -z $(echo "$job_json" | jq -r ".${key}") ]]; then
            echo "incomplete translation job" >&2
            return 1
        fi
    done

    local target_language
    target_language=$(echo "$job_json" | jq -r '.target_language')
    if ! [[ " ${LANGUAGES[*]} " =~ " $target_language " ]]; then
        echo "unsupported target language" >&2
        return 1
    fi

    local source_contract_version
    source_contract_version=$(echo "$job_json" | jq -r '.source_contract_version // empty')

    if [[ "$source_contract_version" == "2" ]]; then
        source_contract_verify "$job_json"
    else
        local source_text source_sha256 computed_sha256
        source_text=$(echo "$job_json" | jq -r '.source_text')
        source_sha256=$(echo "$job_json" | jq -r '.source_sha256')
        computed_sha256=$(echo -n "$source_text" | sha256sum | cut -d' ' -f1)
        if [[ "$computed_sha256" != "$source_sha256" ]]; then
            echo "source hash mismatch" >&2
            return 1
        fi
    fi

    batch_state_register_job "$run_id" "$run_attempt" "$job_json"
    local claimed
    claimed=$(batch_state_claim_job "$run_id" "$run_attempt" "$(echo "$job_json" | jq -r '.job_id')")
    local current
    current=$(batch_state_get_job "$run_id" "$run_attempt" "$(echo "$job_json" | jq -r '.job_id')")
    
    local current_status current_released
    current_status=$(echo "$current" | jq -r '.status')
    current_released=$(echo "$current" | jq -r '.released')

    if [[ "$current_status" == "completed" || "$current_status" == "failed" ]]; then
        local rt_job_selected_node rt_job_job_id rt_job_attempt_id rt_job_selected_device_id
        rt_job_selected_node=$(echo "$current" | jq -r '.job.selected_node')
        rt_job_job_id=$(echo "$current" | jq -r '.job.job_id')
        rt_job_attempt_id=$(echo "$current" | jq -r '.job.attempt_id')
        rt_job_selected_device_id=$(echo "$current" | jq -r '.job.selected_device_id')
        release_terminal "$run_id" "$run_attempt" "$current_status" "$current_released" \
                         "$rt_job_selected_node" "$rt_job_job_id" "$rt_job_attempt_id" "$rt_job_selected_device_id" "$transport_ref"
        return 0
    fi

    local original
    original=$(echo "$current" | jq -r '.job')
    local operation
    if [[ -n "$claimed" ]]; then
        operation="{\"operation\":\"execute\",\"job\":$(echo "$original" | jq -c .)}"
    else
        local orig_job_id orig_attempt_id
        orig_job_id=$(echo "$original" | jq -r '.job_id')
        orig_attempt_id=$(echo "$original" | jq -r '.attempt_id')
        operation="{\"operation\":\"status\",\"job_id\":\"$orig_job_id\",\"attempt_id\":\"$orig_attempt_id\"}"
    fi

    local response
    local orig_selected_node orig_selected_device_id
    orig_selected_node=$(echo "$original" | jq -r '.selected_node')
    orig_selected_device_id=$(echo "$original" | jq -r '.selected_device_id')
    response=$(transport_request "$transport_ref" "$orig_selected_node" "$operation" "$orig_selected_device_id" 2>/dev/null) || {
        local current_status_retry
        current_status_retry=$(echo "$current" | jq -r '.status')
        if [[ "$current_status_retry" != "unknown" ]]; then
            batch_state_record_outcome "$run_id" "$run_attempt" "$(echo "$job_json" | jq -r '.job_id')" \
                                       "$(echo "$original" | jq -r '.attempt_id')" "unknown"
        fi
        batch_state_get_job "$run_id" "$run_attempt" "$(echo "$job_json" | jq -r '.job_id')"
        return 0
    }

    if ! echo "$response" | jq -e 'type == "object"' >/dev/null 2>&1; then
        local current_status_invalid
        current_status_invalid=$(echo "$current" | jq -r '.status')
        if [[ "$current_status_invalid" != "unknown" ]]; then
            batch_state_record_outcome "$run_id" "$run_attempt" "$(echo "$job_json" | jq -r '.job_id')" \
                                       "$(echo "$original" | jq -r '.attempt_id')" "unknown"
        fi
        batch_state_get_job "$run_id" "$run_attempt" "$(echo "$job_json" | jq -r '.job_id')"
        return 0
    fi

    local required_response_keys=("job_id" "attempt_id" "selected_node" "target_language")
    for key in "${required_response_keys[@]}"; do
        local resp_val orig_val
        resp_val=$(echo "$response" | jq -r ".${key}")
        orig_val=$(echo "$original" | jq -r ".${key}")
        if [[ "$resp_val" != "$orig_val" ]]; then
            local current_status_mismatch
            current_status_mismatch=$(echo "$current" | jq -r '.status')
            if [[ "$current_status_mismatch" != "unknown" ]]; then
                batch_state_record_outcome "$run_id" "$run_attempt" "$(echo "$job_json" | jq -r '.job_id')" \
                                           "$(echo "$original" | jq -r '.attempt_id')" "unknown"
            fi
            batch_state_get_job "$run_id" "$run_attempt" "$(echo "$job_json" | jq -r '.job_id')"
            return 0
        fi
    done

    local response_status response_reason diagnostic_contract
    response_status=$(echo "$response" | jq -r '.status')
    response_reason=$(echo "$response" | jq -r '.reason // ""')
    diagnostic_contract=$(echo "$response" | jq -r '.diagnostic_contract // ""')

    if [[ "$response_status" == "completed" || "$response_status" == "failed" ]] &&
       [[ ! "$response_reason" =~ ^source_correction_ ]]; then
        if [[ "$diagnostic_contract" != "provider-errors-v2" ]]; then
            local state="worker_loaded_diagnostics_unverified"
            if [[ -n "$diagnostic_contract" ]]; then
                state="worker_installed_diagnostics_mismatch"
            fi
            local job_id_diag
            job_id_diag=$(echo "$job_json" | jq -r '.job_id')
            dependabot_monitor_health "gateway_worker_diagnostics" "$run_id/$run_attempt/$job_id_diag" "$state" || true
        fi
    fi

    if [[ "$response_status" == "completed" ]]; then
        local response_result
        response_result=$(echo "$response" | jq -r '.response // ""')
        batch_state_record_outcome "$run_id" "$run_attempt" "$(echo "$job_json" | jq -r '.job_id')" \
                                   "$(echo "$original" | jq -r '.attempt_id')" "completed" "$response_result"
    elif [[ "$response_status" == "failed" || "$response_status" == "unknown" ]]; then
        local allowed_reasons=("provider_multiple_failures" "provider_billing" "provider_authentication" "provider_permission" "provider_rate_limit"
                               "provider_invalid_request" "provider_model_unavailable" "provider_server_error"
                               "provider_timeout" "provider_transport" "provider_invalid_response" "provider_http_error"
                               "provider_response_too_large" "provider_invalid_json" "provider_missing_fields" "provider_incomplete_finish" "provider_empty_content"
                               "worker_failed" "worker_input_or_system" "worker_invalid_response" "worker_spawn_error"
                               "worker_response_too_large" "worker_exit_nonzero" "worker_invalid_job" "worker_node_mismatch"
                               "worker_credential_missing" "worker_invalid_settings" "provider_usage_limit"
                               "worker_installed_diagnostics_mismatch" "worker_loaded_diagnostics_unverified"
                               "source_correction_unsupported" "source_correction_source_hash_mismatch"
                               "source_correction_corrected_hash_mismatch" "source_correction_rejected")
        
        local reason="worker_unclassified"
        for r in "${allowed_reasons[@]}"; do
            if [[ "$response_reason" == "$r" ]]; then
                reason="$response_reason"
                break
            fi
        done
        
        local job_id_reason
        job_id_reason=$(echo "$job_json" | jq -r '.job_id')
        dependabot_monitor_health "gateway_worker" "$run_id/$run_attempt/$job_id_reason" "$reason" || true
        batch_state_record_outcome "$run_id" "$run_attempt" "$(echo "$job_json" | jq -r '.job_id')" \
                                   "$(echo "$original" | jq -r '.attempt_id')" "$response_status"
    fi

    local final_current
    final_current=$(batch_state_get_job "$run_id" "$run_attempt" "$(echo "$job_json" | jq -r '.job_id')")
    local final_status final_released f_job_selected_node f_job_job_id f_job_attempt_id f_job_selected_device_id
    final_status=$(echo "$final_current" | jq -r '.status')
    final_released=$(echo "$final_current" | jq -r '.released')
    f_job_selected_node=$(echo "$final_current" | jq -r '.job.selected_node')
    f_job_job_id=$(echo "$final_current" | jq -r '.job.job_id')
    f_job_attempt_id=$(echo "$final_current" | jq -r '.job.attempt_id')
    f_job_selected_device_id=$(echo "$final_current" | jq -r '.job.selected_device_id')
    release_terminal "$run_id" "$run_attempt" "$final_status" "$final_released" \
                     "$f_job_selected_node" "$f_job_job_id" "$f_job_attempt_id" "$f_job_selected_device_id" "$transport_ref"
}
