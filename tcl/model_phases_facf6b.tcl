#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "c8c79ffd949804bf8f6dff52d58630493b876e8801e6e32f95862700405f74f1", "source_sha256": "facf6bb54fcde84e25cd756a9234dc124fd68f3d9f0f68da5c77c0d64f0dea9a", "target_language": "tcl"}
# model_phases.py — portiert nach tcl
# Quelle: python, workspace@local:skills/script-abstractions-manager/scripts/model_phases.py
# Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

set ::PHASE_MODELS [dict create \
    external [list \
        "openrouter/deepseek/deepseek-v4.1-flash-1017" \
        "openrouter/z-ai/glm-5.3" \
        "openrouter/qwen/qwen3-coder-next" \
        "openai/gpt-6-luna"] \
    hybrid [list \
        "ollama/gemma4:12b" \
        "ollama/qwen3.5:9b" \
        "openai/gpt-6-luna" \
        "openrouter/auto-code"] \
    local [list \
        "ollama/mimo-v2.6:9b" \
        "ollama/qwen3.5:9b" \
        "ollama/gemma4:12b" \
        "ollama/qwen3.5:4b" \
        "ollama/gemma4:e4b"]]

namespace eval ::model_phases {}

proc ::model_phases::truthy {value} {
    if {$value eq ""} {
        return 0
    }
    if {[string is double -strict $value]} {
        return [expr {$value != 0}]
    }
    return 1
}

proc ::model_phases::dict_get_default {value key default} {
    if {[dict exists $value $key]} {
        return [dict get $value $key]
    }
    return $default
}

proc ::model_phases::models_for_phase {phase {override ""}} {
    if {![dict exists $::PHASE_MODELS $phase]} {
        error "unknown translation phase"
    }
    if {[::model_phases::truthy $override]} {
        return [list $override]
    }
    return [dict get $::PHASE_MODELS $phase]
}

proc ::model_phases::next_phase {node_state cycle_end now} {
    if {$now >= $cycle_end} {
        return ""
    }
    if {![::model_phases::truthy [::model_phases::dict_get_default $node_state external_finished 0]]} {
        return external
    }
    if {![::model_phases::truthy [::model_phases::dict_get_default $node_state hybrid_finished 0]]} {
        return hybrid
    }
    return local
}

proc ::model_phases::finish_phase {node_state phase} {
    if {$phase eq "external"} {
        dict set node_state external_finished 1
    } elseif {$phase eq "hybrid"} {
        if {![::model_phases::truthy [::model_phases::dict_get_default $node_state external_finished 0]]} {
            error "external phase has not finished"
        }
        dict set node_state hybrid_finished 1
    } elseif {$phase ne "local"} {
        error "unknown translation phase"
    }
    return $node_state
}

proc ::model_phases::can_retry_failed {entry phase {now "__current_time__"}} {
    if {[catch {dict size $entry}]} {
        return 0
    }
    if {[::model_phases::dict_get_default $entry status ""] ne "failed"} {
        return 0
    }

    set job [::model_phases::dict_get_default $entry job ""]
    if {[catch {dict size $job}]} {
        return 0
    }

    set old [::model_phases::dict_get_default $job model_phase ""]
    if {($old eq "external" && $phase eq "hybrid") ||
        ($old eq "hybrid" && $phase eq "local")} {
        return 1
    }

    set failed_at [::model_phases::dict_get_default $entry failed_at ""]
    set retryable_capacity [expr {
        [::model_phases::dict_get_default $entry failure_reason ""] eq "worker_capacity"
    }]
    if {$old ne $phase || ($phase ne "local" && !$retryable_capacity)} {
        return 0
    }
    if {![string is double -strict $failed_at]} {
        return 0
    }

    if {$now eq "__current_time__"} {
        set now [expr {[clock milliseconds] / 1000.0}]
    }
    return [expr {$now - $failed_at >= 300}]
}

proc ::model_phases::now {} {
    return [expr {[clock milliseconds] / 1000.0}]
}

proc ::model_phases::sleep_seconds {seconds} {
    if {$seconds > 0} {
        after [expr {int(ceil($seconds * 1000.0))}]
    }
}

proc ::model_phases::add_result {totalsVar unassignedVar result} {
    upvar 1 $totalsVar totals $unassignedVar unassigned
    foreach key [dict keys $totals] {
        dict set totals $key [expr {
            [dict get $totals $key] +
            [::model_phases::dict_get_default $result $key 0]
        }]
    }
    set unassigned [expr {
        $unassigned + [::model_phases::dict_get_default $result nicht_zugeordnet 0]
    }]
}

proc ::model_phases::finish_cycle {state cycle pending_collection unassigned totals} {
    set unresolved 0
    set pending [::model_phases::dict_get_default $state $pending_collection {}]
    if {![catch {dict size $pending}]} {
        dict for {key entry} $pending {
            if {[catch {dict size $entry}]} {
                continue
            }
            set job [::model_phases::dict_get_default $entry job ""]
            if {[catch {dict size $job}]} {
                continue
            }
            if {[::model_phases::dict_get_default $job model_cycle "__missing__"] ne [dict get $cycle start]} {
                continue
            }
            if {[::model_phases::dict_get_default $entry status ""] ne "completed" ||
                ![::model_phases::truthy [::model_phases::dict_get_default $entry accepted 0]]} {
                incr unresolved
            }
        }
    }

    set unfinished_nodes 0
    set status [::model_phases::dict_get_default $cycle status {}]
    foreach node [dict get $cycle nodes] {
        set node_state [::model_phases::dict_get_default $status $node {}]
        set external_finished [::model_phases::truthy \
            [::model_phases::dict_get_default $node_state external_finished 0]]
        set hybrid_finished [::model_phases::truthy \
            [::model_phases::dict_get_default $node_state hybrid_finished 0]]
        if {!$external_finished || !$hybrid_finished} {
            incr unfinished_nodes
        }
    }

    dict set totals verworfen [expr {$unassigned + $unresolved + $unfinished_nodes}]
    return $totals
}

proc ::model_phases::run_gateway_cycle {stateVar nodes local_nodes run_pass save args} {
    upvar 1 $stateVar state

    set clock_command ::model_phases::now
    set sleep_command ::model_phases::sleep_seconds
    set duration [expr {6 * 60 * 60}]
    set pending_collection auftraege
    set priority "__no_priority__"
    set repeat_external {}

    if {[llength $args] % 2 != 0} {
        error "options must be key-value pairs"
    }
    foreach {option value} $args {
        switch -- $option {
            -clock { set clock_command $value }
            -sleep { set sleep_command $value }
            -duration { set duration $value }
            -pending_collection { set pending_collection $value }
            -priority { set priority $value }
            -repeat_external { set repeat_external $value }
            default { error "unknown option: $option" }
        }
    }

    if {$duration <= 0} {
        error "cycle duration must be positive"
    }

    set now [{*}$clock_command]
    set cycle [::model_phases::dict_get_default $state modellzyklus {}]
    set cycle_valid 0
    if {![catch {dict size $cycle}] &&
        [dict exists $cycle ende] &&
        $now < [dict get $cycle ende]} {
        set cycle_valid 1
    }

    if {!$cycle_valid} {
        set unique_nodes {}
        foreach node $nodes {
            if {[lsearch -exact $unique_nodes $node] < 0} {
                lappend unique_nodes $node
            }
        }
        set cycle [dict create \
            start $now \
            ende [expr {$now + $duration}] \
            nodes $unique_nodes \
            status {}]
        if {$priority ne "__no_priority__"} {
            dict set cycle prioritaet $priority
        }
        dict set state modellzyklus $cycle
        {*}$save $state
    }

    set totals [dict create erzeugt 0 uebersprungen 0 verworfen 0 dateien 0]
    set unassigned 0
    set idle_rounds 0

    while {[{*}$clock_command] < [dict get $cycle ende]} {
        set started 0

        foreach phase {external hybrid} {
            foreach node [dict get $cycle nodes] {
                if {[{*}$clock_command] >= [dict get $cycle ende]} {
                    return [::model_phases::finish_cycle \
                        $state $cycle $pending_collection $unassigned $totals]
                }

                set status [dict get $cycle status]
                set node_state [::model_phases::dict_get_default $status $node {}]
                if {[::model_phases::truthy \
                        [::model_phases::dict_get_default $node_state "${phase}_finished" 0]]} {
                    continue
                }
                if {$phase eq "hybrid" &&
                    ![::model_phases::truthy \
                        [::model_phases::dict_get_default $node_state external_finished 0]]} {
                    continue
                }

                set result [{*}$run_pass $node $phase [dict get $cycle ende]]
                set started [expr {
                    $started + [::model_phases::dict_get_default $result gestartet 0]
                }]
                ::model_phases::add_result totals unassigned $result

                if {[::model_phases::truthy \
                        [::model_phases::dict_get_default $result zeitfenster_abgelaufen 0]]} {
                    return [::model_phases::finish_cycle \
                        $state $cycle $pending_collection $unassigned $totals]
                }

                if {![::model_phases::truthy \
                        [::model_phases::dict_get_default $result node_nicht_verfuegbar 0]]} {
                    set node_state [::model_phases::finish_phase $node_state $phase]
                    dict set cycle status $node $node_state
                    dict set state modellzyklus $cycle
                    {*}$save $state
                }
            }
        }

        set progress 0
        foreach node [dict get $cycle nodes] {
            if {[{*}$clock_command] >= [dict get $cycle ende]} {
                break
            }

            if {([lsearch -exact $local_nodes $node] < 0 &&
                 [lsearch -exact $repeat_external $node] < 0)} {
                continue
            }

            set status [dict get $cycle status]
            set node_state [::model_phases::dict_get_default $status $node {}]
            if {![::model_phases::truthy \
                    [::model_phases::dict_get_default $node_state hybrid_finished 0]]} {
                continue
            }

            if {[lsearch -exact $local_nodes $node] >= 0} {
                set phase local
            } else {
                set phase external
            }

            set result [{*}$run_pass $node $phase [dict get $cycle ende]]
            set started [expr {
                $started + [::model_phases::dict_get_default $result gestartet 0]
            }]
            ::model_phases::add_result totals unassigned $result
            set progress [expr {
                $progress + [::model_phases::dict_get_default $result erzeugt 0]
            }]

            if {[::model_phases::truthy \
                    [::model_phases::dict_get_default $result zeitfenster_abgelaufen 0]]} {
                return [::model_phases::finish_cycle \
                    $state $cycle $pending_collection $unassigned $totals]
            }
        }

        if {$progress} {
            set idle_rounds 0
        }
        if {!$progress} {
            if {$started} {
                set idle_rounds 0
            } else {
                incr idle_rounds
            }
            if {$idle_rounds >= 2} {
                break
            }
            if {!$started} {
                set remaining [expr {[dict get $cycle ende] - [{*}$clock_command]}]
                set wait [expr {min(15, max(0, $remaining))}]
                {*}$sleep_command $wait
                continue
            }
            set remaining [expr {[dict get $cycle ende] - [{*}$clock_command]}]
            if {$remaining <= 0} {
                break
            }
            {*}$sleep_command [expr {min(30, $remaining)}]
        }
    }

    return [::model_phases::finish_cycle \
        $state $cycle $pending_collection $unassigned $totals]
}
