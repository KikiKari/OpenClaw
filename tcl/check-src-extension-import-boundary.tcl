#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "335c71d80e64657b1912114a243ff5571c214b08b5d60f931390c8d6d265ef9a", "source_sha256": "43893da7a369d263cc790a04340e3ed1d70cb88ee6d81cdd172ddcdedb8ac1d2", "target_language": "tcl"}
# check-src-extension-import-boundary.mjs — portiert nach tcl
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-src-extension-import-boundary.mjs
# Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

package require Tcl 8.6

# Globale Variablen
set repoRoot [file normalize [file dirname [file dirname [info script]]]]
set scanRoots [list [file join $repoRoot src]]
set cachedInventoryPromise ""

# Hilfsfunktionen
proc compareEntries {left right} {
    set fileComp [string compare [dict get $left file] [dict get $right file]]
    if {$fileComp != 0} {return $fileComp}
    
    set lineComp [expr {[dict get $left line] - [dict get $right line]}]
    if {$lineComp != 0} {return $lineComp}
    
    set kindComp [string compare [dict get $left kind] [dict get $right kind]]
    if {$kindComp != 0} {return $kindComp}
    
    return [string compare [dict get $left specifier] [dict get $right specifier]]
}

proc classifyResolvedExtensionReason {kind} {
    switch $kind {
        export {
            return "re-exports bundled plugin file from src boundary"
        }
        dynamic-import {
            return "dynamically imports bundled plugin file from src boundary"
        }
        default {
            return "imports bundled plugin file from src boundary"
        }
    }
}

proc shouldSkipFile {filePath repoRoot} {
    set relativeFile [normalizeRepoPath $repoRoot $filePath]
    return [expr {
        [string match "*.test.ts" $relativeFile] ||
        [string match "*.test.tsx" $relativeFile] ||
        [string match "*.e2e.test.ts" $relativeFile] ||
        [string match "*.e2e.test.tsx" $relativeFile]
    }]
}

proc shouldParseSource {source} {
    global BUNDLED_PLUGIN_PATH_PREFIX
    return [string first $BUNDLED_PLUGIN_PATH_PREFIX $source] != -1
}

proc normalizeRepoPath {repoRoot filePath} {
    return [string range $filePath [string length $repoRoot] end]
}

proc resolveRepoSpecifier {repoRoot specifier filePath} {
    # Vereinfachte Implementierung - in echter Anwendung komplexer
    if {[string first "./" $specifier] == 0} {
        set dir [file dirname $filePath]
        set resolved [file join $dir $specifier]
        return [normalizeRepoPath $repoRoot $resolved]
    }
    return $specifier
}

proc scanImportBoundaryViolations {sourceFile filePath repoRoot} {
    global BUNDLED_PLUGIN_PATH_PREFIX
    set entries [list]
    set relativeFile [normalizeRepoPath $repoRoot $filePath]
    
    # Diese Funktion simuliert das Parsen von TypeScript-Dateien
    # In einer echten Implementierung würde hier ein AST-Parsing erfolgen
    
    # Beispiel für gefundene Importe (simuliert)
    set lines [split $sourceFile "\n"]
    set lineNum 0
    foreach line $lines {
        incr lineNum
        if {[regexp {from\s+["']([^"']*)["']} $line -> specifier]} {
            if {[string first $BUNDLED_PLUGIN_PATH_PREFIX $specifier] == 0} {
                lappend entries [dict create \
                    file $relativeFile \
                    line $lineNum \
                    kind import \
                    specifier $specifier \
                    resolvedPath $specifier \
                    reason [classifyResolvedExtensionReason import]]
            }
        }
    }
    
    return $entries
}

proc collectTypeScriptFilesFromRoots {roots} {
    set files [list]
    foreach root $roots {
        if {[file exists $root]} {
            foreach file [glob -directory $root -types f *.ts *.tsx] {
                lappend files $file
            }
        }
    }
    return $files
}

proc collectTypeScriptInventory {args} {
    upvar ts ts files files compareEntries compareEntries collectEntries collectEntries shouldParseSource shouldParseSource
    
    set allEntries [list]
    foreach filePath $files {
        # Lies den Dateiinhalt
        if {[catch {open $filePath r} fh]} {
            continue
        }
        set content [read $fh]
        close $fh
        
        if {[shouldParseSource $content]} {
            set entries [collectEntries $content $filePath]
            set allEntries [concat $allEntries $entries]
        }
    }
    
    # Sortiere die Einträge
    set sortedEntries [lsort -command compareEntries $allEntries]
    return $sortedEntries
}

proc collectSrcExtensionImportBoundaryInventory {repoRoot scanRoots} {
    global cachedInventoryPromise
    
    if {$cachedInventoryPromise ne ""} {
        return $cachedInventoryPromise
    }
    
    set files [collectTypeScriptFilesFromRoots $scanRoots]
    set filteredFiles [list]
    foreach filePath $files {
        if {![shouldSkipFile $filePath $repoRoot]} {
            lappend filteredFiles $filePath
        }
    }
    
    # Sortiere nach relativen Pfaden
    set sortedFiles [list]
    foreach filePath $filteredFiles {
        lappend sortedFiles [list [normalizeRepoPath $repoRoot $filePath] $filePath]
    }
    set sortedFiles [lsort -index 0 $sortedFiles]
    
    set finalFiles [list]
    foreach item $sortedFiles {
        lappend finalFiles [lindex $item 1]
    }
    
    set result [collectTypeScriptInventory \
        ts {} \
        files $finalFiles \
        compareEntries compareEntries \
        collectEntries {scanImportBoundaryViolations} \
        shouldParseSource shouldParseSource]
    
    set cachedInventoryPromise $result
    return $result
}

proc formatInventoryHuman {inventory} {
    if {[llength $inventory] == 0} {
        return "Rule: production src/** must not import bundled plugin files\nNo src import boundary violations found."
    }
    
    set lines [list \
        "Rule: production src/** must not import bundled plugin files" \
        "Src extension import boundary inventory:"]
    
    set activeFile ""
    foreach entry $inventory {
        set file [dict get $entry file]
        if {$file ne $activeFile} {
            set activeFile $file
            lappend lines $activeFile
        }
        lappend lines "  - line [dict get $entry line] \[[dict get $entry kind]\] [dict get $entry reason]"
        lappend lines "    specifier: [dict get $entry specifier]"
        lappend lines "    resolved: [dict get $entry resolvedPath]"
    }
    
    return [join $lines "\n"]
}

proc writeLine {stream text} {
    puts $stream $text
}

proc main {argv} {
    global repoRoot scanRoots
    
    set json [expr {[lsearch -exact $argv "--json"] != -1}]
    
    set inventory [collectSrcExtensionImportBoundaryInventory $repoRoot $scanRoots]
    
    if {$json} {
        puts [::json::serialize $inventory]
    } else {
        puts [formatInventoryHuman $inventory]
        if {[llength $inventory] == 0} {
            puts "Boundary is clean."
        } else {
            puts "Boundary has violations."
        }
    }
    
    return [expr {[llength $inventory] == 0 ? 0 : 1}]
}

# Prüfe ob das Skript direkt ausgeführt wird
if {[info script] eq $argv0} {
    exit [main $argv]
}
