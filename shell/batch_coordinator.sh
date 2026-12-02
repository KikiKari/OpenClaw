#!/usr/bin/env bash
# abstraction-provenance: {"artifact_sha256": "9ac1f2b4eace0e751e2657dfefd7bf85e11d4d5d1efcaaac2e85931023688292", "source_sha256": "79356158ccf6e0f9bc0fda16f3eb6c8afe02a622c9507ad9bd0c510d26852c99", "target_language": "shell"}
# batch_coordinator.py — portiert nach shell
# Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_coordinator.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# Resume a validated Actions batch without changing node identity on retry.

# Globale Variablen für Zustandsverwaltung
declare -A _last_rebalance

# Funktion zum Neubalancieren ausstehender Aufträge
rebalance_pending() {
    local run_id="$1"
    local attempt="$2"
    local records_ref="$3"
    local transport="$4"
    local blocked_ref="$5"
    
    local now key diff_time
    now=$(date +%s)
    key="${run_id}_${attempt}"
    
    # Prüfen ob letzter Rebalance innerhalb von 60 Sekunden war
    if [[ -n "${_last_rebalance[$key]:-}" ]]; then
        diff_time=$((now - _last_rebalance[$key]))
        if (( diff_time < 60 )); then
            return
        fi
    fi
    
    _last_rebalance[$key]=$now
    
    # Pending Jobs sammeln
    local pending_jobs=()
    eval "local records_count=\${#${records_ref}[@]}"
    for (( i=0; i<records_count; i++ )); do
        eval "local record_status=\${${records_ref}[$i,status]:-}"
        if [[ "$record_status" == "pending" ]]; then
            pending_jobs+=("$i")
        fi
    done
    
    if (( ${#pending_jobs[@]} == 0 )); then
        return
    fi
    
    # Verfügbarkeit prüfen
    local availability_json
    availability_json=$($transport available)
    
    # Manager laden und freien Speicher ermitteln
    local manager_output free_output
    manager_output=$(batch_preparer load_manager)
    free_output=$(echo "$manager_output" | jq -r '.node_speicherstatus()')
    
    # Unterstützte Nodes finden
    local supported_nodes=()
    local nodes_list=("node1" "node2" "node3" "node4" "node5" "node6")
    
    for node in "${nodes_list[@]}"; do
        local is_blocked=""
        eval "local blocked_array=(\"\${${blocked_ref}[@]}\")"
        for blocked_node in "${blocked_array[@]}"; do
            if [[ "$blocked_node" == "$node" ]]; then
                is_blocked="true"
                break
            fi
        done
        
        if [[ -z "$is_blocked" ]]; then
            local node_available
            node_available=$(echo "$availability_json" | jq -r ".${node}")
            if [[ "$node_available" == "true" ]]; then
                local node_id
                node_id=$(echo "$availability_json" | jq -r ".node_ids.${node}")
                if [[ -n "$node_id" && "$node_id" != "null" ]]; then
                    local has_reserve
                    has_reserve=$(echo "$manager_output" | jq -r ".node_hat_reserve(\"$node\", \"$node_id\", $free_output)")
                    if [[ "$has_reserve" == "true" ]]; then
                        supported_nodes+=("$node")
                    fi
                fi
            fi
        fi
    done
    
    if (( ${#supported_nodes[@]} == 0 )); then
        dependabot_monitor health "gateway_batch" "${run_id}/${attempt}" "node_pending_no_eligible_target"
        return
    fi
    
    # Zähler für jeden Node initialisieren
    declare -A counts
    for node in "${supported_nodes[@]}"; do
        counts["$node"]=0
        for i in "${pending_jobs[@]}"; do
            eval "local selected_node=\${${records_ref}[$i,job.selected_node]:-}"
            if [[ "$selected_node" == "$node" ]]; then
                counts["$node"]=$((counts["$node"] + 1))
            fi
        done
    done
    
    # Source Counts berechnen
    declare -A source_counts
    eval "local total_records=\${#${records_ref}[@]}"
    for (( i=0; i<total_records; i++ )); do
        eval "local sha=\${${records_ref}[$i,job.source_sha256]:-}"
        if [[ -n "$sha" ]]; then
            source_counts["$sha"]=$((${source_counts["$sha"]:-0} + 1))
        fi
    done
    
    # Neuzuweisung durchführen
    for i in "${pending_jobs[@]}"; do
        eval "local job_text=\${${records_ref}[$i,job.source_text]:-}"
        eval "local old_node=\${${records_ref}[$i,job.selected_node]:-}"
        
        if [[ -n "$job_text" ]]; then
            eval "local sha=\${${records_ref}[$i,job.source_sha256]:-}"
            local weight
            weight=$(echo -n "$job_text" | wc -c)
            weight=$((weight * ${source_counts["$sha"]:-1}))
            
            # Eligible Nodes bestimmen
            local eligible_nodes=()
            for node in "${nodes_list[@]}"; do
                local found_supported=""
                for sup_node in "${supported_nodes[@]}"; do
                    if [[ "$sup_node" == "$node" ]]; then
                        found_supported="true"
                        break
                    fi
                done
                
                if [[ -n "$found_supported" ]]; then
                    eval "local contract_version=\${${records_ref}[$i,job.source_contract_version]:-}"
                    if [[ "$contract_version" != "2" ]] || [[ "$node" == "node2" || "$node" == "node3" || "$node" == "node4" || "$node" == "node6" ]]; then
                        eligible_nodes+=("$node")
                    fi
                fi
            done
            
            if (( ${#eligible_nodes[@]} > 0 )); then
                # Ziel-Node mit minimaler Count finden
                local target_node=""
                local min_count=""
                for node in "${eligible_nodes[@]}"; do
                    if [[ -z "$min_count" ]] || (( ${counts["$node"]} < min_count )); then
                        min_count=${counts["$node"]}
                        target_node="$node"
                    fi
                done
                
                # Prüfen ob aktuelle Zuweisung gültig ist
                local current_valid=""
                if [[ -n "$old_node" ]]; then
                    eval "local device_id=\${${records_ref}[$i,job.selected_device_id]:-}"
                    local old_node_found=""
                    for el_node in "${eligible_nodes[@]}"; do
                        if [[ "$el_node" == "$old_node" ]]; then
                            old_node_found="true"
                            break
                        fi
                    done
                    
                    if [[ -n "$old_node_found" ]] && [[ -n "$device_id" ]]; then
                        current_valid="true"
                    fi
                fi
                
                # Entscheiden ob Neuzuweisung notwendig ist
                local should_move=""
                if [[ -z "$current_valid" ]] || [[ "$target_node" != "$old_node" ]] || (( ${counts["$old_node"]:-0} > ${counts["$target_node"]} + 1 )); then
                    should_move="true"
                fi
                
                if [[ -n "$should_move" ]]; then
                    eval "local job_id=\${${records_ref}[$i,job.job_id]:-}"
                    local moved_result
                    moved_result=$(batch_state reassign_pending "$run_id" "$attempt" "$job_id" "$target_node" "$(echo "$availability_json" | jq -r ".node_ids.${target_node}")")
                    
                    if [[ -n "$moved_result" && "$moved_result" != "null" ]]; then
                        if [[ -n "$old_node" ]] && [[ -n "${counts["$old_node"]:-}" ]]; then
                            counts["$old_node"]=$((${counts["$old_node"]} - 1))
                        fi
                        counts["$target_node"]=$((${counts["$target_node"]} + 1))
                        
                        # Job aktualisieren
                        eval "${records_ref}[$i,job]=\$moved_result"
                    fi
                fi
            fi
        fi
    done
}

# Hauptprozess-Funktion
process() {
    local manifest="$1"
    local token="$2"
    local transport="$3"
    
    # Jobs validieren
    local jobs_json count
    jobs_json=$(echo "$manifest" | jq -r '.jobs')
    count=$(echo "$manifest" | jq -r '.count')
    github_actions_inbox validate_jobs "$jobs_json" "$count"
    
    # Batch registrieren
    batch_state register_batch "$manifest"
    
    local run_id attempt
    run_id=$(echo "$manifest" | jq -r '.run_id')
    attempt=$(echo "$manifest" | jq -r '.run_attempt')
    
    # Existierende und neue Items identifizieren
    declare -A existing_jobs
    local new_items=()
    
    local jobs_length
    jobs_length=$(echo "$jobs_json" | jq 'length')
    
    for (( i=0; i<jobs_length; i++ )); do
        local item
        item=$(echo "$jobs_json" | jq -r ".[$i]")
        local job_id
        job_id=$(echo "$item" | jq -r '.job_id')
        
        local record
        record=$(batch_state get_job "$run_id" "$attempt" "$job_id")
        
        if [[ -z "$record" || "$record" == "null" ]]; then
            new_items+=("$item")
        else
            local original
            original=$(echo "$record" | jq -r '.job')
            
            # Exclusion Reasons prüfen
            local excluded_reason
            excluded_reason=$(echo "$original" | jq -r '.excluded_reason')
            case "$excluded_reason" in
                "source_contains_credentials"|"source_too_large"|"source_invalid_utf8"|"source_target_ineligible"|"source_empty")
                    dependabot_monitor health "gateway_worker" "${run_id}/${attempt}/${job_id}" "$excluded_reason"
                    ;;
            esac
            
            # Job Validität prüfen
            local orig_sha256 orig_lang target_lang
            orig_sha256=$(echo "$original" | jq -r '.source_sha256')
            orig_lang=$(echo "$original" | jq -r '.source_language')
            target_lang=$(echo "$original" | jq -r '.target_language')
            
            local item_sha256 item_lang item_target_lang
            item_sha256=$(echo "$item" | jq -r '.source_sha256')
            item_lang=$(echo "$item" | jq -r '.source_language')
            item_target_lang=$(echo "$item" | jq -r '.target_language')
            
            if [[ "$orig_sha256" != "$item_sha256" ]] || [[ "$orig_lang" != "$item_lang" ]] || [[ "$target_lang" != "$item_target_lang" ]]; then
                echo "persisted job does not match request" >&2
                exit 1
            fi
            
            existing_jobs["$job_id"]="$original"
        fi
    done
    
    # Neue Items vorbereiten
    if (( ${#new_items[@]} > 0 )); then
        local new_manifest
        new_manifest=$(echo "$manifest" | jq --argjson items "$(printf '%s\n' "${new_items[@]}" | jq -s '.')" '.jobs = $items')
        
        local prepared_jobs
        prepared_jobs=$(batch_preparer prepare "$new_manifest" "$token" "$transport")
        
        local prep_length
        prep_length=$(echo "$prepared_jobs" | jq 'length')
        
        for (( i=0; i<prep_length; i++ )); do
            local job
            job=$(echo "$prepared_jobs" | jq -r ".[$i]")
            local job_id
            job_id=$(echo "$job" | jq -r '.job_id')
            
            local excl_reason
            excl_reason=$(echo "$job" | jq -r '.excluded_reason')
            
            case "$excl_reason" in
                "source_contains_credentials"|"source_too_large"|"source_invalid_utf8"|"source_target_ineligible"|"source_empty")
                    batch_state register_excluded "$run_id" "$attempt" "$job"
                    dependabot_monitor health "gateway_worker" "${run_id}/${attempt}/${job_id}" "$excl_reason"
                    ;;
                *)
                    batch_state register_job "$run_id" "$attempt" "$job"
                    ;;
            esac
            
            existing_jobs["$job_id"]="$job"
        done
    fi
    
    # Records für alle Jobs erstellen
    declare -A records
    local all_jobs
    all_jobs=$(echo "$manifest" | jq -r '.jobs')
    local all_length
    all_length=$(echo "$all_jobs" | jq 'length')
    
    for (( i=0; i<all_length; i++ )); do
        local item
        item=$(echo "$all_jobs" | jq -r ".[$i]")
        local job_id
        job_id=$(echo "$item" | jq -r '.job_id')
        
        records["$i,status"]="pending"  # Default-Wert
        records["$i,job"]="$item"
    done
    
    # Datenbankverbindung herstellen und Health Checks abrufen
    local db_connection failures credit_info
    db_connection=$(observation_queue connect)
    
    dependabot_monitor init "$db_connection"
    
    failures=$(echo "$db_connection" | sqlite3 -json -separator '|' "SELECT scope,state,updated_at FROM provider_health WHERE provider='gateway_worker' AND scope LIKE '${run_id}/${attempt}/%'")
    credit_info=$(echo "$db_connection" | sqlite3 -json -separator '|' "SELECT state,updated_at FROM provider_health WHERE provider='gateway_provider_credit' AND scope='openrouter-gateway'")
    
    # Blocked und Billing Latest Sets erstellen
    declare -a blocked_nodes
    declare -A billing_latest
    
    local fail_lines
    IFS='|' read -ra fail_lines <<< "$failures"
    
    for line in "${fail_lines[@]}"; do
        IFS='|' read -r scope reason updated_at <<< "$line"
        local jid
        jid=$(basename "$scope")
        
        local found_record=""
        for (( k=0; k<all_length; k++ )); do
            local check_id
            check_id=$(echo "${records[$k,job]:-}" | jq -r '.job_id')
            if [[ "$check_id" == "$jid" ]]; then
                found_record="$k"
                break
            fi
        done
        
        if [[ -n "$found_record" ]]; then
            eval "local record_status=\${records[$found_record,status]:-}"
            if [[ "$record_status" == "failed" ]]; then
                local node
                node=$(echo "${records[$found_record,job]:-}" | jq -r '.selected_node')
                
                case "$reason" in
                    "provider_authentication"|"provider_permission")
                        blocked_nodes+=("$node")
                        ;;
                    "provider_billing")
                        if [[ -n "$updated_at" ]]; then
                            local current_max=${billing_latest["$node"]:-0}
                            if (( updated_at > current_max )); then
                                billing_latest["$node"]=$updated_at
                            fi
                        fi
                        ;;
                esac
            fi
        fi
    done
    
    # Credit Freshness prüfen
    local credit_fresh=""
    if [[ -n "$credit_info" ]]; then
        local credit_state credit_updated
        IFS='|' read -r credit_state credit_updated <<< "$credit_info"
        local now_timestamp
        now_timestamp=$(date +%s)
        
        if [[ "$credit_state" == "ok" ]] && (( credit_updated >= 0 )) && (( now_timestamp - credit_updated <= 900 )); then
            credit_fresh="true"
        fi
    fi
    
    # Recovering Nodes identifizieren
    declare -A recovering_nodes
    for node in "${!billing_latest[@]}"; do
        local is_blocked=""
        for blocked_node in "${blocked_nodes[@]}"; do
            if [[ "$blocked_node" == "$node" ]]; then
                is_blocked="true"
                break
            fi
        done
        
        if [[ -z "$is_blocked" ]] && [[ -n "$credit_fresh" ]]; then
            local credit_timestamp
            credit_timestamp=$(echo "$credit_info" | cut -d'|' -f2)
            if (( credit_timestamp > ${billing_latest["$node"]} )); then
                recovering_nodes["$node"]="true"
            fi
        fi
    done
    
    # Blocked Nodes aktualisieren
    for node in "${!billing_latest[@]}"; do
        local is_recovering=${recovering_nodes["$node"]:-""}
        if [[ -z "$is_recovering" ]]; then
            blocked_nodes+=("$node")
        fi
    done
    
    # Recovering Nodes verarbeiten
    if (( ${#recovering_nodes[@]} > 0 )); then
        local recovery_availability recovery_ids manager recovery_free
        recovery_availability=$($transport available)
        recovery_ids=$(echo "$recovery_availability" | jq -r '.node_ids')
        manager=$(batch_preparer load_manager)
        recovery_free=$(echo "$manager" | jq -r '.node_speicherstatus()')
        
        for node in "${!recovering_nodes[@]}"; do
            local device_id
            device_id=$(echo "$recovery_ids" | jq -r ".${node}")
            
            local node_available node_valid device_valid pending_with_different_device has_reserve
            node_available=$(echo "$recovery_availability" | jq -r ".${node}")
            node_valid=$([[ "$node_available" == "true" ]] && echo "true" || echo "")
            device_valid=$([[ -n "$device_id" && "$device_id" != "null" ]] && echo "true" || echo "")
            
            pending_with_different_device=""
            for (( k=0; k<all_length; k++ )); do
                eval "local status_check=\${records[$k,status]:-}"
                eval "local sel_node=\${records[$k,job.selected_node]:-}"
                eval "local sel_device=\${records[$k,job.selected_device_id]:-}"
                
                if [[ "$status_check" == "pending" ]] && [[ "$sel_node" == "$node" ]] && [[ "$sel_device" != "$device_id" ]]; then
                    pending_with_different_device="true"
                    break
                fi
            done
            
            has_reserve=$(echo "$manager" | jq -r ".node_hat_reserve(\"$node\", \"$device_id\", $recovery_free)")
            
            if [[ -z "$node_valid" ]] || [[ -z "$device_valid" ]] || [[ -n "$pending_with_different_device" ]] || [[ "$has_reserve" != "true" ]]; then
                blocked_nodes+=("$node")
            fi
        done
    fi
    
    # Blocked Nodes verarbeiten
    if (( ${#blocked_nodes[@]} > 0 )); then
        local availability_data node_ids_data manager_data free_data
        availability_data=$($transport available)
        node_ids_data=$(echo "$availability_data" | jq -r '.node_ids')
        manager_data=$(batch_preparer load_manager)
        free_data=$(echo "$manager_data" | jq -r '.node_speicherstatus()')
        
        local candidate_nodes=()
        local base_nodes=("node1" "node2" "node3" "node4" "node5" "node6")
        
        for node in "${base_nodes[@]}"; do
            local is_blocked=""
            for blocked_node in "${blocked_nodes[@]}"; do
                if [[ "$blocked_node" == "$node" ]]; then
                    is_blocked="true"
                    break
                fi
            done
            
            if [[ -z "$is_blocked" ]]; then
                local avail_check
                avail_check=$(echo "$availability_data" | jq -r ".${node}")
                if [[ "$avail_check" == "true" ]]; then
                    local node_id_check
                    node_id_check=$(echo "$node_ids_data" | jq -r ".${node}")
                    if [[ -n "$node_id_check" && "$node_id_check" != "null" ]]; then
                        local reserve_check
                        reserve_check=$(echo "$manager_data" | jq -r ".node_hat_reserve(\"$node\", \"$node_id_check\", $free_data)")
                        if [[ "$reserve_check" == "true" ]]; then
                            candidate_nodes+=("$node")
                        fi
                    fi
                fi
            fi
        done
        
        # Load Array erstellen
        declare -A load_array
        for node in "${candidate_nodes[@]}"; do
            load_array["$node"]=0
            for (( k=0; k<all_length; k++ )); do
                eval "local status=\${records[$k,status]:-}"
                eval "local sel_node=\${records[$k,job.selected_node]:-}"
                if [[ "$status" == "pending" ]] && [[ "$sel_node" == "$node" ]]; then
                    load_array["$node"]=$((${load_array["$node"]} + 1))
                fi
            done
        done
        
        # Noch keine Kandidaten verfügbar?
        local no_candidates="true"
        for (( k=0; k<all_length; k++ )); do
            eval "local status=\${records[$k,status]:-}"
            eval "local sel_node=\${records[$k,job.selected_node]:-}"
            for blocked_node in "${blocked_nodes[@]}"; do
                if [[ "$status" == "pending" ]] && [[ "$sel_node" == "$blocked_node" ]]; then
                    no_candidates=""
                    break
                fi
            done
            if [[ -z "$no_candidates" ]]; then
                break
            fi
        done
        
        if [[ -n "$no_candidates" ]] && (( ${#candidate_nodes[@]} == 0 )); then
            dependabot_monitor health "gateway_batch" "${run_id}/${attempt}" "node_pending_no_eligible_target"
        fi
        
        # Manifest Jobs verarbeiten
        for (( i=0; i<all_length; i++ )); do
            local item
            item=$(echo "$all_jobs" | jq -r ".[$i]")
            local jid
            jid=$(echo "$item" | jq -r '.job_id')
            
            eval "local rec_status=\${records[$i,status]:-}"
            eval "local rec_node=\${records[$i,job.selected_node]:-}"
            
            local is_blocked_job=""
            for blocked_node in "${blocked_nodes[@]}"; do
                if [[ "$rec_node" == "$blocked_node" ]]; then
                    is_blocked_job="true"
                    break
                fi
            done
            
            if [[ "$rec_status" == "pending" ]] && [[ -n "$is_blocked_job" ]]; then
                local supported_list=()
                for cand_node in "${candidate_nodes[@]}"; do
                    eval "local contract_ver=\${records[$i,job.source_contract_version]:-}"
                    if [[ "$contract_ver" != "2" ]] || [[ "$cand_node" == "node2" || "$cand_node" == "node3" || "$cand_node" == "node4" || "$cand_node" == "node6" ]]; then
                        supported_list+=("$cand_node")
                    fi
                done
                
                if (( ${#supported_list[@]} > 0 )); then
                    local target_node=""
                    local min_load=""
                    for node in "${supported_list[@]}"; do
                        if [[ -z "$min_load" ]] || (( ${load_array["$node"]} < min_load )); then
                            min_load=${load_array["$node"]}
                            target_node="$node"
                        fi
                    done
                    
                    if [[ -n "$target_node" ]]; then
                        local changed_result
                        changed_result=$(batch_state reassign_pending "$run_id" "$attempt" "$jid" "$target_node" "$(echo "$node_ids_data" | jq -r ".${target_node}")")
                        
                        if [[ -n "$changed_result" && "$changed_result" != "null" ]]; then
                            existing_jobs["$jid"]="$changed_result"
                            eval "records[$i,job]=\$changed_result"
                            load_array["$target_node"]=$((${load_array["$target_node"]} + 1))
                        fi
                    fi
                fi
            fi
        done
    fi
    
    # Rebalance Pending aufrufen
    rebalance_pending "$run_id" "$attempt" "records" "$transport" "blocked_nodes"
    
    # Existing Jobs aktualisieren
    for (( i=0; i<all_length; i++ )); do
        eval "local status=\${records[$i,status]:-}"
        if [[ "$status" == "pending" ]]; then
            eval "local job_data=\${records[$i,job]:-}"
            local job_id_update
            job_id_update=$(echo "$job_data" | jq -r '.job_id')
            existing_jobs["$job_id_update"]="$job_data"
        fi
    done
    
    # Groups erstellen
    declare -A groups
    for (( i=0; i<all_length; i++ )); do
        local item
        item=$(echo "$all_jobs" | jq -r ".[$i]")
        local jid
        jid=$(echo "$item" | jq -r '.job_id')
        
        eval "local status=\${records[$i,status]:-}"
        eval "local released=\${records[$i,released]:-false}"
        
        if [[ "$status" != "pending" ]] && ! ([[ "$status" == "completed" || "$status" == "failed" ]] && [[ "$released" == "true" ]]); then
            eval "local node=\${records[$i,job.selected_node]:-}"
            groups["$node"]+="$jid "
        fi
    done
    
    # Reconcile Group Funktion
    reconcile_group() {
        local ids=("$@")
        local results=()
        
        for jid in "${ids[@]}"; do
            local record
            record=$(batch_executor execute_or_resume "$run_id" "$attempt" "${existing_jobs[$jid]}" "$transport")
            results+=("$jid|$record")
        done
        
        printf '%s\n' "${results[@]}"
    }
    
    # Groups verarbeiten
    if (( ${#groups[@]} > 0 )); then
        local group_results=()
        local counter=0
        
        for node in "${!groups[@]}"; do
            local id_list
            id_list=(${groups[$node]})
            local result
            result=$(reconcile_group "${id_list[@]}")
            group_results+=("$result")
            counter=$((counter + 1))
            
            if (( counter >= 6 )); then
                break
            fi
        done
        
        # Ergebnisse verarbeiten
        for result_group in "${group_results[@]}"; do
            local lines
            IFS=$'\n' read -ra lines <<< "$result_group"
            for line in "${lines[@]}"; do
                IFS='|' read -r jid record <<< "$line"
                # Record im records Array aktualisieren
                for (( k=0; k<all_length; k++ )); do
                    eval "local check_id=\${records[$k,job.job_id]:-}"
                    if [[ "$check_id" == "$jid" ]]; then
                        records["$k"]="$record"
                        break
                    fi
                done
            done
        done
    fi
    
    # Busy Set erstellen
    declare -A busy_nodes
    for blocked_node in "${blocked_nodes[@]}"; do
        busy_nodes["$blocked_node"]="true"
    done
    
    for (( i=0; i<all_length; i++ )); do
        eval "local status=\${records[$i,status]:-}"
        eval "local released=\${records[$i,released]:-false}"
        eval "local node=\${records[$i,job.selected_node]:-}"
        
        if [[ "$status" == "submitted" ]] || [[ "$status" == "unknown" ]] || ([[ "$status" == "completed" || "$status" == "failed" ]] && [[ "$released" != "true" ]]); then
            busy_nodes["$node"]="true"
        fi
    done
    
    # Candidates erstellen
    local candidates_list=()
    for (( i=0; i<all_length; i++ )); do
        eval "local status=\${records[$i,status]:-}"
        if [[ "$status" == "pending" ]]; then
            eval "local node=\${records[$i,job.selected_node]:-}"
            if [[ -z "${busy_nodes[$node]:-}" ]]; then
                busy_nodes["$node"]="true"
                local jid
                jid=$(echo "${records[$i,job]:-}" | jq -r '.job_id')
                candidates_list+=("$i|$jid")
            fi
        fi
    done
    
    # Submit Funktion
    submit_job() {
        local jid="$1"
        local record
        record=$(batch_executor execute_or_resume "$run_id" "$attempt" "${existing_jobs[$jid]}" "$transport")
        echo "$jid|$record"
    }
    
    # Candidates verarbeiten
    if (( ${#candidates_list[@]} > 0 )); then
        local submit_results=()
        local submit_counter=0
        
        for candidate_entry in "${candidates_list[@]}"; do
            IFS='|' read -r index jid <<< "$candidate_entry"
            local result
            result=$(submit_job "$jid")
            submit_results+=("$result")
            submit_counter=$((submit_counter + 1))
            
            if (( submit_counter >= 6 )); then
                break
            fi
        done
        
        # Ergebnisse verarbeiten
        for result in "${submit_results[@]}"; do
            IFS='|' read -r jid record <<< "$result"
            # Record im records Array aktualisieren
            for (( k=0; k<all_length; k++ )); do
                eval "local check_id=\${records[$k,job.job_id]:-}"
                if [[ "$check_id" == "$jid" ]]; then
                    records["$k"]="$record"
                    break
                fi
            done
        done
    fi
    
    # Final Results zurückgeben
    local final_results=()
    for (( i=0; i<all_length; i++ )); do
        final_results+=("${records[$i]}")
    done
    
    printf '%s\n' "${final_results[@]}"
}
