#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "92765d991a04d3ed53d7c5a16177d1b69e194490f7dc68c360168cce3a2a600e", "source_sha256": "b90e6088073aafc8bfc77b52ab627566c84180d458ce85805f058c9c9482dc0a", "target_language": "tcl"}
# dispatch_job.py — portiert nach tcl
# Quelle: python, workspace@local:skills/multi-nodes-utils/scripts/dispatch_job.py
# Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

# Job Dispatcher - Verteilt Jobs auf passende Nodes

package require json

# Hilfsfunktion: Arbeitsvolumen = Dateigröße × Anzahl der Zielsprachen
proc _job_weight_bytes {script_path target_langs_count} {
    if {[file exists $script_path]} {
        set size [file size $script_path]
        return [expr {$size * $target_langs_count}]
    }
    return 0
}

# Node-Konfiguration
array set NODES {
    node1 {always_available 1 capacity medium priority 3 description Gateway}
    node2 {always_available 0 capacity high priority 1 description {ARM Server}}
    node3 {always_available 0 capacity medium priority 4 description {AMD Server}}
    node4 {always_available 0 capacity low priority 5 device {Redmi Note 11S}}
    node5 {always_available 0 capacity high priority 2 device {openclaw-node5-abstractions (Lenovo)}}
    node6 {always_available 0 device {Lenovo (Docker)}}
}

array set NODE_NAMES {
    node2 {openclaw-node2 arm64-node v2202604104722449961 v2202604104722449961.taild25fea.ts.net 100.82.198.122}
    node3 {openclaw-node3 openclaw-node3.taild25fea.ts.net 100.73.154.125}
    node4 {openclaw-node4 redmi-note-11s redmi-note-11s.taild25fea.ts.net 100.94.134.39}
    node5 {openclaw-node5-abstractions 7d874bdba2feb66572397b38f6749ac5f910c1e3ba28f85c27929a3ad9103202}
    node6 {openclaw-node6}
}

# Liefert OpenClaw-Verbindungsstatus zurück; {} bedeutet Lookup-Fehler
proc fetch_node_status {} {
    global NODE_NAMES
    if {[catch {
        set result [exec -ignorestderr openclaw nodes status --json]
    } err]} {
        return {}
    }
    
    if {[catch {json::json2dict $result} payload]} {
        return {}
    }
    
    if {![dict exists $payload nodes] || ![string is list -strict [dict get $payload nodes]]} {
        return {}
    }
    
    set states {}
    foreach node [array names NODE_NAMES] {
        dict set states $node 0
    }
    
    foreach item [dict get $payload nodes] {
        if {![string is dict -strict $item]} {
            continue
        }
        
        set names {}
        foreach key {displayName nodeId remoteIp} {
            if {[dict exists $item $key]} {
                lappend names [string tolower [dict get $item $key]]
            }
        }
        
        foreach {node aliases} [array get NODE_NAMES] {
            set found 0
            foreach alias $aliases {
                if {[lsearch -exact $names $alias] >= 0} {
                    set found 1
                    break
                }
            }
            if {$found && [dict get $item connected] eq "true"} {
                dict set states $node 1
            }
        }
    }
    
    dict set states node1 1  ;# Gateway-Statusanfrage erfolgreich
    return $states
}

# Klasse JobDispatcher
oo::class create JobDispatcher {
    method get_job_weight {script_path {target_langs_count 1}} {
        if {![file exists $script_path]} {
            return "medium"
        }
        
        set total_work [_job_weight_bytes $script_path $target_langs_count]
        
        if {$total_work > 50000} {
            return "heavy"
        } elseif {$total_work > 10000} {
            return "medium"
        } else {
            return "light"
        }
    }
    
    method select_node {job_weight} {
        switch -- $job_weight {
            heavy {
                set preferred {node1 node2 node5 node6}
            }
            medium {
                set preferred {node1 node2 node3 node6}
            }
            light {
                set preferred {node2 node1 node3 node4}
            }
            default {
                error "Unknown job weight: $job_weight"
            }
        }
        
        set states [fetch_node_status]
        foreach node_id $preferred {
            if {[dict exists $states $node_id] && [dict get $states $node_id]} {
                return $node_id
            }
        }
        return ""
    }
    
    method check_node_available {node_id} {
        set states [fetch_node_status]
        return [expr {[dict exists $states $node_id] && [dict get $states $node_id]}]
    }
    
    method execute_translation {job transport} {
        return [execute_translation $job $transport]
    }
    
    method _check_mobile_online {} {
        return [my check_node_available node4]
    }
    
    method dispatch {job_script {target_langs {perl5}} {source_text {}} {source_language {}}} {
        if {$target_langs eq ""} {
            set target_langs {perl5}
        }
        if {[string is list $target_langs]} {
            set target_langs [split $target_langs ","]
        }
        
        set weight [my get_job_weight $job_script [llength $target_langs]]
        set selected_node [my select_node $weight]
        
        set translation_jobs {}
        foreach language $target_langs {
            set job_id [uuid::uuid]
            set job [dict create \
                job_id $job_id \
                source $job_script \
                target_language $language \
                selected_node $selected_node]
            
            if {$source_text ne ""} {
                dict lappend job source_text $source_text
            }
            if {$source_language ne ""} {
                dict lappend job source_language $source_language
            }
            
            lappend translation_jobs $job
        }
        
        set status [expr {$selected_node ne "" ? "selected" : "unavailable"}]
        
        return [dict create \
            job $job_script \
            weight $weight \
            selected_node $selected_node \
            target_langs $target_langs \
            translation_jobs $translation_jobs \
            status $status]
    }
}

proc execute_translation {job transport} {
    if {![dict exists $job selected_node] || $transport eq ""} {
        error "no verified node or authorized translation transport"
    }
    
    set response [$transport $job]
    
    if {![string is dict -strict $response]} {
        error "invalid transport response"
    }
    
    foreach key {job_id selected_node target_language} {
        if {[dict get $response $key] ne [dict get $job $key]} {
            error "transport response does not match job"
        }
    }
    
    set code [dict get $response code]
    if {[dict get $response status] ne "ok" || $code eq "" || [string is space -strict $code]} {
        error "translation did not complete with code"
    }
    
    return $code
}

proc dispatch_abstraction_job {job_script target_langs} {
    set dispatcher [JobDispatcher new]
    set result [$dispatcher dispatch $job_script $target_langs]
    $dispatcher destroy
    return $result
}

proc gateway_pass_limit {node available current busy} {
    global NODES
    
    if {![info exists NODES($node)]} {
        return 0
    }
    
    if {![dict exists $available $node] || [dict get $available $node] ne "1"} {
        return 0
    }
    
    if {![dict exists $available node_ids] || ![dict exists [dict get $available node_ids] $node]} {
        return 0
    }
    
    set device [dict get [dict get $available node_ids] $node]
    
    if {$device eq "" || $device ne $current} {
        return 0
    }
    
    if {![string is integer -strict $busy] || $busy < 0} {
        return 0
    }
    
    return [expr {max(0, 4 - $busy)}]
}

proc main {} {
    package require cmdline
    
    set options {
        {j --job        required    "Path to job script"}
        {l --langs      optional    true    "Comma-separated target languages"}
        {w --weight     optional    true    "Force job weight"}
        {x --execute    flag        false   "Actually execute on selected node"}
    }
    
    array set opts [::cmdline::getoptions {} $options]
    
    set job_path $opts(job)
    if {![file exists $job_path]} {
        puts "❌ Job not found: $job_path"
        exit 1
    }
    
    set dispatcher [JobDispatcher new]
    
    if {$opts(langs) eq ""} {
        set target_langs {perl5}
    } else {
        set target_langs [split $opts(langs) ","]
    }
    
    # Determine weight
    if {[info exists opts(weight)] && $opts(weight) ne ""} {
        set weight $opts(weight)
    } else {
        set weight [$dispatcher get_job_weight $job_path [llength $target_langs]]
    }
    
    # Select node
    set selected_node [$dispatcher select_node $weight]
    
    # Output
    puts "📦 Job Dispatch Information"
    puts [string repeat "=" 50]
    puts "Job: $job_path"
    puts "Size: [file size $job_path] bytes"
    puts "Target langs: [join $target_langs ", "]"
    puts "Job weight: $weight"
    puts "Selected node: $selected_node"
    puts [string repeat "=" 50]
    
    if {$opts(x)} {
        puts "\nTranslation dispatch on $selected_node is not implemented." >&2
        return 1
    } else {
        puts "\n💡 To execute: $::argv0 --job $job_path --execute"
    }
    
    $dispatcher destroy
    return 0
}

# Hauptprogramm
if {[info exists argv0] && $argv0 eq [info script]} {
    exit [main]
}
