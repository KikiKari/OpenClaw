#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "15f68ce763710459c4aec513b97a8cfed947e7180b2f3142f3ca29aa38062ac8", "source_sha256": "0ddf6eb5c981851b5be274e42b67906239d67dd8aa2d938e70eea7372f07c614", "target_language": "tcl"}
# cluster-ops.sh — portiert nach tcl
# Quelle: shell, OpenClaw@main:examples/cluster-ops.sh
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# OpenClaw cluster operations — health check, restart, log tail

package require http

set NODES [split [expr {[info exists env(OPENCLAW_NODES)] ? $env(OPENCLAW_NODES) : "localhost:8080 localhost:8081"}]]
set TIMEOUT 5000 ;# milliseconds

proc usage {} {
    puts "Usage: [info script] \[health|restart|logs\]"
    exit 1
}

proc health {} {
    global NODES TIMEOUT
    set ok 0
    set fail 0
    
    foreach node $NODES {
        set url "http://$node/health"
        if {[catch {::http::geturl $url -timeout $TIMEOUT} token]} {
            set status "error"
        } else {
            upvar #0 $token state
            set status $state(status)
            ::http::cleanup $token
        }
        
        if {$status eq "ok"} {
            puts "  OK    $node"
            incr ok
        } else {
            puts "  FAIL  $node"
            incr fail
        }
    }
    
    puts "--- $ok OK / $fail FAIL"
    return [expr {$fail == 0}]
}

proc restart {} {
    global NODES TIMEOUT
    foreach node $NODES {
        puts "Restarting $node..."
        set url "http://$node/admin/restart"
        if {[catch {::http::geturl $url -method POST -timeout $TIMEOUT} token]} {
            puts "  WARNING: $node did not respond"
        } else {
            upvar #0 $token state
            if {$state(status) ne "ok"} {
                puts "  WARNING: $node did not respond"
            }
            ::http::cleanup $token
        }
    }
}

proc logs {{node ""}} {
    global NODES
    if {$node eq ""} {
        set node [lindex $NODES 0]
    }
    puts "Streaming logs from $node (Ctrl+C to stop)..."
    
    set url "http://$node/logs/stream"
    if {[catch {::http::geturl $url -keepalive 1} token]} {
        puts "Error connecting to $node"
        return
    }
    
    upvar #0 $token state
    fconfigure $state(sock) -buffering line
    while {![eof $state(sock)]} {
        if {[gets $state(sock) line] >= 0} {
            puts $line
        }
        update
    }
    ::http::cleanup $token
}

if {$argc == 0} {
    set cmd "health"
} else {
    set cmd [lindex $argv 0]
}

switch $cmd {
    "health" {
        if {![health]} {
            exit 1
        }
    }
    "restart" {
        restart
    }
    "logs" {
        if {$argc > 1} {
            logs [lindex $argv 1]
        } else {
            logs
        }
    }
    default {
        usage
    }
}
