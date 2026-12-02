#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "0e54ffafde8623eb1b7250c30256b038922e72e7df64f1f7e3c07c9008764ebd", "source_sha256": "4014e0481a6bcdf0b187f24f14803d9cc8965cd80dd501cbf5b9be069c10712a", "target_language": "tcl"}
# cluster-status.rb — portiert nach tcl
# Quelle: ruby, OpenClaw@main:examples/cluster-status.rb
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

package require http
package require json

# Hilfsfunktion zum Aufteilen eines Strings
proc split_string {str sep} {
    set result {}
    set parts [split $str $sep]
    foreach part $parts {
        lappend result [string trim $part]
    }
    return $result
}

# Standard-Nodes festlegen, falls Umgebungsvariable nicht gesetzt ist
if {[info exists ::env(OPENCLAW_NODES)]} {
    set nodes_list $::env(OPENCLAW_NODES)
} else {
    set nodes_list "localhost:8080,localhost:8081"
}

set NODES [split_string $nodes_list ","]

# Funktion zur Prüfung eines Knotens
proc check_node {host port} {
    # Standardport setzen, falls nicht angegeben
    if {$port eq ""} {
        set port 8080
    }

    set url "http://$host:$port/health"
    set token ""

    # Timeout-Einstellungen
    ::http::config -timeout 3000

    # HTTP-Anfrage senden
    if {[catch {
        set token [::http::geturl $url -timeout 3000]
        set status [::http::status $token]
        set code [::http::ncode $token]
        
        if {$status eq "ok" && $code == 200} {
            set ok true
            set error_msg ""
        } else {
            set ok false
            set error_msg "HTTP $code"
        }
        
        ::http::cleanup $token
    } e]} then {
        set ok false
        set code 0
        set error_msg $e
    }

    return [list node "$host:$port" status $code ok $ok error $error_msg]
}

# Alle Knoten prüfen
set results {}
foreach node $NODES {
    set parts [split $node ":"]
    set host [lindex $parts 0]
    set port ""
    if {[llength $parts] > 1} {
        set port [lindex $parts 1]
    }
    lappend results [check_node $host $port]
}

# Ergebnisse ausgeben
foreach r $results {
    set node [dict get $r node]
    set ok [dict get $r ok]
    set status [dict get $r status]
    
    if {$ok} {
        set symbol "✓"
    } else {
        set symbol "✗"
    }
    
    puts "$symbol $node — $status"
}
