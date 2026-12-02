#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "35cf9463bbfdaf592ef301b3debde29666e88bd96a8a875361b047310c3aaf75", "source_sha256": "bf5f42b163736e39ac6cc25962a1fa20d11c1e128ce31df62325be06a905b8bb", "target_language": "tcl"}
# db_maintainer_modified.py — portiert nach tcl
# Quelle: python, OpenClaw@gateway2:tmp/db_maintainer_modified.py
# Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

# Database Maintainer Sub-Agent
# Automated database maintenance with 30min checks, hourly backups (3 days retention),
# band tree command execution for important/openclaw-tree.txt

package require Tcl 8.6
package require fileutil
package require md5
package require clock
package require exec

# Updated workspace path for current sandbox environment
set WORKSPACE "/workspace"
set DB_DIR "$WORKSPACE/db"
set BACKUP_DIR "$DB_DIR/backups"
set LOG_DIR "$WORKSPACE/logs/db-maintainer"
set IMPORTANT_DIR "$WORKSPACE/important"

# Verzeichnisse erstellen
foreach dir [list $BACKUP_DIR $LOG_DIR] {
    if {![file exists $dir]} {
        file mkdir $dir
    }
}

# Logger-Klasse
oo::class create Logger {
    variable logFile
    
    constructor {} {
        set today [clock format [clock seconds] -format "%Y-%m-%d"]
        set logFile [file join $::LOG_DIR "$today.log"]
    }
    
    method log {level message} {
        set timestamp [clock format [clock seconds] -format "%Y-%m-%d %H:%M:%S"]
        set line "\[$timestamp\] \[$level\] $message"
        puts $line
        fileutil::appendFile $logFile "$line\n"
    }
    
    method info {msg} { my log INFO $msg }
    method warn {msg} { my log WARN $msg }
    method error {msg} { my log ERROR $msg }
}

# DatabaseMaintainer-Klasse
oo::class create DatabaseMaintainer {
    variable logger stateFile retentionDays
    
    constructor {} {
        set logger [Logger new]
        set stateFile [file join $::DB_DIR "maintainer_state.json"]
        set retentionDays 3
    }
    
    method loadState {} {
        if {[file exists $stateFile]} {
            set content [fileutil::cat $stateFile]
            return [::json::json2dict $content]
        }
        return [dict create \
            last_check {} \
            last_backup {} \
            last_tree_update {} \
            file_hashes [dict create] \
        ]
    }
    
    method saveState {state} {
        set json [::json::dict2json $state]
        fileutil::writeFile $stateFile $json
    }
    
    method getFileHash {filepath} {
        if {[file exists $filepath] && [file isfile $filepath]} {
            set content [fileutil::cat $filepath]
            return [md5::md5 -hex $content]
        }
        return {}
    }
    
    method runTreeCommand {} {
        set cmd [list tree -a -L 8 $::WORKSPACE]
        if {[catch {exec {*}$cmd} result]} {
            $logger error "tree command fehlgeschlagen: $result"
            return {}
        }
        $logger info "tree -a -L 8 erfolgreich ausgeführt"
        return $result
    }
}
