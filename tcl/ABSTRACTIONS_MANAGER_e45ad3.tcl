#!/usr/bin/env tclsh8.6
# abstraction-provenance: {"artifact_sha256": "d77ce51fdeaf91eed267ab7df530de906e04e5c5d66ff70b1d45b1ac976a6807", "source_sha256": "e45ad3f76644881e552858a435e133f2d7b303ae118b2ff872c4de7845436b6c", "target_language": "tcl"}
# ABSTRACTIONS_MANAGER.py — portiert nach tcl
# Quelle: python, OpenClaw@gateway2:ABSTRACTIONS_MANAGER.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# Kompatibilitaetseinstieg fuer den kanonischen Abstractions Manager.

package require fileutil

set KANONISCHER_MANAGER "/home/openclaw/.openclaw/workspace/abstractions/ABSTRACTIONS_MANAGER.py"

if {![file isfile $KANONISCHER_MANAGER]} {
    puts stderr "Kanonischer Abstractions Manager fehlt: $KANONISCHER_MANAGER"
    exit 1
}

# Fuehre das Python-Skript aus
if {[catch {exec python3 $KANONISCHER_MANAGER} result]} {
    puts stderr $result
    exit 1
}
