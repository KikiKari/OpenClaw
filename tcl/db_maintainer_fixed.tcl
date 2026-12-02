#!/usr/bin/env tclsh8.6
# abstraction-provenance: {"artifact_sha256": "b24ccb9d91c898fe8eff2e38b2b90003ab576455818ae68d2c4ae71b12e2957f", "source_sha256": "099880ca3659e8eed309414d8fe92794760659c816c830a403caac4d126b7766", "target_language": "tcl"}
# db_maintainer_fixed.py — portiert nach tcl
# Quelle: python, OpenClaw@gateway2:tmp/db_maintainer_fixed.py
# Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

# Database Maintainer Sub-Agent
# Automated database maintenance with 30min checks, hourly backups (3 days retention),
# band tree command execution for important/openclaw-tree.txt

package require Tcl 8.6
package require fileutil
package require md5
package require clock
package require exec

# Konstanten definieren
set ::WORKSPACE "/workspace"
set ::DB_DIR "$::WORKSPACE/db"
set ::BACKUP_DIR "$::DB_DIR/backups"
set ::LOG_DIR "$::WORKSPACE/logs/db-maintainer"
set ::IMPORTANT_DIR "$::WORKSPACE/important"
set ::RETENTION_DAYS 3

# Verzeichnisse erstellen
foreach dir [list $::BACKUP_DIR $::LOG_DIR] {
    if {![file exists $dir]} {
        file mkdir $dir
    }
}

# Logger-Klasse
oo::class create Logger {
    variable logFile
    
    constructor {} {
        set today [clock format [clock seconds] -format "%Y-%m-%d"]
        set ::logFile "$::LOG_DIR/$today.log"
    }
    
    method log {level message} {
        set timestamp [clock format [clock seconds] -format "%Y-%m-%d %H:%M:%S"]
        set line "\[$timestamp\] \[$level\] $message"
        puts $line
        fileutil::appendFile $::logFile "$line\n"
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
        set stateFile "$::DB_DIR/maintainer_state.json"
        set retentionDays $::RETENTION_DAYS
    }
    
    method loadState {} {
        if {[file exists $stateFile]} {
            set content [fileutil::cat $stateFile]
            return [::json::json2dict $content]
        }
        return [list last_check {} last_backup {} last_tree_update {} file_hashes [list]]
    }
    
    method saveState {state} {
        set json [::json::dict2json $state]
        fileutil::writeFile $stateFile $json
    }
    
    method getFileHash {filepath} {
        if {[file exists $filepath] && [file isfile $filepath]} {
            set content [fileutil::cat $filepath -binary]
            return [md5::md5 -hex $content]
        }
        return {}
    }
    
    method runTreeCommand {} {
        set cmd [list tree -a -L 6 $::WORKSPACE]
        if {[catch {exec {*}$cmd} result]} {
            logger error "tree command fehlgeschlagen: $result"
            return {}
        }
        logger info "tree -a -L 6 erfolgreich ausgeführt"
        return $result
    }
    
    method updateTreeFile {treeOutput} {
        if {$treeOutput eq {}} {
            return 0
        }
        
        set treeFile "$::IMPORTANT_DIR/openclaw-tree.txt"
        set timestamp [clock format [clock seconds] -format "%Y-%m-%dT%H:%M:%S"]
        
        set header "# OpenClaw Workspace Tree\n# Generiert: $timestamp\n# Befehl: tree -a -L 6 $::WORKSPACE\n# Diese Datei wird automatisch von db-maintainer aktualisiert\n\n"
        
        if {[catch {fileutil::writeFile $treeFile "${header}${treeOutput}"} err]} {
            logger error "Fehler beim Schreiben von openclaw-tree.txt: $err"
            return 0
        }
        logger info "openclaw-tree.txt aktualisiert: $treeFile"
        return 1
    }
    
    method scanDocumentations {} {
        set docs {}
        
        # Scanne .md Dateien im Workspace
        foreach pattern [list "*.md" "**/*.md"] {
            foreach mdFile [glob -nocomplain -directory $::WORKSPACE -types f -glob $pattern] {
                # Prüfe, ob es keine Symlinks sind und keine ausgeschlossenen Pfade
                if {[file isfile $mdFile] && ![file islink $mdFile]} {
                    set relPath [file normalize [file join $::WORKSPACE $mdFile]]
                    if {[string match *db/backups* $relPath] || [string match *node_modules* $relPath]} {
                        continue
                    }
                    set relativePath [file join [file tail $::WORKSPACE] [file tail $mdFile]]
                    lappend docs [list path $relativePath hash [my getFileHash $mdFile] mtime [file mtime $mdFile]]
                }
            }
        }
        
        return $docs
    }
    
    method checkForChanges {} {
        set state [my loadState]
        set currentDocs [my scanDocumentations]
        
        set changes {}
        set currentHashes [list]
        
        foreach doc $currentDocs {
            lassign $doc path hash mtime
            lappend currentHashes [list $path $hash]
            
            if {![dict exists $state file_hashes $path]} {
                lappend changes "NEW: $path"
            } elseif {[dict get $state file_hashes $path] ne $hash} {
                lappend changes "CHANGED: $path"
            }
        }
        
        # Prüfe auf gelöschte Dateien
        foreach {oldPath oldHash} [dict get $state file_hashes] {
            if {![dict exists $currentHashes $oldPath]} {
                lappend changes "DELETED: $oldPath"
            }
        }
        
        return [list $changes $currentHashes]
    }
    
    method updateDatabases {} {
        set scriptPath "$::WORKSPACE/scripts/update_docs_db.py"
        if {[file exists $scriptPath]} {
            if {[catch {exec python3 $scriptPath} result]} {
                logger error "DB-Update fehlgeschlagen: $result"
                return 0
            }
            logger info "docs.db aktualisiert"
            return 1
        } else {
            logger warn "update_docs_db.py nicht gefunden: $scriptPath"
            return 0
        }
    }
    
    method updateTreeDbV2 {} {
        set scriptPath "$::WORKSPACE/scripts/tree_indexer_v2.py"
        if {[file exists $scriptPath]} {
            if {[catch {exec python3 $scriptPath} result]} {
                logger error "Tree-DB v2 fehlgeschlagen: $result"
                return 0
            }
            logger info "tree.db v2 aktualisiert"
            return 1
        } else {
            logger warn "tree_indexer_v2.py nicht gefunden: $scriptPath"
            return 0
        }
    }
    
    method createBackup {} {
        set timestamp [clock format [clock seconds] -format "%Y-%m-%d_%H-%M"]
        
        foreach db_name [list "docs.db" "tree.db"] {
            set source "$::DB_DIR/$db_name"
            if {[file exists $source]} {
                set backupName "${timestamp}_${db_name}.bak"
                set backupPath "$::BACKUP_DIR/$backupName"
                file copy -force $source $backupPath
                logger info "Backup erstellt: $backupName"
            }
        }
        
        return $timestamp
    }
    
    method cleanupOldBackups {} {
        set cutoff [clock seconds]
        set cutoff [clock add $cutoff [expr {-3 * 24 * 60 * 60}] seconds]
        set deleted 0
        
        foreach db_name [list "docs.db" "tree.db"] {
            set pattern "*_${db_name}.bak"
            foreach backup [glob -nocomplain -directory $::BACKUP_DIR -types f -glob $pattern] {
                # Extrahiere Datum aus Filename (Format: YYYY-MM-DD_HH-MM)
                set baseName [file tail $backup]
                if {[regexp {^(\d{4}-\d{2}-\d{2})_(\d{2}-\d{2})_${db_name}\.bak$} $baseName -> dateStr timeStr]} {
                    set backupTimeStr [string map {- :} "$dateStr $timeStr"]
                    set backupTime [clock scan $backupTimeStr -format "%Y-%m-%d %H:%M"]
                    
                    if {$backupTime < $cutoff} {
                        file delete $backup
                        incr deleted
                        logger info "Altes Backup gelöscht: $baseName"
                    }
                } else {
                    logger warn "Konnte Backup-Datum nicht parsen: $baseName"
                }
            }
        }
        
        if {$deleted == 0} {
            logger info "Keine alten Backups zum Löschen"
        } else {
            logger info "$deleted alte Backups gelöscht (< 3 Tage)"
        }
    }
    
    method runCycle {} {
        logger info "============================================================"
        logger info "DB MAINTAINER CYCLE START"
        logger info "============================================================"
        
        set state [my loadState]
        
        # 1. Tree-Befehl ausführen und in openclaw-tree.txt schreiben
        logger info "Führe tree -a -L 6 aus..."
        set treeOutput [my runTreeCommand]
        if {$treeOutput ne {}} {
            my updateTreeFile $treeOutput
            set state [dict set state last_tree_update [clock format [clock seconds] -format "%Y-%m-%dT%H:%M:%S"]]
        }
        
        # 2. tree.db aktualisieren (intern v2)
        logger info "Aktualisiere tree.db v2..."
        my updateTreeDbV2
        
        # 3. Änderungen prüfen
        logger info "Prüfe auf Dokumentations-Änderungen..."
        lassign [my checkForChanges] changes currentHashes
        
        if {[llength $changes] > 0} {
            logger info "[llength $changes] Änderungen gefunden:"
            set count 0
            foreach change $changes {
                if {$count >= 10} break
                logger info "  - $change"
                incr count
            }
            if {[llength $changes] > 10} {
                logger info "  ... und [expr {[llength $changes] - 10}] weitere"
            }
            
            # 4. docs.db aktualisieren
            logger info "Aktualisiere docs.db..."
            if {[my updateDatabases]} {
                set state [dict set state last_check [clock format [clock seconds] -format "%Y-%m-%dT%H:%M:%S"]]
                set state [dict set state file_hashes $currentHashes]
            }
        } else {
            logger info "Keine Dokumentations-Änderungen gefunden"
        }
        
        # 5. Prüfe ob Backup fällig (stündlich)
        set lastBackup [dict get $state last_backup]
        set doBackup 1
        if {$lastBackup ne {}} {
            set lastBackupTime [clock scan $lastBackup -format "%Y-%m-%dT%H:%M:%S"]
            set diff [expr {[clock seconds] - $lastBackupTime}]
            if {$diff < 3600} {
                set doBackup 0
            }
        }
        
        if {$doBackup} {
            logger info "Erstelle stündliches Backup..."
            my createBackup
            set state [dict set state last_backup [clock format [clock seconds] -format "%Y-%m-%dT%H:%M:%S"]]
            
            # 6. Alte Backups aufräumen (3 Tage Retention)
            logger info "Räume alte Backups auf (3 Tage Retention)..."
            my cleanupOldBackups
        } else {
            logger info "Backup nicht nötig (letztes < 1h)"
        }
        
        my saveState $state
        
        logger info "============================================================"
        logger info "DB MAINTAINER CYCLE END"
        logger info "============================================================"
    }
}

# Hauptfunktion
proc main {} {
    set maintainer [DatabaseMaintainer new]
    
    if {[catch {
        $maintainer runCycle
    } err]} {
        $maintainer logger error "CRITICAL ERROR: $err"
        exit 1
    }
}

# Skriptstart
if {[info exists argv0] && $argv0 eq [info script]} {
    main
}
