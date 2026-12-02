#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "9cfc3841fd392814e1b8ecb8b141fa6fdcd49bc6b05ecee72bca562dd2df573c", "source_sha256": "892119212006951803be1acaf07f1b8a5e812a5dea30f1b780f9d1d935ea8b4f", "target_language": "tcl"}
# GatewayRouter.fs — portiert nach tcl
# Quelle: fsharp, OpenClaw@main:examples/GatewayRouter.fs
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# OpenClaw gateway router -- upstream node selection (port of nginx-gateway)
set nodes {gateway1.openclaw.internal gateway2.openclaw.internal}

proc getNode {} {
    global nodes
    set index [expr {int(rand() * [llength $nodes])}]
    return [lindex $nodes $index]
}

# Seed the random number generator
expr {srand([clock seconds])}

puts "OpenClaw routing to: [getNode]"
