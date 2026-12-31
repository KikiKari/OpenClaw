#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "9ee38a02b9f354b1e005c65cac517a7f5aee3832b1ef550a0c54bf51b7224058", "source_sha256": "b8fa852757ea26959778992a4985b2fc0a35da72b550692b444ccd669260f014", "target_language": "tcl"}
# child.js — portiert nach tcl
# Quelle: javascript, Manager: child.js
# Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

package require after

proc shutdown {} {
    # Stoppt den Keep-Alive-Timer
    after unset keepAlive
    # Beendet das Skript mit Erfolg
    exit 0
}

# Registriert den SIGTERM-Handler
interp translate -command "signal SIGTERM shutdown"

# Registriert den SIGINT-Handler
interp translate -command "signal SIGINT shutdown"

# Startet den Keep-Alive-Timer (alle 1000 Millisekunden)
set keepAlive [after 1000 [list {
    # Dies ist der leere Callback, der bei jedem Tick ausgeführt wird
}]]

# Gibt "ready" auf stdout aus
puts "ready\n"
