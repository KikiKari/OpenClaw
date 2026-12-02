#!/usr/bin/env tclsh8.6
# abstraction-provenance: {"artifact_sha256": "57c31ca8af71480a5c4c9f2234786ab3808a2d30ef807192e4ef7cc2df08b898", "source_sha256": "114fbf96a97520dcaaa500856f24e0a322ef5d74f968eb5c209a1df6a3b39a06", "target_language": "tcl"}
# cluster-manage.ps1 — portiert nach tcl
# Quelle: powershell, OpenClaw@main:examples/cluster-manage.ps1
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# OpenClaw cluster management -- Tcl 8.6

package require http
package require json

# Command line arguments
if {$argc < 1} {
    set action "Health"
} else {
    set action [lindex $argv 0]
}

# Validate action
set validActions {Health Restart Logs Status}
if {$action ni $validActions} {
    puts stderr "Invalid action '$action'. Valid actions are: [join $validActions {, }]"
    exit 1
}

# Default nodes and timeout
set nodes [list "http://localhost:8080" "http://localhost:8081"]
set timeoutSec 5000 ;# Tcl uses milliseconds

# Parse additional command line arguments for nodes
for {set i 1} {$i < $argc} {incr i} {
    lappend nodes [lindex $argv $i]
}

proc invokeNodeRequest {uri {method GET}} {
    global timeoutSec
    set token [http::geturl $uri -method $method -timeout $timeoutSec]
    set status [http::status $token]
    set code [http::ncode $token]
    set body [http::data $token]
    http::cleanup $token
    
    if {$status eq "ok"} {
        return [dict create success true statusCode $code body $body]
    } else {
        return [dict create success false statusCode 0 error $status]
    }
}

switch $action {
    "Health" {
        set results {}
        set failed 0
        
        foreach node $nodes {
            set r [invokeNodeRequest "${node}/health"]
            set status [expr {[dict get $r success] ? "OK" : "FAIL"}]
            if {! [dict get $r success]} {
                incr failed
            }
            dict set results $node [dict create Status $status Code [dict get $r statusCode]]
            puts [format "%-20s %-4s %d" $node $status [dict get $r statusCode]]
        }
        
        if {$failed > 0} {
            puts stderr "WARNING: $failed node(s) unreachable"
            exit 1
        }
    }
    
    "Restart" {
        foreach node $nodes {
            puts "Restarting $node..."
            set r [invokeNodeRequest "${node}/admin/restart" POST]
            if {[dict get $r success]} {
                puts "  OK"
            } else {
                puts "  WARN: [dict get $r error]"
            }
        }
    }
    
    "Status" {
        foreach node $nodes {
            set r [invokeNodeRequest "${node}/status"]
            if {[dict get $r success]} {
                puts "$node: [dict get $r body]"
            } else {
                puts "$node: [dict get $r error]"
            }
        }
    }
}
