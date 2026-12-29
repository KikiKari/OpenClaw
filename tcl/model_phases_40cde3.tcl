#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "b75191981536766fae0703ad804c73e52b4ea90f68d72d20256b78f65c5b9c68", "source_sha256": "40cde3c3a7763544b296ef10a0cfe4d0183d3e7346b66c01eaaeb8f52ebfdf2a", "target_language": "tcl"}
# model_phases.py — portiert nach tcl
# Quelle: python, workspace@local:skills/script-abstractions-manager/scripts/model_phases.py
# Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

namespace eval ::model_phases {
    variable PHASE_MODELS [dict create \
        external {
            openrouter/deepseek/deepseek-v4.1-flash-1017
            openrouter/z-ai/glm-5.3
            openrouter/qwen/qwen3-coder-next
            openai/gpt-6-luna
        } \
        hybrid {
            ollama/gemma4:12b
            ollama/qwen3.5:9b
            openai/gpt-6-luna
            openrouter/auto-code
        } \
        local {
            ollama/mimo-v2.6:9b
            ollama/qwen3.5:9b
            ollama/gemma4:12b
            ollama/qwen3.5:4b
            ollama/gemma4:e4b
        }]

    proc _getdef {dictionary key default} {
        if {[dict exists $dictionary $key]} {
            return [dict get $dictionary $key]
        }
        return $default
    }

    proc _truth {value} {
        if {$value eq ""} {
            return 0
        }
        if {[string is double -strict $value]} {
            return [expr {$value != 0}]
        }
        return 1
    }

    proc _is_number {value} {
        return [string is double -strict $value]
    }

    proc _now {} {
        return [clock seconds]
    }

    proc _sleep {seconds} {
        after [expr {int($seconds * 1000)}]
    }

    proc _finish {state cycle pendingCollection unassigned totals} {
        set unresolved 0
        set pending [_getdef $state $pendingCollection {}]
        dict for {key entry} $pending {
            if {[catch {dict exists $entry job} isDict] || !$isDict} {
                continue
            }
            if {![dict exists $entry job] || [catch {dict exists [dict get $entry job] model_cycle} hasCycle] || !$hasCycle} {
                continue
            }
            set job [dict get $entry job]
            if {[dict get $job model_cycle] ne [dict get $cycle start]} {
                continue
            }
            if {[_getdef $entry status ""] ne "completed" || ![_truth [_getdef $entry accepted ""]]} {
                incr unresolved
            }
        }

        set unfinishedNodes 0
        set status [dict get $cycle status]
        foreach node [dict get $cycle nodes] {
            set nodeState [_getdef $status $node {}]
            if {![_truth [_getdef $nodeState external_finished ""]]
                || ![_truth [_getdef $nodeState hybrid_finished ""]]} {
                incr unfinishedNodes
            }
        }

        dict set totals verworpen [expr {$unassigned + $unresolved + $unfinishedNodes}]
        return $totals
    }

    proc _call0 {prefix} {
        return [uplevel #0 $prefix]
    }

    proc _call1 {prefix argument} {
        return [uplevel #0 [list {*}$prefix $argument]]
    }
}

proc models_for_phase {phase {override ""}} {
    variable ::model_phases::PHASE_MODELS
    if {![dict exists $PHASE_MODELS $phase]} {
        error "unknown translation phase"
    }
    if {[::model_phases::_truth $override]} {
        return [list $override]
    }
    return [dict get $PHASE_MODELS $phase]
}

proc next_phase {node_state cycle_end now} {
    if {$now >= $cycle_end} {
        return ""
    }
    if {![::model_phases::_truth [::model_phases::_getdef $node_state external_finished ""]]} {
        return external
    }
    if {![::model_phases::_truth [::model_phases::_getdef $node_state hybrid_finished ""]]} {
        return hybrid
    }
    return local
}

proc finish_phase {node_state_var phase} {
    upvar 1 $node_state_var node_state
    switch -- $phase {
        external {
            dict set node_state external_finished 1
        }
        hybrid {
            if {![::model_phases::_truth [::model_phases::_getdef $node_state external_finished ""]]} {
                error "external phase has not finished"
            }
            dict set node_state hybrid_finished 1
        }
        local {
            return
        }
        default {
            error "unknown translation phase"
        }
    }
}

proc can_retry_failed {entry phase {now __default__}} {
    if {[catch {dict exists $entry status} isDict] || !$isDict
        || ![dict exists $entry status] || [dict get $entry status] ne "failed"} {
        return 0
    }
    if {![dict exists $entry job]} {
        return 0
    }
    set job [dict get $entry job]
    if {[catch {dict exists $job model_phase} isJobDict] || !$isJobDict} {
        return 0
    }
    set old [::model_phases::_getdef $job model_phase ""]

    if {($old eq "external" && $phase eq "hybrid")
        || ($old eq "hybrid" && $phase eq "local")} {
        return 1
    }

    set failedAt [::model_phases::_getdef $entry failed_at ""]
    set retryableCapacity [expr {[::model_phases::_getdef $entry failure_reason ""] eq "worker_capacity"}]
    if {$old ne $phase || ($phase ne "local" && !$retryableCapacity)
        || ![::model_phases::_is_number $failedAt]} {
        return 0
    }

    if {$now eq "__default__"} {
        set now [::model_phases::_now]
    }
    return [expr {$now - $failedAt >= 300}]
}

proc run_gateway_cycle {state_var nodes local_nodes run_pass save args} {
    upvar 1 $state_var state

    set clockCommand ::model_phases::_now
    set sleepCommand ::model_phases::_sleep
    set duration [expr {6 * 60 * 60}]
    set pendingCollection auftraege
    set priority __none__
    set repeatExternal {}

    if {[llength $args] % 2 != 0} {
        error "options must be supplied as name-value pairs"
    }
    foreach {option value} $args {
        switch -- $option {
            -clock { set clockCommand $value }
            -sleep { set sleepCommand $value }
            -duration { set duration $value }
            -pending_collection { set pendingCollection $value }
            -priority { set priority $value }
            -repeat_external { set repeatExternal $value }
            default { error "unknown option \"$option\"" }
        }
    }

    if {$duration <= 0} {
        error "cycle duration must be positive"
    }

    set now [::model_phases::_call0 $clockCommand]
    set cycle [::model_phases::_getdef $state modellzyklus {}]
    set newCycle 0
    if {[catch {dict exists $cycle ende} isCycleDict] || !$isCycleDict
        || ![dict exists $cycle ende] || $now >= [dict get $cycle ende]} {
        set uniqueNodes {}
        foreach node $nodes {
            if {[lsearch -exact $uniqueNodes $node] < 0} {
                lappend uniqueNodes $node
            }
        }
        set cycle [dict create start $now ende [expr {$now + $duration}] nodes $uniqueNodes status {}]
        if {$priority ne "__none__"} {
            dict set cycle prioritaet $priority
        }
        dict set state modellzyklus $cycle
        ::model_phases::_call1 $save $state
        set newCycle 1
    }

    set totals [dict create erzeugt 0 uebersprungen 0 verworfen 0 dateien 0]
    set unassigned 0

    while {[::model_phases::_call0 $clockCommand] < [dict get $cycle ende]} {
        foreach phase {external hybrid} {
            foreach node [dict get $cycle nodes] {
                if {[::model_phases::_call0 $clockCommand] >= [dict get $cycle ende]} {
                    return [::model_phases::_finish $state $cycle $pendingCollection $unassigned $totals]
                }

                set status [dict get $cycle status]
                set nodeState [::model_phases::_getdef $status $node {}]
                dict set cycle status $node $nodeState

                if {[_truth [::model_phases::_getdef $nodeState "${phase}_finished" ""]]} {
                    continue
                }
                if {$phase eq "hybrid"
                    && ![_truth [::model_phases::_getdef $nodeState external_finished ""]]} {
                    continue
                }

                set result [uplevel #0 [list {*}$run_pass $node $phase [dict get $cycle ende]]]
                foreach key {erzeugt uebersprungen verworfen dateien} {
                    dict incr totals $key [::model_phases::_getdef $result $key 0]
                }
                incr unassigned [::model_phases::_getdef $result nicht_zugeordnet 0]

                if {[_truth [::model_phases::_getdef $result zeitfenster_abgelaufen ""]]} {
                    return [::model_phases::_finish $state $cycle $pendingCollection $unassigned $totals]
                }
                set started [::model_phases::_getdef $result gestartet 1]
                if {![_truth [::model_phases::_getdef $result node_nicht_verfuegbar ""]]
                    && $started > 0} {
                    finish_phase nodeState $phase
                    dict set cycle status $node $nodeState
                    dict set state modellzyklus $cycle
                    ::model_phases::_call1 $save $state
                }
            }
        }

        set progress 0
        set failed 0
        foreach node [dict get $cycle nodes] {
            if {[::model_phases::_call0 $clockCommand] >= [dict get $cycle ende]} {
                break
            }
            set status [dict get $cycle status]
            set nodeState [::model_phases::_getdef $status $node {}]
            if {([lsearch -exact $local_nodes $node] < 0
                 && [lsearch -exact $repeatExternal $node] < 0)
                || ![_truth [::model_phases::_getdef $nodeState hybrid_finished ""]]} {
                continue
            }

            if {[lsearch -exact $local_nodes $node] >= 0} {
                set phase local
            } else {
                set phase external
            }

            set result [uplevel #0 [list {*}$run_pass $node $phase [dict get $cycle ende]]]
            foreach key {erzeugt uebersprungen verworfen dateien} {
                dict incr totals $key [::model_phases::_getdef $result $key 0]
            }
            incr unassigned [::model_phases::_getdef $result nicht_zugeordnet 0]
            incr progress [::model_phases::_getdef $result erzeugt 0]

            if {[_truth [::model_phases::_getdef $result verworfen ""]]
                || [_truth [::model_phases::_getdef $result node_nicht_verfuegbar ""]]} {
                set failed 1
            }
            if {[_truth [::model_phases::_getdef $result zeitfenster_abgelaufen ""]]} {
                return [::model_phases::_finish $state $cycle $pendingCollection $unassigned $totals]
            }
        }

        if {!$progress} {
            set pendingFound 0
            set pending [::model_phases::_getdef $state $pendingCollection {}]
            dict for {key entry} $pending {
                if {[catch {dict exists $entry status} entryIsDict] || !$entryIsDict
                    || ![dict exists $entry status] || [dict get $entry status] ne "failed"
                    || ![dict exists $entry job]} {
                    continue
                }
                set job [dict get $entry job]
                if {[catch {dict exists $job model_phase} jobIsDict] || !$jobIsDict
                    || ![dict exists $job model_phase]
                    || [lsearch -exact {external hybrid local} [dict get $job model_phase]] < 0} {
                    continue
                }
                set failedAt [::model_phases::_getdef $entry failed_at ""]
                if {[::model_phases::_is_number $failedAt]
                    && $failedAt >= [dict get $cycle start]} {
                    set pendingFound 1
                    break
                }
            }

            # Ein fehlender Knoten bleibt unerledigt, soll aber die Manager-Sperre nicht stundenlang halten.
            if {!$failed && !$pendingFound} {
                break
            }
            set remaining [expr {[dict get $cycle ende] - [::model_phases::_call0 $clockCommand]}]
            if {$remaining <= 0} {
                break
            }
            set delay [expr {min(300, $remaining)}]
            uplevel #0 [list {*}$sleepCommand $delay]
        }
    }

    return [::model_phases::_finish $state $cycle $pendingCollection $unassigned $totals]
}
