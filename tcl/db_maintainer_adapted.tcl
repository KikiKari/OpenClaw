#!/usr/bin/env tclsh8.6
# abstraction-provenance: {"artifact_sha256": "59dfbb7acaf8ac2171fe172632fceda818e9b8ad57e9ca8bb49bc4e591793648", "source_sha256": "5b380d1a67da5f2652bc4d722b5a632cc7d287de264a2e8af36a525e00d5a9ec", "target_language": "tcl"}
# db_maintainer_adapted.py — portiert nach tcl
# Quelle: python, OpenClaw@gateway2:db_maintainer_adapted.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# Database Maintainer Sub-Agent - Adapted for container
# Automated database maintenance with 30min checks, hourly backups (3 days retention),
# band tree command execution for important/openclaw-tree.txt

package require sqlite3
package require sha256
package require fileutil
package require json
package require cmdline

# Use the actual workspace path inside container
set WORKSPACE "/workspace/.openclaw/workspace"
set DB_DIR "$WORKSPACE/db"
set BACKUP_DIR "$DB_DIR/backups"
set LOG_DIR "$WORKSPACE/logs/db-maintainer"
set IMPORTANT_DIR "$WORKSPACE/important"

# Create directories
file mkdir $BACKUP_DIR
file mkdir $LOG_DIR


# Simple logger with file output
proc Logger_new {} {
    variable log_file
    set today [clock format [clock seconds] -format "%Y-%m-%d"]
    set log_file "$::LOG_DIR/$today.log"
    
    namespace eval Logger {}
    
    proc Logger::log {level message} {
        variable log_file
        set timestamp [clock format [clock seconds] -format "%Y-%m-%d %H:%M:%S"]
        set line "\[$timestamp\] \[$level\] $message"
        puts $line
        set fh [open $log_file a]
        puts $fh $line
        close $fh
    }
    
    proc Logger::info {msg} {
        Logger::log INFO $msg
    }
    
    proc Logger::warn {msg} {
        Logger::log WARN $msg
    }
    
    proc Logger::error {msg} {
        Logger::log ERROR $msg
    }
    
    return Logger
}


# Database Maintainer class
namespace eval DatabaseMaintainer {
    variable logger
    variable state_file
    variable retention_days
    
    proc init {} {
        variable logger
        variable state_file
        variable retention_days
        
        set logger [Logger_new]
        set state_file "$::DB_DIR/maintainer_state.json"
        set retention_days 3
    }
    
    # Loads last check state
    proc load_state {} {
        variable state_file
        if {[file exists $state_file]} {
            set fh [open $state_file r]
            set data [read $fh]
            close $fh
            if {[catch {::json::json2dict $data} result]} {
                return [dict create last_check {} last_backup {} last_tree_update {} file_hashes {}]
            } else {
                return $result
            }
        }
        return [dict create last_check {} last_backup {} last_tree_update {} file_hashes {}]
    }
    
    # Saves current state
    proc save_state {state} {
        variable state_file
        set fh [open $state_file w]
        puts $fh [::json::dict2json $state]
        close $fh
    }
    
    # Calculates MD5 hash of a file
    proc get_file_hash {filepath} {
        if {[catch {set fh [open $filepath rb]}]} {
            return {}
        }
        set data [read $fh]
        close $fh
        return [::sha2::sha256 -hex $data]
    }
    
    # Executes tree -a -L 6 on workspace and returns result
    proc run_tree_command {} {
        variable logger
        try {
            # First try to use system tree command
            set result [exec tree -a -L 6 $::WORKSPACE]
            ${logger}::info "tree -a -L 6 erfolgreich ausgeführt"
            return $result
        } on error {err} {
            ${logger}::warn "tree command fehlgeschlagen: $err, fallback to Python implementation"
            return [_python_tree]
        }
    }
    
    # Python implementation of tree -a -L 6
    proc _python_tree {} {
        variable logger
        try {
            set lines [list]
            set max_depth 6
            
            proc _walk {dir_path prefix depth max_depth lines_ref} {
                upvar $lines_ref lines
                if {$depth > $max_depth} {
                    return
                }
                if {[catch {set entries [lsort -dictionary [glob -nocomplain -directory $dir_path *]]}]} {
                    lappend lines "${prefix}└── \[Permission Denied\]"
                    return
                }
                
                set count [llength $entries]
                for {set i 0} {$i < $count} {incr i} {
                    set entry [lindex $entries $i]
                    set is_last [expr {$i == $count - 1}]
                    set connector [expr {$is_last ? "└── " : "├── "}]
                    lappend lines "${prefix}${connector}[file tail $entry]"
                    if {[file isdirectory $entry] && $depth < $max_depth} {
                        set extension [expr {$is_last ? "    " : "│   "}]
                        _walk $entry "${prefix}${extension}" [expr {$depth + 1}] $max_depth lines_ref
                    }
                }
            }
            
            lappend lines [file tail $::WORKSPACE]
            _walk $::WORKSPACE "" 0 $max_depth lines
            return [join $lines "\n"]
        } on error {err} {
            ${logger}::error "Python tree implementation failed: $err"
            return "Error generating tree: $err"
        }
    }
    
    # Writes tree-output to important/openclaw-tree.txt
    proc update_tree_file {tree_output} {
        variable logger
        if {![string length $tree_output]} {
            return false
        }
        
        set tree_file "$::IMPORTANT_DIR/openclaw-tree.txt"
        
        # Header with Timestamp
        set header "# OpenClaw Workspace Tree
# Generiert: [clock format [clock seconds] -format "%Y-%m-%dT%H:%M:%S"]
# Befehl: tree -a -L 6 $::WORKSPACE
# Diese Datei wird automatisch von db-maintainer aktualisiert

"
        
        try {
            set fh [open $tree_file w]
            puts -nonewline $fh $header
            puts $fh $tree_output
            close $fh
            ${logger}::info "openclaw-tree.txt aktualisiert: $tree_file"
            return true
        } on error {err} {
            ${logger}::error "Fehler beim Schreiben von openclaw-tree.txt: $err"
            return false
        }
    }
    
    # Scans all .md files for changes
    proc scan_documentations {} {
        set docs [list]
        
        foreach pattern {"*.md" "*/*.md"} {
            foreach md_file [glob -nocomplain -directory $::WORKSPACE $pattern] {
                if {[file isfile $md_file] && ![file islink $md_file]} {
                    if {![string match "*db/backups*" $md_file] && ![string match "*node_modules*" $md_file]} {
                        lappend docs [dict create \
                            path [string range $md_file [string length $::WORKSPACE]+1 end] \
                            hash [get_file_hash $md_file] \
                            mtime [file mtime $md_file]]
                    }
                }
            }
        }
        
        return $docs
    }
    
    # Checks for changes since last run
    proc check_for_changes {} {
        set state [load_state]
        set current_docs [scan_documentations]
        
        set changes [list]
        set current_hashes [dict create]
        
        foreach doc $current_docs {
            set path [dict get $doc path]
            set hash [dict get $doc hash]
            dict set current_hashes $path $hash
            
            if {![dict exists $state file_hashes $path]} {
                lappend changes "NEW: $path"
            } elseif {[dict get $state file_hashes $path] ne $hash} {
                lappend changes "CHANGED: $path"
            }
        }
        
        # Check for deleted files
        if {[dict exists $state file_hashes]} {
            foreach old_path [dict keys [dict get $state file_hashes]] {
                if {![dict exists $current_hashes $old_path]} {
                    lappend changes "DELETED: $old_path"
                }
            }
        }
        
        return [list $changes $current_hashes]
    }
    
    # Executes DB update scripts
    proc update_databases {} {
        variable logger
        try {
            # Update docs.db
            set result [exec python3 $::WORKSPACE/scripts/update_docs_db.py]
            ${logger}::info "docs.db aktualisiert"
            return true
        } on error {err} {
            ${logger}::error "DB-Update fehlgeschlagen: $err"
            return false
        }
    }
    
    # Executes tree_indexer_v2.py
    proc update_tree_db_v2 {} {
        variable logger
        try {
            set result [exec python3 $::WORKSPACE/scripts/tree_indexer_v2.py]
            ${logger}::info "tree.db v2 aktualisiert"
            return true
        } on error {err} {
            ${logger}::error "Tree-DB v2 fehlgeschlagen: $err"
            return false
        }
    }
    
    # Creates backup of both databases
    proc create_backup {} {
        variable logger
        set timestamp [clock format [clock seconds] -format "%Y-%m-%d_%H-%M"]
        
        foreach db_name {"docs.db" "tree.db"} {
            set source "$::DB_DIR/$db_name"
            if {[file exists $source]} {
                set backup_name "${timestamp}_${db_name}.bak"
                set backup_path "$::BACKUP_DIR/$backup_name"
                file copy -force $source $backup_path
                ${logger}::info "Backup erstellt: $backup_name"
            }
        }
        
        return $timestamp
    }
    
    # Deletes backups older than 3 days
    proc cleanup_old_backups {} {
        variable logger
        variable retention_days
        set cutoff [clock add [clock seconds] -${retention_days}days]
        set deleted 0
        
        foreach db_name {"docs.db" "tree.db"} {
            set pattern "*_${db_name}.bak"
            foreach backup [glob -nocomplain -directory $::BACKUP_DIR $pattern] {
                # Extract date from filename (Format: YYYY-MM-DD_HH-MM)
                try {
                    set basename [file rootname [file tail $backup]]
                    set parts [split $basename _]
                    set date_str [lindex $parts 0]
                    set time_str [lindex $parts 1]
                    set backup_time [clock scan "${date_str}_${time_str}" -format "%Y-%m-%d_%H-%M"]
                    
                    if {$backup_time < $cutoff} {
                        file delete $backup
                        incr deleted
                        ${logger}::info "Altes Backup gelöscht: [file tail $backup]"
                    }
                } on error {err} {
                    ${logger}::warn "Konnte Backup-Datum nicht parsen: [file tail $backup]"
                }
            }
        }
        
        if {$deleted == 0} {
            ${logger}::info "Keine alten Backups zum Löschen"
        } else {
            ${logger}::info "$deleted alte Backups gelöscht (< 3 Tage)"
        }
    }
    
    # One complete maintenance cycle
    proc run_cycle {} {
        variable logger
        ${logger}::info [string repeat "=" 60]
        ${logger}::info "DB MAINTAINER CYCLE START"
        ${logger}::info [string repeat "=" 60]
        
        set state [load_state]
        
        # 1. Execute tree command and write to openclaw-tree.txt
        ${logger}::info "Führe tree -a -L 8 aus..."
        set tree_output [run_tree_command]
        if {[string length $tree_output]} {
            update_tree_file $tree_output
            dict set state last_tree_update [clock format [clock seconds] -format "%Y-%m-%dT%H:%M:%S"]
        }
        
        # 2. Update tree.db (internal v2)
        ${logger}::info "Aktualisiere tree.db v2..."
        update_tree_db_v2
        
        # 3. Check for changes
        ${logger}::info "Prüfe auf Dokumentations-Änderungen..."
        foreach {changes current_hashes} [check_for_changes] break
        
        if {[llength $changes]} {
            ${logger}::info "[llength $changes] Änderungen gefunden:"
            set count 0
            foreach change [lrange $changes 0 9] {
                ${logger}::info "  - $change"
                incr count
            }
            if {[llength $changes] > 10} {
                ${logger}::info "  ... und [expr {[llength $changes] - 10}] weitere"
            }
            
            # 4. Update docs.db
            ${logger}::info "Aktualisiere docs.db..."
            if {[update_databases]} {
                dict set state last_check [clock format [clock seconds] -format "%Y-%m-%dT%H:%M:%S"]
                dict set state file_hashes $current_hashes
            }
        } else {
            ${logger}::info "Keine Dokumentations-Änderungen gefunden"
        }
        
        # 5. Check if backup is due (hourly)
        set last_backup [dict get $state last_backup]
        
        if {[string length $last_backup]} {
            set last_backup_time [clock scan $last_backup -format "%Y-%m-%dT%H:%M:%S"]
            set do_backup [expr {[clock seconds] - $last_backup_time >= 3600}]
        } else {
            set do_backup true
        }
        
        if {$do_backup} {
            ${logger}::info "Erstelle stündliches Backup..."
            set timestamp [create_backup]
            dict set state last_backup [clock format [clock seconds] -format "%Y-%m-%dT%H:%M:%S"]
            
            # 6. Clean up old backups (3 days retention)
            ${logger}::info "Räume alte Backups auf (3 Tage Retention)..."
            cleanup_old_backups
        } else {
            ${logger}::info "Backup nicht nötig (letztes < 1h)"
        }
        
        save_state $state
        
        ${logger}::info [string repeat "=" 60]
        ${logger}::info "DB MAINTAINER CYCLE END"
        ${logger}::info [string repeat "=" 60]
    }
}

# Main function
proc main {} {
    DatabaseMaintainer::init
    set logger $DatabaseMaintainer::logger
    
    try {
        DatabaseMaintainer::run_cycle
    } on error {err} {
        ${logger}::error "CRITICAL ERROR: $err"
        exit 1
    }
}

# Run main function if script is executed directly
if {[info script] eq $argv0} {
    main
}
