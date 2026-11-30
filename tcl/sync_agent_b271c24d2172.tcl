#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "554f00a574b1f9abf741406826687d83b0996786fd722f5cf62ef17e4956622f", "source_sha256": "b32d66307e1a3da0f8c6d75edd5baa6dc5d44def64694504db90e3150bc4ac19", "target_language": "tcl"}
# sync_agent.py — portiert nach tcl
# Quelle: python, OpenClaw@gateway1:skills/clawhub-git-sync-agent/scripts/sync_agent.py
# Erzeugt: 2026-11-30 durch ABSTRACTIONS_MANAGER.py

#
# Permanenter ClawHub ↔ Git Sync Agent
# Multi-Node fähig, stündliche Ausführung
#

# Tcl 8.6+ benötigt für [clock format], [fileutil], [zlib], [encoding]
if {$tcl_version < 8.6} {
    puts stderr "Dieses Skript benötigt Tcl 8.6 oder höher."
    exit 1
}

# Importiere Tcllib-Module
catch {package require fileutil}
catch {package require json}

# Pfade definieren
set CLAWHUB_DIR "/home/openclaw/.openclaw/workspace/skills"
set GIT_DIR "/home/openclaw/.openclaw/workspace/git/skills"
set STATE_FILE "/home/openclaw/.openclaw/workspace/db/sync_state.json"
set BACKUP_ROOT "/home/openclaw/.openclaw/workspace/backups/sync_agent"

# Pfad zur sync_clawhub_git.tcl hinzufügen
lappend auto_path "/home/openclaw/.openclaw/workspace/scripts"
if {[catch {source [file join "/home/openclaw/.openclaw/workspace/scripts" "sync_clawhub_git.tcl"]} err]} {
    puts stderr "Kann sync_clawhub_git.tcl nicht laden: $err"
    exit 1
}

# Hilfsfunktion: Lade JSON-Datei
proc load_json {filename} {
    if {[file exists $filename]} {
        set fp [open $filename r]
        set content [read $fp]
        close $fp
        if {[catch {::json::json2dict $content} data]} {
            log "Fehler beim Parsen von $filename: $data" "ERROR"
            return [dict create]
        }
        return $data
    }
    return [dict create]
}

# Hilfsfunktion: Speichere JSON-Datei
proc save_json {filename data} {
    set dir [file dirname $filename]
    if {![file exists $dir]} {
        file mkdir $dir
    }
    set fp [open $filename w]
    puts $fp [::json::dict2json $data 2]
    close $fp
}

# Lade den Sync-State
proc load_state {} {
    global STATE_FILE
    if {[file exists $STATE_FILE]} {
        return [load_json $STATE_FILE]
    }
    return [dict create sync_history {} pending {}]
}

# Speichert den Sync-State
proc save_state {state} {
    global STATE_FILE
    save_json $STATE_FILE $state
}

# Findet nur valide Skill-Verzeichnisse in beiden Verzeichnissen.
proc get_all_skills {} {
    global CLAWHUB_DIR GIT_DIR

    set clawhub_skills {}
    if {[file exists $CLAWHUB_DIR]} {
        foreach item [glob -directory $CLAWHUB_DIR -type d -tails *] {
            set path [file join $CLAWHUB_DIR $item]
            if {![string match {.*} $item] && ![string match {_.*} $item] && [file exists [file join $path SKILL.md]]} {
                lappend clawhub_skills $item
            }
        }
    }

    set git_skills {}
    if {[file exists $GIT_DIR]} {
        foreach item [glob -directory $GIT_DIR -type d -tails *] {
            set path [file join $GIT_DIR $item]
            if {![string match {.*} $item] && ![string match {_.*} $item] && [file exists [file join $path SKILL.md]]} {
                lappend git_skills $item
            }
        }
    }

    # Vereinige und entferne Duplikate
    return [lsort -unique [concat $clawhub_skills $git_skills]]
}

# Initialisiert Git-Repo wenn nötig
proc init_git_repo {skill_path skill_name} {
    set git_dir [file join $skill_path .git]
    if {![file exists $git_dir]} {
        if {[catch {cd $skill_path} err]} {
            log "Kann nicht zu $skill_path wechseln: $err" "ERROR"
            return
        }
        set timestamp [clock format [clock seconds] -format "%Y-%m-%d %H:%M"]
        exec -- git init >@ stdout 2>@ stderr
        exec -- git add . >@ stdout 2>@ stderr
        exec -- git commit -m "Initial commit: $skill_name skill" >@ stdout 2>@ stderr
        log "Git initialized for $skill_name"
    }
}

# Creates a timestamped tar.gz backup of a skill directory.
proc backup_skill_dir {skill_path skill_name} {
    global BACKUP_ROOT
    if {![file exists $skill_path]} {
        return
    }
    set timestamp [clock format [clock seconds] -format "%Y%m%d%H%M%S"]
    set backup_dir [file join $BACKUP_ROOT $timestamp]
    file mkdir $backup_dir
    set archive_name "$skill_name\_$timestamp.tar.gz"
    set archive_path [file join $backup_dir $archive_name]

    # Erstelle tar.gz mit allen Dateien im Verzeichnis
    set files {}
    foreach f [::fileutil::find $skill_path] {
        if {[file isfile $f]} {
            lappend files $f
        }
    }

    # Tcl hat kein eingebautes tar, also nutzen wir exec
    set dir [file dirname $skill_path]
    set base [file tail $skill_path]
    if {[catch {exec -- tar -czf $archive_path -C $dir $base} err]} {
        log "Backup fehlgeschlagen für $skill_name: $err" "ERROR"
        return
    }
    log "Backup created for $skill_name at $archive_path"
}

# Erzeugt ein Dictionary von Datei-Hashes für einen Skill-Ordner.
proc get_hashes {skill_dir} {
    set hashes [dict create]
    foreach file [::fileutil::find $skill_dir] {
        if {[string first ".git" $file] != -1} continue
        if {[file isfile $file]} {
            set rel [fileutil::relative $skill_dir $file]
            dict set hashes $rel [get_file_hash $file]
        }
    }
    return $hashes
}

# Bidirektionale Synchronisation eines Skills
proc sync_skill_bidirectional {skill_name dry_run} {
    global CLAWHUB_DIR GIT_DIR

    set clawhub_path [file join $CLAWHUB_DIR $skill_name]
    set git_path [file join $GIT_DIR $skill_name]

    # Fall 1: Nur in ClawHub → zu Git
    if {[file exists $clawhub_path] && ![file exists $git_path]} {
        log "NEW in ClawHub: $skill_name → syncing to Git"
        if {!$dry_run} {
            backup_skill_dir $clawhub_path "$skill_name\_clawhub"
        }
        if {[sync_to_git $skill_name $dry_run]} {
            if {!$dry_run} {
                init_git_repo $git_path $skill_name
            }
            return "synced_to_git"
        }

    # Fall 2: Nur in Git → zu ClawHub
    } elseif {[file exists $git_path] && ![file exists $clawhub_path]} {
        log "NEW in Git: $skill_name → syncing to ClawHub"
        if {!$dry_run} {
            backup_skill_dir $git_path "$skill_name\_git"
        }
        if {[sync_to_clawhub $skill_name $dry_run]} {
            return "synced_to_clawhub"
        }

    # Fall 3: In beiden vorhanden → Vergleiche Timestamps
    } elseif {[file exists $clawhub_path] && [file exists $git_path]} {
        # Stelle sicher, dass beide als gültige Skills validiert werden
        if {![validate_skill $clawhub_path]} {
            log "Validation failed for ClawHub skill: $skill_name" "ERROR"
            return "error"
        }
        if {![validate_skill $git_path]} {
            log "Validation failed for Git skill: $skill_name" "ERROR"
            return "error"
        }

        # Berechne Hashes für clawhub und git
        set clawhub_hashes [get_hashes $clawhub_path]
        set git_hashes [get_hashes $git_path]

        if {$clawhub_hashes != $git_hashes} {
            log "Content difference detected for: $skill_name"

            # Einfache (aber oft ausreichende) Logik: Wenn clawhub neuer ist, lade hoch.
            set clawhub_mtime [file mtime $clawhub_path]
            set git_mtime [file mtime $git_path]
            set direction "to-git"
            if {$git_mtime > $clawhub_mtime} {
                set direction "to-clawhub"
            }
            log "UPDATE: $skill_name → syncing $direction"
            if {!$dry_run} {
                backup_skill_dir $clawhub_path "$skill_name\_clawhub"
                backup_skill_dir $git_path "$skill_name\_git"
            }
            set sync_proc [expr {$direction eq "to-git" ? "sync_to_git" : "sync_to_clawhub"}]
            if {[catch {uplevel 1 [list $sync_proc $skill_name $dry_run]} result] || !$result} {
                log "Failed to sync $skill_name to [expr {$direction eq \"to-git\" ? \"Git\" : \"ClawHub\"}] after content diff" "ERROR"
                return "error"
            }
            if {!$dry_run && $direction eq "to-git"} {
                cd $git_path
                exec -- git add . >@ stdout 2>@ stderr
                set timestamp [clock format [clock seconds] -format "%Y-%m-%d %H:%M"]
                exec -- git commit -m "Sync from ClawHub content diff: $timestamp" >@ stdout 2>@ stderr
            }
            return [expr {$direction eq "to-git" ? "updated_git" : "updated_clawhub"}]
        } else {
            log "Content is identical for: $skill_name"
            return "no_change"
        }
    }

    return "no_change"
}

# Hauptfunktion des Sync-Agents
proc main {dry_run} {
    log "=== ClawHub ↔ Git Sync Agent gestartet ==="

    set state [load_state]
    set all_skills [get_all_skills]
    log "Gefundene Skills: [llength $all_skills]"

    set results [dict create \
        synced_to_git {} \
        synced_to_clawhub {} \
        updated_git {} \
        updated_clawhub {} \
        no_change {} \
        errors {}]

    foreach skill [lsort $all_skills] {
        if {[catch {
            set result [sync_skill_bidirectional $skill $dry_run]
            dict lappend results $result $skill
        } err]} {
            log "ERROR syncing $skill: $err" "ERROR"
            dict lappend results errors $skill
        }
    }

    # Zusammenfassung
    log "\n=== SYNC ZUSAMMENFASSUNG ==="
    foreach type {synced_to_git synced_to_clawhub updated_git updated_clawhub no_change errors} {
        set list [dict get $results $type]
        log "$type: [llength $list] - $list"
    }

    # Ein Dry-Run bleibt vollständig nicht-mutierend (abgesehen vom Audit-Log).
    if {!$dry_run} {
        set history [dict get $state sync_history]
        dict set entry timestamp [clock format [clock seconds] -format "%Y-%m-%dT%H:%M:%S"]
        dict set entry results $results
        lappend history $entry
        # Nur letzte 100 Einträge behalten
        set history [lrange $history [expr {[llength $history] - 100}] end]
        dict set state sync_history $history
        save_state $state
    }

    log "=== Sync Agent beendet ===\n"
}

# Argumente verarbeiten
set DRY_RUN 0
for {set i 0} {$i < $argc} {incr i} {
    set arg [lindex $argv $i]
    if {$arg eq "--dry-run"} {
        set DRY_RUN 1
    }
}

main $DRY_RUN
