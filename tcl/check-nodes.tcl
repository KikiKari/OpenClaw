#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "d00800e27e2767847800c791ff3b088a1aa46cf1fc6de014bee2000b721e826c", "source_sha256": "51f5b34ff6f398ed9eaabc321590a420a098ce02aa3fd8372b46d7bad8523c19", "target_language": "tcl"}
# check-nodes.ps1 — portiert nach tcl
# Quelle: powershell, OpenClaw@main:examples/check-nodes.ps1
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

package require http
package require cmdline

# Standardwerte
set defaultNodes {http://localhost:8080 http://localhost:8081}
set timeoutSeconds 5

# Kommandozeilenoptionen parsen
set optionspec {
    {nodes.arg "" "List of nodes to check"}
    {timeout.arg 5 "Timeout in seconds"}
}
set parsedOptions [cmdline::getoptions argv $optionspec]

# Nodes bestimmen
if {[dict get $parsedOptions nodes] eq ""} {
    set nodes $defaultNodes
} else {
    set nodes [split [dict get $parsedOptions nodes] ,]
}

# Timeout setzen (in Millisekunden für Tcl)
set timeout [expr {[dict get $parsedOptions timeout] * 1000}]

# HTTP-Request-Optionen konfigurieren
http::config -useragent "check-nodes.tcl"

# Funktion zum Prüfen eines Knotens
proc checkNode {node timeout} {
    set url "${node}/health"
    set token ""
    
    # Timeout-Handler setzen
    set timeoutId [after $timeout [list set timeoutFlag 1]]
    
    if {[catch {
        # HTTP-Request durchführen
        set token [http::geturl $url -timeout $timeout]
        set status [http::status $token]
        set code [http::ncode $token]
        
        # Timeout zurücksetzen
        after cancel $timeoutId
        
        if {$status eq "ok"} {
            puts [format "OK   %s -> %d" $node $code]
        } else {
            puts [format "FAIL %s -> Request failed with status: %s" $node $status]
        }
    } error]} {
        # Timeout zurücksetzen
        after cancel $timeoutId
        puts [format "FAIL %s -> %s" $node $error]
    } finally {
        # HTTP-Token aufräumen
        if {$token ne "" && [info commands ::http::$token] ne ""} {
            http::cleanup $token
        }
    }
}

# Alle Knoten prüfen
foreach node $nodes {
    # Farbige Ausgabe emulieren (grün für OK, rot für Fehler)
    # Tcl kann direkt keine Farben ausgeben, daher normale Formatierung
    
    # Prüfung durchführen
    checkNode $node $timeout
}
