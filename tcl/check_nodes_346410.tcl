#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "4221da4ebc1b296f4e582578c4dcce02d85cf0dc797a8191353aac9f8a30a6d0", "source_sha256": "346410da3c81dbcb8b9af0c9eb9c7f689cacedfa73123affe743e6334789d4ed", "target_language": "tcl"}
# check_nodes.py — portiert nach tcl
# Quelle: python, workspace@local:skills/multi-nodes-utils/scripts/check_nodes.py
# Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

# Node-Status Checker - Prüft Verfügbarkeit aller Nodes

package require Tcl 8.6
package require json
package require cmdline

# Node-Konfiguration (sollte aus config file geladen werden)
array set NODES {
    node1 {always_available 1 capacity medium priority 3 description Gateway}
    node2 {always_available 0 capacity high priority 1 description "ARM Server"}
    node3 {always_available 0 capacity medium priority 4 description "AMD Server"}
    node4 {always_available 0 capacity low priority 5 device "Redmi Note 11S"}
    node5 {always_available 0 capacity high priority 2 device "openclaw-node5-abstractions (Lenovo)"}
    node6 {always_available 0 device "Lenovo (Docker)"}
}

array set NODE_NAMES {
    node2 {openclaw-node2 arm64-node v2202604104722449961 v2202604104722449961.taild25fea.ts.net 100.82.198.122}
    node3 {openclaw-node3 openclaw-node3.taild25fea.ts.net 100.73.154.125}
    node4 {openclaw-node4 redmi-note-11s redmi-note-11s.taild25fea.ts.net 100.94.134.39}
    node5 {openclaw-node5-abstractions 7d874bdba2feb66572397b38f6749ac5f910c1e3ba28f85c27929a3ad9103202}
    node6 {openclaw-node6}
}

proc fetch_node_status {} {
    # Return mapped OpenClaw connection states; {} indicates lookup failure.
    if {[catch {
        set cmd [list openclaw nodes status --json]
        set result [exec -ignorestderr $cmd]
        set payload [json::json2dict $result]
        
        if {![dict exists $payload nodes] || ![llength [dict get $payload nodes]]} {
            return -code error "Invalid payload"
        }
        
        # Initialize states
        set states {}
        foreach node [array names NODE_NAMES] {
            dict set states $node 0
        }
        
        # Process nodes
        foreach item [dict get $payload nodes] {
            if {![dict exists $item displayName] && ![dict exists $item nodeId] && ![dict exists $item remoteIp]} {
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
                    if {[lsearch -exact $names [string tolower $alias]] >= 0} {
                        set found 1
                        break
                    }
                }
                if {$found && [dict exists $item connected] && [dict get $item connected]} {
                    dict set states $node 1
                }
            }
        }
        
        # node1 is always considered available if the command succeeded
        dict set states node1 1
        
        return $states
    } msg options]} {
        return {}
    }
}

proc check_node_status {node_id {states {}}} {
    # Return the current connection status; unknown if the query fails.
    if {$states eq {}} {
        set states [fetch_node_status]
    }
    if {$states eq {}} {
        return [list id $node_id online 0 available 0 response "Status unbekannt"]
    }
    
    set online [expr {[dict exists $states $node_id] && [dict get $states $node_id]}]
    set response [expr {$online ? "Verbunden" : "Nicht verbunden"}]
    
    return [list \
        id $node_id \
        online $online \
        available $online \
        response $response \
    ]
}

proc print_table {nodes_status} {
    # Gibt Node-Status als Tabelle aus
    puts ""
    puts [string repeat "=" 90]
    puts [format "%-8s %-12s %-12s %-10s %-10s %s" \
        "Node" "Status" "Verfügbar" "Kapazität" "Priorität" "Gerät/Beschreibung"]
    puts [string repeat "=" 90]
    
    foreach status $nodes_status {
        array unset statusArray
        array set statusArray $status
        
        set node_id $statusArray(id)
        set config $::NODES($node_id)
        
        set status_icon [expr {$statusArray(online) ? "🟢 Online" : "🔴 Offline"}]
        set avail_icon [expr {$statusArray(available) ? "✅ Ja" : "❌ Nein"}]
        set capacity [expr {[dict exists $config capacity] ? [dict get $config capacity] : "unknown"}]
        set priority [expr {[dict exists $config priority] ? [dict get $config priority] : "-"}]
        set device [expr {[dict exists $config device] ? [dict get $config device] : [dict get $config description ""]}]
        
        puts [format "%-8s %-12s %-12s %-10s %-10s %s" \
            $node_id $status_icon $avail_icon $capacity $priority $device]
    }
    
    puts [string repeat "=" 90]
    puts ""
    puts [format "Geprüft am: %s" [clock format [clock seconds] -format "%Y-%m-%d %H:%M:%S"]]
}

proc print_json {nodes_status} {
    # Gibt Node-Status als JSON aus
    set output [list]
    lappend output [list timestamp [clock format [clock seconds] -format "%Y-%m-%dT%H:%M:%S%z"]]
    
    set nodes {}
    foreach status $nodes_status {
        array unset statusArray
        array set statusArray $status
        
        set node_id $statusArray(id)
        set config $::NODES($node_id)
        
        dict set nodes $node_id [list \
            status [list \
                id $statusArray(id) \
                online $statusArray(online) \
                available $statusArray(available) \
                response $statusArray(response) \
            ] \
            config $config \
        ]
    }
    
    lappend output [list nodes $nodes]
    puts [json::dict2json [list {*}$output]]
}

proc main {} {
    # Parse command line arguments
    set usage {
        {-format "Output format" {table json} "table"}
        {-save "Save to file" string ""}
    }
    
    array unset args
    array set args [::cmdline::getoptions {} $usage]
    
    puts "🔍 Prüfe Node-Status..."
    
    # Prüfe alle Nodes
    set nodes_status {}
    foreach node_id [lsort [array names ::NODES]] {
        puts -nonewline "  → $node_id... "
        flush stdout
        set status [check_node_status $node_id]
        lappend nodes_status $status
        if {[dict get $status online]} {
            puts "✓"
        } else {
            puts "✗"
        }
    }
    
    # Ausgabe
    if {$args(-format) eq "table"} {
        print_table $nodes_status
    } else {
        print_json $nodes_status
    }
    
    # Speichern
    if {$args(-save) ne ""} {
        set output [list]
        lappend output [list timestamp [clock format [clock seconds] -format "%Y-%m-%dT%H:%M:%S%z"]]
        
        set nodes {}
        foreach status $nodes_status {
            array unset statusArray
            array set statusArray $status
            dict set nodes $statusArray(id) $status
        }
        lappend output [list nodes $nodes]
        
        set f [open $args(-save) w]
        puts -nonewline $f [json::dict2json [list {*}$output]]
        close $f
        puts ""
        puts [format "💾 Gespeichert: %s" $args(-save)]
    }
    
    # Zusammenfassung
    set online_count 0
    foreach status $nodes_status {
        if {[dict get $status online]} {
            incr online_count
        }
    }
    puts ""
    puts [format "📊 Zusammenfassung: %d/%d Nodes online" $online_count [llength $nodes_status]]
}

# Main execution
if {[info exists argv0] && $argv0 eq [info script]} {
    main
}
