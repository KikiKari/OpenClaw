#!/usr/bin/env bash
# abstraction-provenance: {"artifact_sha256": "97dd2dee29868d197cc73650fb90137a193cd20f7e16c02c17e060ae624ee1f2", "source_sha256": "e843cb0fb721d8a2de8f646cc456a47b5220d369db6dfe06d65785cb0eb2f1a2", "target_language": "shell"}
# actions_deadline_watchdog.py — portiert nach shell
# Quelle: python, OpenClaw@gateway1:work/abstractions-observer/actions_deadline_watchdog.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# Cancel only over-age Projects abstraction runs, including queued runs.

readonly BASE='https://api.github.com/repos/KikiKari/Projects/actions'
readonly WORKFLOW='abstraktionen.yml'
readonly MAX_AGE_SECONDS=18000  # 5 hours
readonly ACTIVE=('queued' 'in_progress' 'waiting' 'pending')

# Logging function
log() {
    local level=$1
    shift
    echo "$(date -u '+%Y-%m-%d %H:%M:%S') $level $*" >&2
}

# Make HTTP request and return JSON response
request_json() {
    local url=$1
    local token=$2
    local method=${3:-GET}
    
    local headers=(
        "-H" "Authorization: Bearer $token"
        "-H" "Accept: application/vnd.github+json"
        "-H" "User-Agent: openclaw-actions-deadline-watchdog"
    )
    
    if [[ $method == "POST" ]]; then
        curl -s --max-time 20 -X "$method" "${headers[@]}" -d '' "$url"
    else
        curl -s --max-time 20 -X "$method" "${headers[@]}" "$url"
    fi
}

# Parse ISO date to seconds since epoch
parse_iso_date() {
    local date_str=$1
    date -d "$date_str" +%s 2>/dev/null || echo "0"
}

# Calculate age in seconds
calculate_age() {
    local start_time=$1
    local now=$2
    echo $((now - start_time))
}

poll() {
    local token=$1
    local now=$(date -u +%s)
    local seen_runs=""
    local outcomes=()
    
    if [[ -z "$token" ]]; then
        echo "github_credential_missing" >&2
        return 1
    fi
    
    for status in "${ACTIVE[@]}"; do
        for ((page=1; page<=100; page++)); do
            local url="$BASE/workflows/$WORKFLOW/runs?status=$status&per_page=100&page=$page"
            local response
            response=$(request_json "$url" "$token")
            
            # Check if response is valid JSON
            if ! echo "$response" | jq -e . >/dev/null 2>&1; then
                echo "invalid_github_response" >&2
                return 1
            fi
            
            local runs_count
            runs_count=$(echo "$response" | jq -r '.workflow_runs | length')
            
            if [[ $runs_count -eq 0 ]]; then
                break
            fi
            
            for ((i=0; i<runs_count; i++)); do
                local run
                run=$(echo "$response" | jq -r ".workflow_runs[$i]")
                
                local rid
                rid=$(echo "$run" | jq -r '.id')
                
                local created
                created=$(echo "$run" | jq -r '.created_at')
                
                # Skip if invalid data or already seen
                if [[ "$rid" == "null" ]] || [[ "$created" == "null" ]] || [[ "$seen_runs" == *",$rid,"* ]]; then
                    continue
                fi
                
                seen_runs="$seen_runs,$rid,"
                
                local started
                started=$(parse_iso_date "$created")
                
                if [[ $started -eq 0 ]]; then
                    continue
                fi
                
                local age
                age=$(calculate_age "$started" "$now")
                
                if [[ $age -lt $MAX_AGE_SECONDS ]]; then
                    if [[ ("$status" == "queued" || "$status" == "waiting" || "$status" == "pending") && $age -ge 3600 ]]; then
                        outcomes+=("$rid:workflow_queue_wait_long")
                    fi
                    
                    if [[ "$status" == "in_progress" ]]; then
                        local job_inspection_failed=false
                        
                        for ((job_page=1; job_page<=100; job_page++)); do
                            local job_url="$BASE/runs/$rid/jobs?per_page=100&page=$job_page"
                            local job_response
                            job_response=$(request_json "$job_url" "$token")
                            
                            # Check if response is valid JSON
                            if ! echo "$job_response" | jq -e . >/dev/null 2>&1; then
                                outcomes+=("$rid:watchdog_job_inspection_unavailable")
                                job_inspection_failed=true
                                break
                            fi
                            
                            local jobs_count
                            jobs_count=$(echo "$job_response" | jq -r '.jobs | length')
                            
                            for ((j=0; j<jobs_count; j++)); do
                                local job
                                job=$(echo "$job_response" | jq -r ".jobs[$j]")
                                
                                local steps_count
                                steps_count=$(echo "$job" | jq -r '.steps | length')
                                
                                for ((k=0; k<steps_count; k++)); do
                                    local step
                                    step=$(echo "$job" | jq -r ".steps[$k]")
                                    
                                    local step_status
                                    step_status=$(echo "$step" | jq -r '.status')
                                    
                                    local started_at
                                    started_at=$(echo "$step" | jq -r '.started_at')
                                    
                                    if [[ "$step_status" != "in_progress" ]] || [[ "$started_at" == "null" ]]; then
                                        continue
                                    fi
                                    
                                    local when
                                    when=$(parse_iso_date "$started_at")
                                    
                                    if [[ $when -eq 0 ]]; then
                                        continue
                                    fi
                                    
                                    local step_age
                                    step_age=$(calculate_age "$when" "$now")
                                    
                                    if [[ $step_age -ge 1800 ]]; then
                                        local step_name
                                        step_name=$(echo "$step" | jq -r '.name')
                                        
                                        if [[ "$step_name" == "Gateway-Auftrag vorbereiten" ]]; then
                                            outcomes+=("$rid:workflow_source_preparation_slow")
                                        elif [[ "$step_name" == "Ergebnis empfangen und pruefen" ]]; then
                                            outcomes+=("$rid:workflow_gateway_result_wait_long")
                                        fi
                                    fi
                                done
                            done
                            
                            if [[ $jobs_count -lt 100 ]]; then
                                break
                            fi
                        done
                        
                        if [[ $job_inspection_failed == false ]] && [[ $job_page -gt 100 ]]; then
                            echo "pagination_limit" >&2
                            return 1
                        fi
                    fi
                    continue
                fi
                
                # Cancel the run
                local cancel_result
                cancel_result=$(request_json "$BASE/runs/$rid/cancel" "$token" "POST" 2>&1)
                local cancel_exit_code=$?
                
                if [[ $cancel_exit_code -eq 0 ]]; then
                    if [[ "$status" == "in_progress" ]]; then
                        outcomes+=("$rid:workflow_run_age_exceeded")
                    else
                        outcomes+=("$rid:workflow_queue_delay_exceeded")
                    fi
                else
                    # Check if it's a conflict (409) which means already terminal
                    if echo "$cancel_result" | grep -q "409"; then
                        outcomes+=("$rid:already_terminal")
                    else
                        outcomes+=("$rid:cancel_failed")
                    fi
                fi
            done
            
            if [[ $runs_count -lt 100 ]]; then
                break
            fi
        done
        
        if [[ $page -gt 100 ]]; then
            echo "pagination_limit" >&2
            return 1
        fi
    done
    
    # Output outcomes
    for outcome in "${outcomes[@]}"; do
        echo "$outcome"
    done
}

main() {
    local token=""
    
    if [[ -n "${GITHUB_TOKEN:-}" ]]; then
        token="$GITHUB_TOKEN"
    elif [[ -n "${GH_TOKEN:-}" ]]; then
        token="$GH_TOKEN"
    elif [[ -n "${GH_ACCESS_TOKEN:-}" ]]; then
        token="$GH_ACCESS_TOKEN"
    fi
    
    local outcomes
    local poll_exit_code=0
    outcomes=$(poll "$token") || poll_exit_code=$?
    
    if [[ $poll_exit_code -ne 0 ]]; then
        local state=""
        case "$(echo "$outcomes" | tail -n 1)" in
            "github_credential_missing")
                state="watchdog_github_auth_unavailable"
                ;;
            "invalid_github_response")
                state="watchdog_github_response_invalid"
                ;;
            "pagination_limit")
                state="watchdog_pagination_incomplete"
                ;;
            *)
                state="watchdog_unavailable"
                ;;
        esac
        
        log ERROR "watchdog_failed state=$state"
        
        # Try to report health status
        if command -v dependabot_monitor.py >/dev/null 2>&1; then
            dependabot_monitor.py health 'actions_watchdog' 'global' "$state" || true
        fi
        
        return 1
    fi
    
    # Process outcomes
    if [[ -n "$outcomes" ]]; then
        while IFS= read -r line; do
            if [[ -n "$line" ]]; then
                local rid=$(echo "$line" | cut -d: -f1)
                local status=$(echo "$line" | cut -d: -f2)
                log WARNING "run=$rid status=$status"
                
                # Report health status if monitor exists
                if command -v dependabot_monitor.py >/dev/null 2>&1; then
                    dependabot_monitor.py health 'actions_watchdog' "$rid" "$status" || true
                fi
            fi
        done <<< "$outcomes"
    fi
    
    # Wake up batch if script exists
    if command -v actions_batch_wakeup.py >/dev/null 2>&1; then
        local wakeup_result
        wakeup_result=$(actions_batch_wakeup.py wake "$token" 2>&1) || true
        log INFO "batch_wakeup=$wakeup_result"
    fi
    
    # Report global health OK
    if command -v dependabot_monitor.py >/dev/null 2>&1; then
        dependabot_monitor.py health 'actions_watchdog' 'global' 'ok' || true
    fi
    
    return 0
}

main "$@"
