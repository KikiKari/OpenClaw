#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "1d7226bbc3b527ea499bf461ada70480c56ff2e941649249f13fdb68e8d85772", "source_sha256": "5bf001ff6b0527b1a03b42a9ae02210c2ace62c9ee2fe6a52ff79da926cb43ba", "target_language": "tcl"}
# model_phases.py — portiert nach tcl
# Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/model_phases.py
# Erzeugt: 2026-11-30 durch ABSTRACTIONS_MANAGER.py

# Configured translation model chains for each execution phase.

# Define PHASE_MODELS as an array of lists
array set PHASE_MODELS {
    external {openai/gpt-6.1-terra openrouter/qwen/qwen3-coder openrouter/deepseek/deepseek-v3 openrouter/qwen/qwen3-235b-a22b-2507 openai/gpt-5.6-terra openrouter/meta-llama/llama-4-maverick openai/gpt-5.4-mini openai/gpt-5.6-luna openai/gpt-5.6-sol openrouter/auto}
    hybrid {openrouter/qwen/qwen3-235b-a22b-2507 openrouter/qwen/qwen3-coder openrouter/deepseek/deepseek-v3 openai/gpt-6.1-terra openai/gpt-5.6-terra ollama/deepcoder:14b-preview-q4_K_M ollama/gemma4:12b ollama/ministral-3:14b ollama/deepseek-r1:8b ollama/ministral-3:8b ollama/nemotron-3-nano:4b openrouter/auto}
    local {ollama/deepcoder:14b-preview-q4_K_M ollama/gemma4:12b ollama/ministral-3:14b ollama/deepseek-r1:8b ollama/ministral-3:8b ollama/qwen3:8b ollama/nemotron-3-nano:4b ollama/gemma4:e4b ollama/llama3.2:3b}
}

proc models_for_phase {phase {override ""}} {
    global PHASE_MODELS
    if {![info exists PHASE_MODELS($phase)]} {
        error "unknown translation phase"
    }
    if {$override ne ""} {
        return [list $override]
    } else {
        return $PHASE_MODELS($phase)
    }
}

proc next_phase {node_state cycle_end now} {
    # Return the next eligible phase for a node within a single cycle.
    #
    # The caller persists node_state and only records a phase after its pass has
    # finished. Unknown in-flight attempts are reconciled by the transport, not
    # by this scheduler.
    if {$now >= $cycle_end} {
        return ""
    }
    if {![dict exists $node_state external_finished] || ![dict get $node_state external_finished]} {
        return "external"
    }
    if {![dict exists $node_state hybrid_finished] || ![dict get $node_state hybrid_finished]} {
        return "hybrid"
    }
    return "local"
}

proc finish_phase {node_state_var phase} {
    upvar $node_state_var node_state
    # Mark an external or hybrid pass complete, including terminal failure.
    if {$phase eq "external"} {
        dict set node_state external_finished true
    } elseif {$phase eq "hybrid"} {
        if {![dict exists $node_state external_finished] || ![dict get $node_state external_finished]} {
            error "external phase has not finished"
        }
        dict set node_state hybrid_finished true
    } elseif {$phase ne "local"} {
        error "unknown translation phase"
    }
}

proc can_retry_failed {entry phase {now ""}} {
    if {$now eq ""} {
        set now [clock seconds]
    }
    if {[catch {dict get $entry status} status] || $status ne "failed"} {
        return false
    }
    if {[catch {dict get $entry job} job]} {
        return false
    }
    if {[catch {dict get $job model_phase} old]} {
        return false
    }
    if {($old eq "external" && $phase eq "hybrid") || ($old eq "hybrid" && $phase eq "local")} {
        return true
    }
    set failed_at [dict get $entry failed_at]
    # Capacity rejection occurs before worker execution; retry after cooldown.
    set retryable_capacity [expr {[dict get $entry failure_reason] eq "worker_capacity"}]
    return [expr {$old eq $phase && ($phase eq "local" || $retryable_capacity) && 
                  [string is double $failed_at] && $now - $failed_at >= 300}]
}

proc run_gateway_cycle {state_var nodes local_nodes run_pass save 
                        {clock_cmd "clock seconds"} {sleep_cmd "after"} {duration [expr {6*60*60}]} 
                        {pending_collection "auftraege"} {priority ""}} {
    upvar $state_var state
    
    # Run resumable per-node passes, then local passes within the cycle.
    #
    # A pass callback returns counters plus optional ``node_nicht_verfuegbar``
    # and ``zeitfenster_abgelaufen`` flags. Completed translations and attempt
    # identities remain owned by the manager/transport, not this scheduler.
    
    if {$duration <= 0} {
        error "cycle duration must be positive"
    }
    set now [$clock_cmd]
    set cycle [dict get $state modellzyklus]
    if {[catch {dict get $cycle ende} cycle_end] || $now >= $cycle_end} {
        set cycle [dict create start $now ende [expr {$now + $duration}] nodes [lsort -unique $nodes] status [dict create]]
        if {$priority ne ""} {
            dict set cycle prioritaet $priority
        }
        dict set state modellzyklus $cycle
        $save $state
    }
    
    array set totals {erzeugt 0 uebersprungen 0 verworfen 0 dateien 0}
    set unassigned 0
    
    proc add_result {result} {
        variable totals
        variable unassigned
        foreach key [array names totals] {
            if {[dict exists $result $key]} {
                incr totals($key) [dict get $result $key]
            }
        }
        if {[dict exists $result nicht_zugeordnet]} {
            incr unassigned [dict get $result nicht_zugeordnet]
        }
    }
    
    proc finish_cycle {} {
        variable state
        variable totals
        variable unassigned
        variable cycle
        variable pending_collection
        
        set unresolved 0
        dict for {key entry} [dict get $state $pending_collection] {
            if {![dict exists $entry job]} continue
            set job [dict get $entry job]
            if {[dict get $job model_cycle] != [dict get $cycle start]} continue
            if {[dict get $entry status] != "completed" || ![dict get $entry accepted]} {
                incr unresolved
            }
        }
        
        set unfinished_nodes 0
        foreach node [dict get $cycle nodes] {
            set node_status [dict get $cycle status $node]
            set finished_external [dict get $node_status external_finished]
            set finished_hybrid [dict get $node_status hybrid_finished]
            if {!$finished_external || !$finished_hybrid} {
                incr unfinished_nodes
            }
        }
        
        set totals(verworfen) [expr {$unassigned + $unresolved + $unfinished_nodes}]
        return [array get totals]
    }
    
    while {[$clock_cmd] < [dict get $cycle ende]} {
        foreach phase {external hybrid} {
            foreach node [dict get $cycle nodes] {
                if {[$clock_cmd] >= [dict get $cycle ende]} {
                    return [finish_cycle]
                }
                if {![dict exists $cycle status $node]} {
                    dict set cycle status $node [dict create]
                }
                set node_state [dict get $cycle status $node]
                set phase_finished_key "${phase}_finished"
                if {[dict exists $node_state $phase_finished_key] && [dict get $node_state $phase_finished_key]} {
                    continue
                }
                if {$phase eq "hybrid" && (![dict exists $node_state external_finished] || ![dict get $node_state external_finished])} {
                    continue
                }
                
                set result [$run_pass $node $phase [dict get $cycle ende]]
                add_result $result
                
                if {[dict get $result zeitfenster_abgelaufen]} {
                    return [finish_cycle]
                }
                if {(![dict exists $result node_nicht_verfuegbar] || ![dict get $result node_nicht_verfuegbar]) && 
                    ([dict exists $result gestartet] && [dict get $result gestartet] > 0)} {
                    finish_phase node_state $phase
                    dict set cycle status $node $node_state
                    $save $state
                }
            }
        }
        
        set progress 0
        set failed false
        
        foreach node [dict get $cycle nodes] {
            if {[$clock_cmd] >= [dict get $cycle ende]} {
                break
            }
            if {$node ni $local_nodes} continue
            set node_status [dict get $cycle status $node]
            if {![dict exists $node_status hybrid_finished] || ![dict get $node_status hybrid_finished]} {
                continue
            }
            
            set result [$run_pass $node local [dict get $cycle ende]]
            add_result $result
            
            incr progress [dict get $result erzeugt]
            set failed [expr {$failed || ([dict exists $result verworfen] && [dict get $result verworfen]) || 
                             ([dict exists $result node_nicht_verfuegbar] && [dict get $result node_nicht_verfuegbar])}]
            
            if {[dict get $result zeitfenster_abgelaufen]} {
                return [finish_cycle]
            }
        }
        
        if {$progress == 0} {
            set pending false
            dict for {key entry} [dict get $state $pending_collection] {
                if {[dict get $entry status] eq "failed" && [dict exists $entry job]} {
                    set job [dict get $entry job]
                    if {[dict get $job model_phase] in {external hybrid local} && 
                        [dict exists $entry failed_at] && 
                        [dict get $entry failed_at] >= [dict get $cycle start]} {
                        set pending true
                        break
                    }
                }
            }
            
            # A missing node is retained as unfinished, but must not hold the
            # manager lock for hours when no runnable work remains.
            if {!($failed || $pending)} {
                break
            }
            set remaining [expr {[dict get $cycle ende] - [$clock_cmd]}]
            if {$remaining <= 0} {
                break
            }
            $sleep_cmd [expr {min(300, $remaining) * 1000}]
        }
    }
    return [finish_cycle]
}
