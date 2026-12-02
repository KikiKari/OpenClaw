#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "6ff5d999e467e49284f1fe85d14a968bf0c5f22081df403278331f2ff5f34cff", "source_sha256": "2650544865ea01173e95c95ab46c2656bb0aba4302c38b2eee3c272f18ba937d", "target_language": "tcl"}
# backup_dbs.py — portiert nach tcl
# Quelle: python, OpenClaw@gateway2:tmp/backup_dbs.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# Backup docs.db and tree.db with timestamp into /workspace/db/backups
package require fileutil

set workspace [expr {[info exists ::env(OPENCLAW_WORKSPACE)] ? $::env(OPENCLAW_WORKSPACE) : "/workspace"}]
set backup_dir [file join $workspace "db" "backups"]

# Ensure backup_dir exists
file mkdir $backup_dir

set timestamp [clock format [clock seconds] -format "%Y-%m-%d_%H-%M"]
foreach db_name {"docs.db" "tree.db"} {
    set src [file join $workspace $db_name]
    if {[file isfile $src]} {
        set dest [file join $backup_dir "${timestamp}_${db_name}.bak"]
        file copy -force $src $dest
        puts "Backup created: $dest"
    } else {
        puts "Source db not found: $src"
    }
}
