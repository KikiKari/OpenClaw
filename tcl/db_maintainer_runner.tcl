#!/usr/bin/env tclsh8.6
# abstraction-provenance: {"artifact_sha256": "9d44b21b8e9c6b2568029b8081da6f2add1a7d7617e39e1123a68a196fa14c54", "source_sha256": "1d99e732c8cf55678334e740a059dc0c89a67c6ac733361e0ea1ea7b4e2de14f", "target_language": "tcl"}
# db_maintainer_runner.py — portiert nach tcl
# Quelle: python, OpenClaw@gateway2:db_maintainer_runner.py
# Erzeugt: 2026-12-04 durch ABSTRACTIONS_MANAGER.py

# Database Maintainer Sub-Agent (Sandbox Edition)
# Geklont/modifiziert fuer Sandbox-Ausfuehrung mit find-fallback.

package require Tcl 8.6
package require fileutil
package require md5
package require clock
package require struct

# Konstanten
set ::WORKSPACE "/workspace"
set ::DB_DIR "$::WORKSPACE/db"
set ::BACKUP_DIR "$::DB_DIR/backups"
set ::LOG_DIR "$::WORKSPACE/logs/db-maintainer"
set ::IMPORTANT_DIR "$::WORKSPACE/important"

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
        set ::logFile [file join $::LOG_DIR "$today.log"]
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
        set ::logger [Logger new]
        set ::stateFile "$::DB_DIR/maintainer_state.json"
        set ::retentionDays 3
    }
    
    method loadState {} {
        if {[file exists $::stateFile]} {
            set content [fileutil::cat $::stateFile]
            return [::struct::list2dict [json::json2dict $content]]
        }
        return [::struct::list2dict [list last_check {} last_backup {} last_tree_update {} file_hashes [list]]]
    }
    
    method saveState {state} {
        set dictList [::struct::dict2list $state]
        set jsonStr [json::dict2json $dictList]
        fileutil::writeFile $::stateFile $jsonStr
    }
    
    method getFileHash {filepath} {
        if {[file exists $filepath] && [file isfile $filepath]} {
            set content [fileutil::cat $filepath]
            return [md5::md5 -hex $content]
        }
        return {}
    }
    
    method runTreeCommand {} {
        # Versuche zuerst tree
        if {[catch {exec -ignorestderr tree -a -L 6 $::WORKSPACE} result] == 0} {
            $::logger info "tree -a -L 6 erfolgreich"
            return $result
        }
        
        # Fallback: find
        $::logger info "tree nicht verfuegbar, verwende find-fallback"
        set findCmd [list find $::WORKSPACE -maxdepth 6 \
            -not -path "*/node_modules/*" \
            -not -path "*/.git/*" \
            -not -path "*/db/backups/*"]
        
        if {[catch {exec -ignorestderr {*}$findCmd} result] == 0} {
            set lines {}
            foreach line [split [string trim $result] "\n"] {
                if {$line eq ""} continue
                set rel [string range $line [string length "$::WORKSPACE/"] end]
                if {$rel eq ""} continue
                set depth [llength [split $rel "/"]]
                set indent [string repeat "    " $depth]
                set name [file tail $line]
                set prefix {}
                if {$depth > 0} {
                    set prefix "├── "
                }
                lappend lines "$indent$prefix$name"
            }
            return [join $lines "\n"]
        }
        return {}
    }
    
    method updateTreeFile {treeOutput} {
        if {$treeOutput eq {}} {
            return 0
        }
        set treeFile "$::IMPORTANT_DIR/openclaw-tree.txt"
        set header "# OpenClaw Workspace Tree\n# Generiert: [clock format [clock seconds] -format "%Y-%m-%dT%H:%M:%S"]\n# Befehl: tree -a -L 6 $::WORKSPACE (find-fallback)\n# Diese Datei wird automatisch von db-maintainer aktualisiert\n\n"
        
        if {[catch {fileutil::writeFile $treeFile "${header}${treeOutput}"} err] == 0} {
            $::logger info "openclaw-tree.txt aktualisiert: $treeFile"
            return 1
        } else {
            $::logger error "Fehler beim Schreiben von openclaw-tree.txt: $err"
            return 0
        }
    }
    
    method scanDocumentations {} {
        set docs {}
        set patterns [list "*.md" "**/*.md"]
        foreach pattern $patterns {
            foreach mdFile [glob -nocomplain -types f -paths $::WORKSPACE $pattern] {
                if {[file isfile $mdFile] && ![file islink $mdFile]} {
                    set s [string tolower $mdFile]
                    if {[string match "*db/backups*" $s] || \
                        [string match "*node_modules*" $s] || \
                        [string match "*openclaw/sandbox-skills*" $s]} {
                        continue
                    }
                    set relPath [file join [file dirname $mdFile] [file tail $mdFile]]
                    set relPath [string range $relPath [string length "$::WORKSPACE/"] end]
                    lappend docs [list path $relPath hash [my getFileHash $mdFile] mtime [file mtime $mdFile]]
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
        
        foreach doc $currentDocs {
            lassign $doc path hash mtime
            dict set currentHashes $path $hash
            if {![dict exists $state file_hashes $path]} {
                lappend changes "NEW: $path"
            } elseif {[dict get $state file_hashes $path] ne $hash} {
                lappend changes "CHANGED: $path"
            }
        }
        
        foreach oldPath [dict keys [dict get $state file_hashes]] {
            if {![dict exists $currentHashes $oldPath]} {
                lappend changes "DELETED: $oldPath"
            }
        }
        
        return [list $changes $currentHashes]
    }
    
    method updateDatabases {} {
        set updateScript "$::WORKSPACE/scripts/update_docs_db.py"
        if {![file exists $updateScript]} {
            $::logger warn "update_docs_db.py nicht gefunden: $updateScript"
            return 0
        }
        
        if {[catch {exec -ignorestderr python3 $updateScript} result] == 0} {
            $::logger info "docs.db aktualisiert"
            return 1
        } else {
            $::logger error "DB-Update fehlgeschlagen: $result"
            return 0
        }
    }
    
    method updateTreeDbV2 {} {
        set treeScript "$::WORKSPACE/scripts/tree_indexer_v2.py"
        if {![file exists $treeScript]} {
            $::logger warn "tree_indexer_v2.py nicht gefunden: $treeScript"
            return 0
        }
        
        if {[catch {exec -ignorestderr python3 $treeScript} result] == 0} {
            $::logger info "tree.db v2 aktualisiert"
            return 1
        } else {
            $::logger error "Tree-DB v2 fehlgeschlagen: $result"
            return 0
        }
    }
    
    method createBackup {} {
        set timestamp [clock format [clock seconds] -format "%Y-%m-%d_%H-%M"]
        foreach dbName [list docs.db tree.db] {
            set source "$::DB_DIR/$dbName"
            if {[file exists $source]} {
                set backupName "${timestamp}_${dbName}.bak"
                set backupPath "$::BACKUP_DIR/$backupName"
                file copy -force $source $backupPath
                $::logger info "Backup erstellt: $backupName"
            }
        }
        return $timestamp
    }
    
    method cleanupOldBackups {} {
        set cutoff [clock add [clock seconds] -[expr {$::retentionDays * 86400}]]
        set deleted 0
        
        foreach dbName [list docs.db tree.db] {
            set backups [glob -nocomplain -types f -paths $::BACKUP_DIR "*_${dbName}.bak"]
            foreach backup $backups {
                set baseName [file tail $backup]
                set parts [split $baseName "_"]
                if {[llength $parts] >= 2} {
                    set dateStr [lindex $parts 0]
                    set timeStr [lindex $parts 1]
                    set backupTimeStr "${dateStr}_${timeStr}"
                    if {[catch {clock scan $backupTimeStr -format "%Y-%m-%d_%H-%M"} backupTime] == 0} {
                        if {$backupTime < $cutoff} {
                            file delete $backup
                            incr deleted
                            $::logger info "Altes Backup geloescht: $baseName"
                        }
                    } else {
                        $::logger warn "Konnte Backup-Datum nicht parsen: $baseName"
                    }
                }
            }
        }
        
        if {$deleted == 0} {
            $::logger info "Keine alten Backups zum Loeschen"
        } else {
            $::logger info "$deleted alte Backups geloescht (< 3 Tage)"
        }
    }
    
    method runCycle {} {
        $::logger info [string repeat "=" 60]
        $::logger info "DB MAINTAINER CYCLE START"
        $::logger info [string repeat "=" 60]
        
        set state [my loadState]
        
        # 1. Tree
        $::logger info "Fuehre tree/find aus..."
        set treeOutput [my runTreeCommand]
        if {$treeOutput ne {}} {
            my updateTreeFile $treeOutput
            dict set state last_tree_update [clock format [clock seconds] -format "%Y-%m-%dT%H:%M:%S"]
        }
        
        # 2. tree.db
        $::logger info "Aktualisiere tree.db v2..."
        my updateTreeDbV2
        
        # 3. Changes
        $::logger info "Pruefe auf Dokumentations-Aenderungen..."
        lassign [my checkForChanges] changes currentHashes
        if {[llength $changes] > 0} {
            $::logger info "[llength $changes] Aenderungen gefunden:"
            set count 0
            foreach change $changes {
                if {$count >= 10} break
                $::logger info "  - $change"
                incr count
            }
            if {[llength $changes] > 10} {
                $::logger info "  ... und [expr {[llength $changes] - 10}] weitere"
            }
            $::logger info "Aktualisiere docs.db..."
            if {[my updateDatabases]} {
                dict set state last_check [clock format [clock seconds] -format "%Y-%m-%dT%H:%M:%S"]
                dict set state file_hashes $currentHashes
            }
        } else {
            $::logger info "Keine Dokumentations-Aenderungen gefunden"
        }
        
        # 4. Backup
        set lastBackup [dict get $state last_backup]
        set doBackup 1
        if {$lastBackup ne {}} {
            set lastBackupTime [clock scan $lastBackup]
            set diff [expr {[clock seconds] - $lastBackupTime}]
            if {$diff < 3600} {
                set doBackup 0
            }
        }
        
        if {$doBackup} {
            $::logger info "Erstelle stuendliches Backup..."
            my createBackup
            dict set state last_backup [clock format [clock seconds] -format "%Y-%m-%dT%H:%M:%S"]
            $::logger info "Raeume alte Backups auf (3 Tage Retention)..."
            my cleanupOldBackups
        } else {
            $::logger info "Backup nicht noetig (letztes < 1h)"
        }
        
        my saveState $state
        
        $::logger info [string repeat "=" 60]
        $::logger info "DB MAINTAINER CYCLE END"
        $::logger info [string repeat "=" 60]
    }
}

# Hauptprogramm
proc main {} {
    set maintainer [DatabaseMaintainer new]
    if {[catch {my runCycle} err]} {
        $::logger error "CRITICAL ERROR: $err"
        exit 1
    }
}

main
