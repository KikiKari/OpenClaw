#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "34933e190b95d70ad1a2b85e25a50bcdf9c87d91ca1d89e92e7b5145a2134c0c", "source_sha256": "eaf7c1b9d4ce662922c771188667edd2de81df1b7322f1413bed8305d21ccde2", "target_language": "tcl"}
# cli.js — portiert nach tcl
# Quelle: javascript, OpenClaw@gateway1:skills/model-usage/cli.js
# auch in: OpenClaw@gateway2:skills/model-usage/cli.js
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# Lade das Modul (entspricht require in JS)
# In Tcl verwenden wir source um ein Skript einzubinden
source [file join [file dirname [info script]] index.tcl]

# Erstelle eine Instanz der Klasse (Tcl verwendet snit oder einfache Prozeduren)
# Angenommen, index.tcl definiert eine Klasse namens ModelUsageSkill
set skill [ModelUsageSkill new]

# Führe die Methode run mit den Kommandozeilenargumenten aus
# argv in Tcl enthält bereits alle Argumente, keine Notwendigkeit für slice
$skill run $argv
