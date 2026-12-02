#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "2c8383e70082ad8e989211809d8cd623edcecd17972d46b1e81df7214f443baa", "source_sha256": "e586d4db5d99e8557c494f921bc7b731de30fced80a0edf945027fc98bc1cea0", "target_language": "tcl"}
# batch_executor.py — portiert nach tcl
# Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_executor.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# Execute and resume one persisted translation attempt over the Gateway.

package require sha256
package require sqlite3

source batch_state.tcl
source dependabot_monitor.tcl
source github_actions_inbox.tcl

proc release_terminal {run_id run_attempt record transport} {
    # Release only after saving the outcome; retry cleanup without resubmitting.
    dict with record {}
    if {![info exists status] || $status ni {"completed" "failed"} || [info exists released] && $released} {
        return $record
    }
    
    set job $job
    if {[catch {
        set response [$transport _request $job(selected_node) [dict create \
            operation release \
            job_id $job(job_id) \
            attempt_id $job(attempt_id)] $job(selected_device_id)]
    }]} {
        return $record
    }
    
    if {[dict get $response status] eq "released" &&
        [dict get $response job_id] eq $job(job_id) &&
        [dict get $response attempt_id] eq $job(attempt_id) &&
        [dict get $response selected_node] eq $job(selected_node) &&
        [dict get $response target_language] eq $job(target_language)]} {
        batch_state::record_release $run_id $run_attempt $job(job_id) $job(attempt_id)
        return [batch_state::get_job $run_id $run_attempt $job(job_id)]
    }
    return $record
}

proc execute_or_resume {run_id run_attempt job transport} {
    # Submit once; after an uncertain result query the same node and attempt.
    #
    # A caller must first fetch the commit-pinned source, apply secret/content and
    # CSS checks, and choose a connected node with the required storage reserve.
    # The result is stored on the gateway; publishing it remains the caller's job.
    
    set required {job_id attempt_id selected_node selected_device_id target_language source_text source_sha256}
    foreach k $required {
        if {![dict exists $job $k] || ![string length [dict get $job $k]]} {
            error "incomplete translation job"
        }
    }
    
    set target_language [dict get $job target_language]
    if {$target_language ni $github_actions_inbox::LANGUAGES} {
        error "unsupported target language"
    }
    
    if {[dict exists $job source_contract_version] && [dict get $job source_contract_version] == 2} {
        source_contract::verify $job
    } else {
        set source_text [dict get $job source_text]
        set computed_hash [sha256::sha256 -hex $source_text]
        set expected_hash [dict get $job source_sha256]
        if {$computed_hash ne $expected_hash} {
            error "source hash mismatch"
        }
    }
    
    batch_state::register_job $run_id $run_attempt $job
    set claimed [batch_state::claim_job $run_id $run_attempt [dict get $job job_id]]
    set current [batch_state::get_job $run_id $run_attempt [dict get $job job_id]]
    
    if {[dict get $current status] in {"completed" "failed"}} {
        return [release_terminal $run_id $run_attempt $current $transport]
    }
    
    set original [dict get $current job]
    if {$claimed ne ""} {
        set operation [dict create operation execute job $original]
    } else {
        set operation [dict create operation status job_id $original(job_id) attempt_id $original(attempt_id)]
    }
    
    if {[catch {
        set response [$transport _request $original(selected_node) $operation $original(selected_device_id)]
    } msg]} {
        # The execute request may already have reached the node. Never resend.
        if {[dict get $current status] ne "unknown"} {
            batch_state::record_outcome $run_id $run_attempt [dict get $job job_id] $original(attempt_id) "unknown"
        }
        return [batch_state::get_job $run_id $run_attempt [dict get $job job_id]]
    }
    
    if {![dict size $response] || 
        [dict get $response job_id] ne $original(job_id) ||
        [dict get $response attempt_id] ne $original(attempt_id) ||
        [dict get $response selected_node] ne $original(selected_node) ||
        [dict get $response target_language] ne $original(target_language)} {
        if {[dict get $current status] ne "unknown"} {
            batch_state::record_outcome $run_id $run_attempt [dict get $job job_id] $original(attempt_id) "unknown"
        }
        return [batch_state::get_job $run_id $run_attempt [dict get $job job_id]]
    }
    
    if {[dict exists $response status] && [dict get $response status] in {"completed" "failed"} &&
        (![dict exists $response reason] || ![string match "source_correction_*" [dict get $response reason]])} {
        set contract ""
        if {[dict exists $response diagnostic_contract]} {
            set contract [dict get $response diagnostic_contract]
        }
        
        if {$contract ne "provider-errors-v2"} {
            set state ""
            if {[string length $contract] && [string is string $contract]} {
                set state "worker_installed_diagnostics_mismatch"
            } elseif {$contract eq ""} {
                set state "worker_loaded_diagnostics_unverified"
            }
            
            if {$state ne ""} {
                if {[catch {
                    dependabot_monitor::health "gateway_worker_diagnostics" "$run_id/$run_attempt/[dict get $job job_id]" $state
                }]} {
                    # Ignore errors
                }
            }
        }
    }
    
    if {[dict exists $response status] && [dict get $response status] eq "completed"} {
        batch_state::record_outcome $run_id $run_attempt [dict get $job job_id] $original(attempt_id) "completed" [dict get $response response]
    } elseif {[dict exists $response status] && [dict get $response status] in {"failed" "unknown"}} {
        set allowed {provider_multiple_failures provider_billing provider_authentication provider_permission provider_rate_limit \
                     provider_invalid_request provider_model_unavailable provider_server_error \
                     provider_timeout provider_transport provider_invalid_response provider_http_error \
                     provider_response_too_large provider_invalid_json provider_missing_fields provider_incomplete_finish provider_empty_content \
                     worker_failed worker_input_or_system worker_invalid_response worker_spawn_error \
                     worker_response_too_large worker_exit_nonzero worker_invalid_job worker_node_mismatch \
                     worker_credential_missing worker_invalid_settings provider_usage_limit \
                     worker_installed_diagnostics_mismatch worker_loaded_diagnostics_unverified \
                     source_correction_unsupported source_correction_source_hash_mismatch \
                     source_correction_corrected_hash_mismatch source_correction_rejected}
        
        set reason "worker_unclassified"
        if {[dict exists $response reason] && [dict get $response reason] in $allowed} {
            set reason [dict get $response reason]
        }
        
        if {[catch {
            dependabot_monitor::health "gateway_worker" "$run_id/$run_attempt/[dict get $job job_id]" $reason
        }]} {
            # Ignore errors
        }
        
        batch_state::record_outcome $run_id $run_attempt [dict get $job job_id] $original(attempt_id) [dict get $response status]
    }
    
    set current [batch_state::get_job $run_id $run_attempt [dict get $job job_id]]
    return [release_terminal $run_id $run_attempt $current $transport]
}
