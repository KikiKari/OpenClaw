#!/usr/bin/tclsh
# abstraction-provenance: {"artifact_sha256": "c8da1b217b9d5f864d255b5e6e52b03790c9586774464b6721bd757ab2219812", "source_sha256": "ec46d2422a1951b63649349b697bfc9daa2ecb303d4ee7467faac94de87c4ab8", "target_language": "tcl"}
# cluster-health.pl — portiert nach tcl
# Quelle: perl5, OpenClaw@main:examples/cluster-health.pl
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# OpenClaw Cluster Health Summary (Tcl)
# Simulating Prolog-like behavior using Tcl dictionaries and lists

# Define cluster status data as a dictionary
array set status_data {
    node1 200
    node2 200
    node3 503
    node4 200
}

# Procedure to print status report for all nodes
proc report {} {
    global status_data
    foreach {node code} [array get status_data] {
        puts "node $node -> HTTP $code"
    }
}

# Procedure to calculate cluster availability percentage
proc availability {} {
    global status_data
    
    # Get all nodes and count total
    set all_nodes [array names status_data]
    set total [llength $all_nodes]
    
    # Count nodes with status 200 (OK)
    set ok_count 0
    foreach node $all_nodes {
        if {$status_data($node) == 200} {
            incr ok_count
        }
    }
    
    # Calculate percentage (integer division like Prolog's //)
    if {$total > 0} {
        return [expr {100 * $ok_count / $total}]
    } else {
        return 0
    }
}

# Main procedure - equivalent to Prolog's main/0
proc main {} {
    report
    set p [availability]
    puts "cluster availability: $p %"
}

# Run main when script is executed
main
