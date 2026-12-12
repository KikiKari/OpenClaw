#!/usr/bin/env tclsh8.6
# abstraction-provenance: {"artifact_sha256": "cdd65496519c21ede850a9edc5a81226801a8ab94fc2dd56dd4cf3bed79be94a", "source_sha256": "7e97c2943a2a98c7793d10409722083d11d54efdb0bda40c99be12efcff72f21", "target_language": "tcl"}
# model_phases.py — portiert nach tcl
# Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/model_phases.py
# Erzeugt: 2026-12-12 durch ABSTRACTIONS_MANAGER.py

# Configured translation model chains for each execution phase.

array set PHASE_MODELS {
    external {
        openrouter/deepseek/deepseek-v4.1-flash-1017
        openrouter/z-ai/glm-5.3
        openrouter/qwen/qwen3-coder-next
        openrouter/nvidia/nemotron-3-ultra-550b-a55b:free
        openai/gpt-6-luna
    }
    hybrid {
        ollama/gemma4:12b
        ollama/qwen3.5:9b
        openai/gpt-6-luna
        openrouter/nvidia/nemotron-3-ultra-550b-a55b:free
        openrouter/auto-code
    }
    local {
        ollama/mimo-v2.6:9b
        ollama/qwen3.5:9b
        ollama/gemma4:12b
        ollama/qwen3.5:4b
        ollama/gemma4:e4b
    }
}

proc models_for_phase {phase {override {}}} {
    global PHASE_MODELS
    if {![info exists PHASE_MODELS($phase)]} {
        error "unknown translation phase"
    }
    if {$override ne {}} {
        return [list $override]
    } else {
        return $PHASE_MODELS($phase)
    }
}

proc next_phase {node_state cycle_end now} {
    if {$now >= $cycle_end} {
        return {}
    }
    if {![dict exists $node_state external_finished] || ![dict get $node_state external_finished]} {
        return external
    }
    if {![dict exists $node_state hybrid_finished] || ![dict get $node_state hybrid_finished]} {
        return hybrid
    }
    return local
}

proc finish_phase {node_state phase} {
    if {$phase eq "external"} {
        dict set node_state external_finished 1
    } elseif {$phase eq "hybrid"} {
        if {![dict exists $node_state external_finished] || ![dict get $node_state external_finished]} {
            error "external phase has not finished"
        }
        dict set node_state hybrid_finished 1
    } elseif {$phase ne "local"} {
        error "unknown translation phase"
    }
}

proc can_retry_failed {entry phase {now {}}} {
    if {![dict exists $entry status] || [dict get $entry status] ne "failed"} {
        return 0
    }
    if {![dict exists $entry job] || ![dict exists [dict get $entry job] model_phase]} {
        return 0
    }
    set old [dict get [dict get $entry job] model_phase]
    if {($old eq "external" && $phase eq "hybrid") || ($old eq "hybrid" && $phase eq "local")} {
        return 1
    }
    set retryable_capacity 0
    if {[dict exists $entry failure_reason] && [dict get $entry failure_reason] eq "worker_capacity"} {
        set retryable_capacity 1
    }
    if {$old ne $phase} {
        return 0
    }
    if {$phase ne "local" && !$retryable_capacity} {
        return 0
    }
    if {![dict exists $entry failed_at]} {
        return 0
    }
    set failed_at [dict get $entry failed_at]
    if {![string is double -strict $failed_at] || [string is boolean -strict $failed_at]} {
        return 0
    }
    if {$now eq {}} {
        set now [clock seconds]
    }
    return [expr {($now - $failed_at) >= 300}]
}

proc run_gateway_cycle {state nodes local_nodes run_pass save args} {
    # Parse named arguments
    set defaults {
        clock clock_seconds
        sleep clock_nanosleep
        duration [expr {6 * 60 * 60}]
        pending_collection auftraege
        priority {}
    }
    array set options $defaults
    array set options $args

    if {$options(duration) <= 0} {
        error "cycle duration must be positive"
    }

    set now [$options(clock)]
    set cycle [dict get $state modellzyklus {}]
    if {![dict exists $cycle start] || $now >= [dict get $cycle ende 0]} {
        set cycle [dict create \
            start $now \
            ende [expr {$now + $options(duration)}] \
            nodes [lsort -unique $nodes] \
            status [dict create]]
        if {$options(priority) ne {}} {
            dict lappend cycle prioritaet $options(priority)
        }
        dict set state modellzyklus $cycle
        $save $state
    }

    array set totals {erzeugt 0 uebersprungen 0 verworfen 0 dateien 0}
    set unassigned 0

    proc add {result} {
        global totals unassigned
        foreach key {erzeugt uebersprungen verworfen dateien} {
            if {[dict exists $result $key]} {
                incr totals($key) [dict get $result $key]
            }
        }
        if {[dict exists $result nicht_zugeordnet]} {
            incr unassigned [dict get $result nicht_zugeordnet]
        }
    }

    proc finish {} {
        global state pending_collection cycle totals unassigned
        set unresolved 0
        set pending_dict [dict get $state $pending_collection {}]
        foreach {key entry} $pending_dict {
            if {![dict exists $entry status] || ![dict exists $entry job]} {
                continue
            }
            set job [dict get $entry job]
            if {[dict get $job model_cycle] ne [dict get $cycle start]} {
                continue
            }
            if {[dict get $entry status] ne "completed" || ![dict exists $entry accepted] || ![dict get $entry accepted]} {
                incr unresolved
            }
        }

        set unfinished_nodes 0
        foreach node [dict get $cycle nodes] {
            set node_status [dict get $cycle status $node {}]
            set ext_fin [dict exists $node_status external_finished]
            set hyb_fin [dict exists $node_status hybrid_finished]
            if {!($ext_fin && [dict get $node_status external_finished]) || !($hyb_fin && [dict get $node_status hybrid_finished])} {
                incr unfinished_nodes
            }
        }

        dict set totals verworfen [expr {$unassigned + $unresolved + $unfinished_nodes}]
        return [array get totals]
    }

    while {[$options(clock)] < [dict get $cycle ende]} {
        foreach phase {external hybrid} {
            foreach node [dict get $cycle nodes] {
                if {[$options(clock)] >= [dict get $cycle ende]} {
                    return [finish]
                }
                set node_state [dict get $cycle status $node {}]
                if {[dict exists $node_state ${phase}_finished] && [dict get $node_state ${phase}_finished]} {
                    continue
                }
                if {$phase eq "hybrid" && (!([dict exists $node_state external_finished]) || ![dict get $node_state external_finished])} {
                    continue
                }
                set result [$run_pass $node $phase [dict get $cycle ende]]
                add $result
                if {[dict exists $result zeitfenster_abgelaufen] && [dict get $result zeitfenster_abgelaufen]} {
                    return [finish]
                }
                if {![dict exists $result node_nicht_verfuegbar] && [dict exists $result gestartet] && [dict get $result gestartet] > 0} {
                    finish_phase $node_state $phase
                    $save $state
                }
            }
        }

        set progress 0
        set failed 0
        foreach node [dict get $cycle nodes] {
            if {[$options(clock)] >= [dict get $cycle ende]} {
                break
            }
            if {[lsearch -exact $local_nodes $node] < 0} {
                continue
            }
            set node_state [dict get $cycle status $node {}]
            if {!([dict exists $node_state hybrid_finished] && [dict get $node_state hybrid_finished])} {
                continue
            }
            set result [$run_pass $node local [dict get $cycle ende]]
            add $result
            if {[dict exists $result erzeugt]} {
                incr progress [dict get $result erzeugt]
            }
            if {[dict exists $result verworfen] && [dict get $result verworfen] > 0} {
                set failed 1
            }
            if {[dict exists $result node_nicht_verfuegbar] && [dict get $result node_nicht_verfuegbar]} {
                set failed 1
            }
            if {[dict exists $result zeitfenster_abgelaufen] && [dict get $result zeitfenster_abgelaufen]} {
                return [finish]
            }
        }

        if {$progress == 0} {
            set pending 0
            set pending_dict [dict get $state $options(pending_collection) {}]
            foreach {key entry} $pending_dict {
                if {![dict exists $entry status] || ![dict exists $entry job]} {
                    continue
                }
                set job [dict get $entry job]
                if {![dict exists $job model_phase]} {
                    continue
                }
                set phase [dict get $job model_phase]
                if {$phase ni {external hybrid local}} {
                    continue
                }
                if {![dict exists $entry failed_at]} {
                    continue
                }
                set failed_at [dict get $entry failed_at]
                if {![string is double -strict $failed_at] || [string is boolean -strict $failed_at]} {
                    continue
                }
                if {$failed_at < [dict get $cycle start]} {
                    continue
                }
                set pending 1
                break
            }

            if {!$failed && !$pending} {
                break
            }
            set remaining [expr {[dict get $cycle ende] - [$options(clock)]}]
            if {$remaining <= 0} {
                break
            }
            set sleep_time [expr {min(300, $remaining)}]
            $options(sleep) [expr {$sleep_time * 1000000000}]
        }
    }

    return [finish]
}

# Helper for clock_seconds and clock_nanosleep
proc clock_seconds {} {
    return [clock seconds]
}

proc clock_nanosleep {ns} {
    after [expr {$ns / 1000000}]
}
