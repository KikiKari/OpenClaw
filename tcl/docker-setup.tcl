#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "9c42649833edea248baa993c0f8b0609cdef1236c3788aef439450554a775eaa", "source_sha256": "95615daf15acdd0cdb8f7ee4c511a1482058ef3793d285e75dace6c512c7b768", "target_language": "tcl"}
# docker-setup.sh — portiert nach tcl
# Quelle: shell, Manager: docker-setup.sh
# Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

set -u
set -o pipefail

set ROOT_DIR [file normalize [file dirname [info script]]]
set SCRIPT_PATH [file join $ROOT_DIR scripts docker setup.sh]

if {![file exists $SCRIPT_PATH]} {
    puts stderr "Docker setup script not found at $SCRIPT_PATH"
    exit 1
}

exec $SCRIPT_PATH $argv
