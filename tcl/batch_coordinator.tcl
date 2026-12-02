#!/usr/bin/env tclsh8.6
# abstraction-provenance: {"artifact_sha256": "e39f52ada4d8eade3cb69b337a031bb207bfac13ef9985f8456edaa458d88d78", "source_sha256": "79356158ccf6e0f9bc0fda16f3eb6c8afe02a622c9507ad9bd0c510d26852c99", "target_language": "tcl"}
# batch_coordinator.py — portiert nach tcl
# Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_coordinator.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# Resume a validated Actions batch without changing node identity on retry.

package require Thread
package require sqlite3

namespace eval batch_coordinator {
    variable last_rebalance
    array set last_rebalance {}

    proc rebalance_pending {run_id attempt records transport blocked} {
        # Balance only unclaimed work across freshly verified devices and reserves.
        set now [clock seconds]
        set key "$run_id,$attempt"
        global batch_coordinator::last_rebalance
        if {[info exists last_rebalance($key)] && ($now - $last_rebalance($key)) < 60} {
            return
        }
        set last_rebalance($key) $now
        
        set pending {}
        foreach record [dict values $records] {
            if {[dict get $record status] eq "pending"} {
                lappend pending $record
            }
        }
        if {[llength $pending] == 0} {
            return
        }
        
        if {[catch {
            set availability [$transport available]
            set node_ids [dict get $availability node_ids]
            set manager [batch_preparer::load_manager]
            set free [$manager node_speicherstatus]
            
            set supported {}
            foreach n {node1 node2 node3 node4 node5 node6} {
                if {$n in $blocked} continue
                if {![dict exists $availability $n] || [dict get $availability $n] ne "true"} continue
                if {![dict exists $node_ids $n] || ![string length [dict get $node_ids $n]]} continue
                if {![$manager node_hat_reserve $n [dict get $node_ids $n] $free]} continue
                lappend supported $n
            }
            
            if {[llength $supported] == 0} {
                dependabot_monitor::health gateway_batch "$run_id/$attempt" node_pending_no_eligible_target
                return
            }
            
            set counts {}
            foreach node $supported {
                set count 0
                foreach record [dict values $records] {
                    set job [dict get $record job]
                    if {[dict exists $job selected_node] && [dict get $job selected_node] eq $node} {
                        incr count
                    }
                }
                dict set counts $node $count
            }
            
            set source_counts {}
            foreach record [dict values $records] {
                set job [dict get $record job]
                if {[dict exists $job source_sha256]} {
                    set sha [dict get $job source_sha256]
                    if {[dict exists $source_counts $sha]} {
                        dict set source_counts $sha [expr {[dict get $source_counts $sha] + 1}]
                    } else {
                        dict set source_counts $sha 1
                    }
                }
            }
            
            foreach record $pending {
                set job [dict get $record job]
                set old ""
                if {[dict exists $job selected_node]} {
                    set old [dict get $job selected_node]
                }
                set text ""
                if {[dict exists $job source_text]} {
                    set text [dict get $job source_text]
                }
                if {![string length $text]} continue
                
                set sha ""
                if {[dict exists $job source_sha256]} {
                    set sha [dict get $job source_sha256]
                }
                set weight [expr {[string length $text] * [dict get $source_counts $sha]}]
                
                set choices {node1 node2 node3 node4 node5 node6}
                set eligible {}
                foreach node $choices {
                    if {$node ni $supported} continue
                    if {[dict exists $job source_contract_version] && [dict get $job source_contract_version] == 2 && $node ni {node2 node3 node4 node6}} continue
                    lappend eligible $node
                }
                if {[llength $eligible] == 0} continue
                
                set target [lindex $eligible 0]
                set min_count [dict get $counts [lindex $eligible 0]]
                foreach node [lrange $eligible 1 end] {
                    set count [dict get $counts $node]
                    if {$count < $min_count} {
                        set target $node
                        set min_count $count
                    }
                }
                
                set current_valid 0
                if {$old in $eligible && [dict exists $job selected_device_id] && [dict get $job selected_device_id] eq [dict get $node_ids $old]} {
                    set current_valid 1
                }
                
                if {$current_valid && ($target eq $old || [dict get $counts $old] <= [dict get $counts $target] + 1)} continue
                
                set moved [batch_state::reassign_pending $run_id $attempt [dict get $job job_id] $target [dict get $node_ids $target]]
                if {$moved ne ""} {
                    if {[dict exists $counts $old]} {
                        dict set counts $old [expr {[dict get $counts $old] - 1}]
                    }
                    dict set counts $target [expr {[dict get $counts $target] + 1}]
                    dict set record job $moved
                }
            }
        } msg]} {
            dependabot_monitor::health gateway_batch "$run_id/$attempt" node_pending_rebalance_unavailable
            return  # Preserve persisted work; retry after the next verified status.
        }
    }

    proc process {manifest token transport} {
        # Prepare each new job once and reconcile all attempts using durable state.
        #
        # The caller supplies a previously authenticated request and must deliver
        # persisted results to its runner. This function does not publish results.
        
        github_actions_inbox::validate_jobs [dict get $manifest jobs] [dict get $manifest count]
        batch_state::register_batch $manifest
        set run_id [dict get $manifest run_id]
        set attempt [dict get $manifest run_attempt]
        
        set existing {}
        set new_items {}
        
        foreach item [dict get $manifest jobs] {
            set record [batch_state::get_job $run_id $attempt [dict get $item job_id]]
            if {$record eq ""} {
                lappend new_items $item
            } else {
                set original [dict get $record job]
                set excluded_reason ""
                if {[dict exists $original excluded_reason]} {
                    set excluded_reason [dict get $original excluded_reason]
                }
                if {$excluded_reason in {"source_contains_credentials" "source_too_large" "source_invalid_utf8" "source_target_ineligible" "source_empty"}} {
                    dependabot_monitor::health gateway_worker "$run_id/$attempt/[dict get $item job_id]" $excluded_reason
                }
                
                set mismatch 0
                foreach key {source_sha256 source_language target_language} {
                    if {[dict get $original $key] ne [dict get $item $key]} {
                        set mismatch 1
                        break
                    }
                }
                if {$mismatch} {
                    error "persisted job does not match request"
                }
                dict set existing [dict get $item job_id] $original
            }
        }
        
        if {[llength $new_items] > 0} {
            set new_manifest [dict replace $manifest jobs $new_items]
            foreach job [batch_preparer::prepare $new_manifest $token $transport] {
                set excluded_reason ""
                if {[dict exists $job excluded_reason]} {
                    set excluded_reason [dict get $job excluded_reason]
                }
                if {$excluded_reason in {"source_contains_credentials" "source_too_large" "source_invalid_utf8" "source_target_ineligible" "source_empty"}} {
                    batch_state::register_excluded $run_id $attempt $job
                    dependabot_monitor::health gateway_worker "$run_id/$attempt/[dict get $job job_id]" $excluded_reason
                } else {
                    batch_state::register_job $run_id $attempt $job
                }
                dict set existing [dict get $job job_id] $job
            }
        }
        
        # A node has limited concurrent slots shared with the ordinary manager.
        # Reconcile existing submissions first; keep one batch attempt per node
        # active at a time so a large manifest does not overwhelm it.
        set records {}
        foreach item [dict get $manifest jobs] {
            set jid [dict get $item job_id]
            dict set records $jid [batch_state::get_job $run_id $attempt $jid]
        }
        
        # A definite provider failure blocks only that node for this run. Reassign
        # exclusively never-claimed jobs to other device-bound nodes with reserve.
        set db [observation_queue::connect]
        dependabot_monitor::init $db
        set failures [$db eval {SELECT scope,state,updated_at FROM provider_health WHERE provider='gateway_worker' AND scope LIKE $pattern} "" -bind {pattern "$run_id/$attempt/%"}]
        set credit [$db eval {SELECT state,updated_at FROM provider_health WHERE provider='gateway_provider_credit' AND scope='openrouter-gateway'}]
        $db close
        
        set blocked {}
        set billing_latest {}
        foreach row $failures {
            foreach {scope reason updated_at} $row break
            set jid [lindex [split $scope /] end]
            if {![dict exists $records $jid] || [dict get [dict get $records $jid] status] ne "failed"} continue
            set node [dict get [dict get [dict get $records $jid] job] selected_node]
            if {$reason in {"provider_authentication" "provider_permission"}} {
                lappend blocked $node
            } elseif {$reason eq "provider_billing"} {
                    if {![dict exists $billing_latest $node] || $updated_at > [dict get $billing_latest $node]} {
                        dict set billing_latest $node $updated_at
                    }
                }
        }
        
        set now [clock seconds]
        set credit_fresh 0
        if {[llength $credit] > 0 && [lindex $credit 0] eq "ok" && [lindex $credit 1] >= 0 && ($now - [lindex $credit 1]) <= 900} {
            set credit_fresh 1
        }
        
        set recovering {}
        foreach {node stamp} [array get billing_latest] {
            if {$credit_fresh && [lindex $credit 1] > $stamp && $node ni $blocked} {
                lappend recovering $node
            }
        }
        
        set temp_blocked {}
        foreach node [array names billing_latest] {
            if {$node ni $recovering} {
                lappend temp_blocked $node
            }
        }
        set blocked [concat $blocked $temp_blocked]
        
        if {[llength $recovering] > 0} {
            # Gateway credit does not prove a node's credentials share that account.
            # Allow at most one unclaimed job per live, capacity-checked node; a new
            # billing failure blocks that node until a newer positive credit check.
            if {[catch {
                set recovery_availability [$transport available]
                set recovery_ids [dict get $recovery_availability node_ids]
                set manager [batch_preparer::load_manager]
                set recovery_space [$manager node_speicherstatus]
                
                foreach node $recovering {
                    set device ""
                    if {[dict exists $recovery_ids $node]} {
                        set device [dict get $recovery_ids $node]
                    }
                    
                    set valid 1
                    if {![dict exists $recovery_availability $node] || [dict get $recovery_availability $node] ne "true"} {
                        set valid 0
                    }
                    if {![string length $device]} {
                        set valid 0
                    }
                    
                    set found_pending 0
                    foreach record [dict values $records] {
                        if {[dict get $record status] eq "pending" && [dict get [dict get $record job] selected_node] eq $node} {
                            set selected_device_id ""
                            if {[dict exists [dict get $record job] selected_device_id]} {
                                set selected_device_id [dict get [dict get $record job] selected_device_id]
                            }
                            if {$selected_device_id ne $device} {
                                set found_pending 1
                                break
                            }
                        }
                    }
                    if {$found_pending} {
                        set valid 0
                    }
                    
                    if {![$manager node_hat_reserve $node $device $recovery_space]} {
                        set valid 0
                    }
                    
                    if {!$valid} {
                        lappend blocked $node
                    }
                }
            } msg]} {
                set blocked [concat $blocked $recovering]
            }
        }
        
        if {[llength $blocked] > 0} {
            if {[catch {
                set availability [$transport available]
                set node_ids [dict get $availability node_ids]
                set manager [batch_preparer::load_manager]
                set free [$manager node_speicherstatus]
                
                set candidates {}
                foreach n {node1 node2 node3 node4 node5 node6} {
                    if {$n in $blocked} continue
                    if {![dict exists $availability $n] || [dict get $availability $n] ne "true"} continue
                    if {![dict exists $node_ids $n] || ![string length [dict get $node_ids $n]]} continue
                    if {![$manager node_hat_reserve $n [dict get $node_ids $n] $free]} continue
                    lappend candidates $n
                }
                
                set load {}
                foreach node $candidates {
                    set count 0
                    foreach record [dict values $records] {
                        if {[dict get $record status] eq "pending" && [dict get [dict get $record job] selected_node] eq $node} {
                            incr count
                        }
                    }
                    dict set load $node $count
                }
                
                set has_pending_blocked 0
                foreach record [dict values $records] {
                    if {[dict get $record status] eq "pending" && [dict get [dict get $record job] selected_node] in $blocked} {
                        set has_pending_blocked 1
                        break
                    }
                }
                if {[llength $candidates] == 0 && $has_pending_blocked} {
                    dependabot_monitor::health gateway_batch "$run_id/$attempt" node_pending_no_eligible_target
                }
                
                foreach item [dict get $manifest jobs] {
                    set jid [dict get $item job_id]
                    set record [dict get $records $jid]
                    if {[dict get $record status] ne "pending" || [dict get [dict get $record job] selected_node] ni $blocked} continue
                    
                    set supported {}
                    foreach node $candidates {
                        set job [dict get $record job]
                        if {![dict exists $job source_contract_version] || [dict get $job source_contract_version] != 2 || $node in {node2 node3 node4 node6}} {
                            lappend supported $node
                        }
                    }
                    if {[llength $supported] == 0} continue
                    
                    set node [lindex $supported 0]
                    set min_load [dict get $load $node]
                    foreach n [lrange $supported 1 end] {
                        set n_load [dict get $load $n]
                        if {$n_load < $min_load} {
                            set node $n
                            set min_load $n_load
                        }
                    }
                    
                    set changed [batch_state::reassign_pending $run_id $attempt $jid $node [dict get $node_ids $node]]
                    if {$changed ne ""} {
                        dict set existing $jid $changed
                        dict set records $jid [dict merge $record [list job $changed]]
                        dict set load $node [expr {[dict get $load $node] + 1}]
                    }
                }
            } msg]} {
                # Keep blocked pending jobs and retry after the next health check.
            }
        }
        
        rebalance_pending $run_id $attempt $records $transport $blocked
        
        foreach {jid record} [array get records] {
            if {[dict get $record status] eq "pending"} {
                dict set existing $jid [dict get $record job]
            }
        }
        
        # Reconcile separate nodes concurrently, while preserving per-node ordering.
        set groups {}
        foreach item [dict get $manifest jobs] {
            set jid [dict get $item job_id]
            set record [dict get $records $jid]
            if {[dict get $record status] ne "pending" && !([dict get $record status] in {"completed" "failed"} && ![dict get $record released])} {
                set node [dict get [dict get $record job] selected_node]
                if {![dict exists $groups $node]} {
                    dict set groups $node {}
                }
                dict lappend groups $node $jid
            }
        }
        
        proc reconcile_group {ids run_id attempt existing transport} {
            set result {}
            foreach jid $ids {
                lappend result [list $jid [batch_executor::execute_or_resume $run_id $attempt [dict get $existing $jid] $transport]]
            }
            return $result
        }
        
        if {[dict size $groups] > 0} {
            set pool [tpool::create -maxworkers [expr {min(6, [dict size $groups])}]]
            set futures {}
            foreach node [dict keys $groups] {
                set ids [dict get $groups $node]
                set future [tpool::post $pool [list batch_coordinator::reconcile_group $ids $run_id $attempt $existing $transport]]
                lappend futures $future
            }
            foreach future $futures {
                set group [tpool::wait $pool $future]
                foreach pair $group {
                    foreach {jid record} $pair break
                    dict set records $jid $record
                }
            }
            tpool::release $pool
        }
        
        set busy {}
        foreach record [dict values $records] {
            set status [dict get $record status]
            if {$status in {"submitted" "unknown"} || ($status in {"completed" "failed"} && ![dict get $record released])} {
                set node [dict get [dict get $record job] selected_node]
                lappend busy $node
            }
        }
        set busy [concat $busy $blocked]
        
        # Claim at most one pending job per free node, then submit nodes in parallel.
        set candidates {}
        foreach item [dict get $manifest jobs] {
            set jid [dict get $item job_id]
            set record [dict get $records $jid]
            if {[dict get $record status] ne "pending"} {
                continue
            }
            set node [dict get [dict get $record job] selected_node]
            if {$node in $busy} {
                continue
            }
            lappend busy $node
            lappend candidates $jid
        }
        
        proc submit {jid run_id attempt existing transport} {
            return [list $jid [batch_executor::execute_or_resume $run_id $attempt [dict get $existing $jid] $transport]]
        }
        
        if {[llength $candidates] > 0} {
            set pool [tpool::create -maxworkers [expr {min(6, [llength $candidates])}]]
            set futures {}
            foreach jid $candidates {
                set future [tpool::post $pool [list batch_coordinator::submit $jid $run_id $attempt $existing $transport]]
                lappend futures $future
            }
            foreach future $futures {
                foreach {jid record} [tpool::wait $pool $future] break
                dict set records $jid $record
            }
            tpool::release $pool
        }
        
        set result {}
        foreach item [dict get $manifest jobs] {
            lappend result [dict get $records [dict get $item job_id]]
        }
        return $result
    }
}

# Import required modules
source batch_executor.tcl
source batch_preparer.tcl
source batch_state.tcl
source dependabot_monitor.tcl
source observation_queue.tcl
source github_actions_inbox.tcl
