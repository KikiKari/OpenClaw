#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "1b4ea19f96cd280b1f250309d8a3f5c32e8a947ddcf3577133dd1474e98d894a", "source_sha256": "ec25e54f5742292c5e08814a4c0a4fcad165fd0f2eee4607e9d5fe063f54f92f", "target_language": "tcl"}
# LogAnalyzer.fs — portiert nach tcl
# Quelle: fsharp, OpenClaw@main:examples/LogAnalyzer.fs
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# OpenClaw log analyzer (Tcl) -- parses gateway access logs from stdin
# Note: Tcl doesn't have built-in regex matching with named groups like F#,
# so we'll use a similar approach with regexp and capture variables.

# Initialize counters
array set counts {
    INFO 0
    WARN 0
    ERROR 0
}

# Main processing loop - read from stdin
while {[gets stdin line] >= 0} {
    # Match the pattern: ^(\S+)\s+(INFO|WARN|ERROR)\s+(\S+)\s+(.+)$
    if {[regexp {^(\S+)\s+(INFO|WARN|ERROR)\s+(\S+)\s+(.+)$} $line -> timestamp level component message]} {
        # Increment counter for the level
        incr counts($level)
        
        # If it's an ERROR, print the warning line
        if {$level eq "ERROR"} {
            puts "⚠ $timestamp \[$component\] $message"
        }
    }
}

# Print summary
puts "\n--- Summary ---"
foreach level {ERROR INFO WARN} {
    puts "$level: $counts($level)"
}
