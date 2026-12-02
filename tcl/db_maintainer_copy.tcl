#!/usr/bin/env tclsh8.6
# abstraction-provenance: {"artifact_sha256": "603689b7f849a1e0a203bb1ed1b9b3dd3a3f0fc46f1fe7be3911f15684366a47", "source_sha256": "0e331fcce8e53114bd811a13976aac289aa7bb7dfc0cd5e0656ade58fb6555c7", "target_language": "tcl"}
# db_maintainer_copy.py — portiert nach tcl
# Quelle: python, OpenClaw@gateway2:db_maintainer_copy.py
# Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

# Database Maintainer Sub-Agent
# Automated database maintenance with 30min checks, hourly backups (3 days retention),
# band tree command execution for important/openclaw-tree.txt

package require Tcl 8.6
package require fileutil
package require md5
package require clock
package require exec

# Konfiguration
set WORKSPACE [file normalize "."]
set DB_DIR [file join $WORKSPACE "db"]
set BACKUP_DIR [file join $DB_DIR "backups"]
set LOG_DIR [file join $WORKSPACE "logs" "db-maintainer"]
set IMPORTANT_DIR [file join $WORKSPACE "important"]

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
        set fh [open $logFile a]
        puts $fh $line
        close $fh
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
            return [json::json2dict $content]
        }
        return [list last_check {} last_backup {} last_tree_update {} file_hashes [list]]
    }
    
    method saveState {state} {
        set json [json::dict2json $state]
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
            $logger error "tree command fehlgeschlagen: $result"
            return {}
        }
        $logger info "tree -a -L 6 erfolgreich ausgeführt"
        return $result
    }
    
    method updateTreeFile {treeOutput} {
        if {$treeOutput eq {}} {
            return 0
        }
        
        set treeFile [file join $::IMPORTANT_DIR "openclaw-tree.txt"]
        set header "# OpenClaw Workspace Tree\n# Generiert: [clock format [clock seconds] -format "%Y-%m-%dT%H:%M:%S"]\n# Befehl: tree -a -L 6 $::WORKSPACE\n# Diese Datei wird automatisch von db-maintainer aktualisiert\n\n"
        
        if {[catch {fileutil::writeFile $treeFile "${header}${treeOutput}"} err]} {
            $logger error "Fehler beim Schreiben von openclaw-tree.txt: $err"
            return 0
        }
        $logger info "openclaw-tree.txt aktualisiert: $treeFile"
        return 1
    }
    
    method scanDocumentations {} {
        set docs {}
        
        # Scanne .md Dateien
        foreach pattern [list "*.md" "**/*.md"] {
            foreach mdFile [glob -nocomplain -directory $::WORKSPACE -types f -paths $pattern] {
                # Prüfe auf Symlinks und Ausschlüsse
                if {[file isfile $mdFile] && ![file islink $mdFile]} {
                    set relPath [file normalize [file join $::WORKSPACE $mdFile]]
                    if {[string first "db/backups" $relPath] == -1 && [string first "node_modules" $relPath] == -1} {
                        set hash [my getFileHash $mdFile]
                        set mtime [file mtime $mdFile]
                        lappend docs [list path [file normalize [file join $::WORKSPACE $mdFile]] hash $hash mtime $mtime]
                    }
                }
            }
        }
        
        return $docs
    }
    
    method checkForChanges {} {
        set state [my loadState]
        set currentDocs [my scanDocumentations]
        
        set changes {}
        set currentHashes {}
        
        # Prüfe auf neue/geänderte Dateien
        foreach doc $currentDocs {
            lassign $doc path hash mtime
            if {![info exists state(file_hashes)] || ![dict exists $state(file_hashes) $path]} {
                lappend changes "NEW: $path"
            } elseif {[dict get $state(file_hashes) $path] ne $hash} {
                lappend changes "CHANGED: $path"
            }
            dict set currentHashes $path $hash
        }
        
        # Prüfe auf gelöschte Dateien
        if {[info exists state(file_hashes)]} {
            foreach oldPath [dict keys $state(file_hashes)] {
                if {![dict exists $currentHashes $oldPath]} {
                    lappend changes "DELETED: $oldPath"
                }
            }
        }
        
        return [list changes $changes currentHashes $currentHashes]
    }
    
    method updateDatabases {} {
        set scriptPath [file join $::WORKSPACE "scripts" "update_docs_db.py"]
        if {![file exists $scriptPath]} {
            $logger error "update_docs_db.py nicht gefunden"
            return 0
        }
        
        set cmd [list python3 $scriptPath]
        if {[catch {exec {*}$cmd} result]} {
            $logger error "DB-Update fehlgeschlagen: $result"
            return 0
        }
        $logger info "docs.db aktualisiert"
        return 1
    }
    
    method updateTreeDbV2 {} {
        set scriptPath [file join $::WORKSPACE "scripts" "tree_indexer_v2.py"]
        if {![file exists $scriptPath]} {
            $logger error "tree_indexer_v2.py nicht gefunden"
            return 0
        }
        
        set cmd [list python3 $scriptPath]
        if {[catch {exec {*}$cmd} result]} {
            $logger error "Tree-DB v2 fehlgeschlagen: $result"
            return 0
        }
        $logger info "tree.db v2 aktualisiert"
        return 1
    }
    
    method createBackup {} {
        set timestamp [clock format [clock seconds] -format "%Y-%m-%d_%H-%M"]
        
        foreach db_name [list "docs.db" "tree.db"] {
            set source [file join $::DB_DIR $db_name]
            if {[file exists $source]} {
                set backupName "${timestamp}_${db_name}.bak"
                set backupPath [file join $::BACKUP_DIR $backupName]
                file copy -force $source $backupPath
                $logger info "Backup erstellt: $backupName"
            }
        }
        
        return $timestamp
    }
    
    method cleanupOldBackups {} {
        set cutoff [clock seconds]
        set cutoff [clock add $cutoff [expr {-$retentionDays * 86400}]]
        set deleted 0
        
        foreach db_name [list "docs.db" "tree.db"] {
            set pattern [file join $::BACKUP_DIR "*_${db_name}.bak"]
            foreach backup [glob -nocomplain $pattern] {
                # Extrahiere Datum aus Filename (Format: YYYY-MM-DD_HH-MM)
                set baseName [file tail $backup]
                if {[regexp {^(\d{4}-\d{2}-\d{2})_(\d{2}-\d{2})_${db_name}\.bak$} $baseName -> dateStr timeStr]} {
                    set backupTimeStr [string map {"-" ":"} "$dateStr $timeStr"]
                    catch {
                        set backupTime [clock scan $backupTimeStr -format "%Y:%m:%d %H:%M"]
                        if {$backupTime < $cutoff} {
                            file delete $backup
                            incr deleted
                            $logger info "Altes Backup gelöscht: $baseName"
                        }
                    }
                } else {
                    $logger warn "Konnte Backup-Datum nicht parsen: $baseName"
                }
            }
        }
        
        if {$deleted == 0} {
            $logger info "Keine alten Backups zum Löschen"
        } else {
            $logger info "$deleted alte Backups gelöscht (< 3 Tage)"
        }
    }
    
    method runCycle {} {
        $logger info [string repeat "=" 60]
        $logger info "DB MAINTAINER CYCLE START"
        $logger info [string repeat "=" 60]
        
        set state [my loadState]
        
        # 1. Tree-Befehl ausführen und in openclaw-tree.txt schreiben
        $logger info "Führe tree -a -L 6 aus..."
        set treeOutput [my runTreeCommand]
        if {$treeOutput ne {}} {
            my updateTreeFile $treeOutput
            dict set state last_tree_update [clock format [clock seconds] -format "%Y-%m-%dT%H:%M:%S"]
        }
        
        # 2. tree.db aktualisieren (intern v2)
        $logger info "Aktualisiere tree.db v2..."
        my updateTreeDbV2
        
        # 3. Änderungen prüfen
        $logger info "Prüfe auf Dokumentations-Änderungen..."
        set result [my checkForChanges]
        lassign $result changes currentHashes
        
        if {[llength $changes] > 0} {
            $logger info "[llength $changes] Änderungen gefunden:"
            set count 0
            foreach change $changes {
                if {$count >= 10} break
                $logger info "  - $change"
                incr count
            }
            if {[llength $changes] > 10} {
                $logger info "  ... und [expr {[llength $changes] - 10}] weitere"
            }
            
            # 4. docs.db aktualisieren
            $logger info "Aktualisiere docs.db..."
            if {[my updateDatabases]} {
                dict set state last_check [clock format [clock seconds] -format "%Y-%m-%dT%H:%M:%S"]
                dict set state file_hashes $currentHashes
            }
        } else {
            $logger info "Keine Dokumentations-Änderungen gefunden"
        }
        
        # 5. Prüfe ob Backup fällig (stündlich)
        set lastBackup [dict get $state last_backup {}]
        set doBackup 0
        if {$lastBackup eq {}} {
            set doBackup 1
        } else {
            set lastBackupTime [clock scan $lastBackup]
            set now [clock seconds]
            set diff [expr {$now - $lastBackupTime}]
            if {$diff >= 3600} {
                set doBackup 1
            }
        }
        
        if {$doBackup} {
            $logger info "Erstelle stündliches Backup..."
            my createBackup
            dict set state last_backup [clock format [clock seconds] -format "%Y-%m-%dT%H:%M:%S"]
            
            # 6. Alte Backups aufräumen (3 Tage Retention)
            $logger info "Räume alte Backups auf (3 Tage Retention)..."
            my cleanupOldBackups
        } else {
            $logger info "Backup nicht nötig (letztes < 1h)"
        }
        
        my saveState $state
        
        $logger info [string repeat "=" 60]
        $logger info "DB MAINTAINER CYCLE END"
        $logger info [string repeat "=" 60]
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

main
