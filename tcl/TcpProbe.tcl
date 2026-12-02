#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "c5e6d34967c3f92197a66b6557f2510059ecd9af5c6676fa476d1ac115440af8", "source_sha256": "c2b5c6193e772e1d85d1d38851933adae8efc85d22a8077ad5708434a5d6ad51", "target_language": "tcl"}
# TcpProbe.fs — portiert nach tcl
# Quelle: fsharp, OpenClaw@main:examples/TcpProbe.fs
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# OpenClaw TCP port probe (Tcl) -- checks gateway nodes
proc probe {host port timeoutMs} {
    set sock ""
    set result false
    if {[catch {set sock [socket -async $host $port]} err]} {
        return $result
    }
    if {$sock eq ""} {
        return $result
    }
    fconfigure $sock -blocking 0
    set fdset [list $sock]
    if {[llength [fileevent $sock writable]] == 0} {
        fileevent $sock writable [list set ready_$sock 1]
    }
    set ready_$sock 0
    after $timeoutMs [list set ready_$sock 1]
    vwait ready_$sock
    if {[fblocked $sock] && [eof $sock]} {
        set result false
    } elseif {[catch {gets $sock} err]} {
        set result false
    } else {
        set result true
    }
    catch {close $sock}
    return $result
}

# Main execution block
set nodes [list [list localhost 8080] [list localhost 8081]]
foreach node $nodes {
    lassign $node host port
    set status FAIL
    if {[probe $host $port 3000]} {
        set status OK
    }
    puts "$status $host:$port"
}
