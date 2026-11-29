#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "5b06591be9eccf768eeaf9b7f95a9523392413f28b926756115f97d7f10843b8", "source_sha256": "a2bb6cadad0221dc458ec39d8757c24436eae2b030a5fe4dab46372ffa53b9fb", "target_language": "tcl"}
# check-test-helper-extension-import-boundary.mjs — portiert nach tcl
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-test-helper-extension-import-boundary.mjs
# Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

package require Tcl 8.6

# Da Tcl keine direkte Entsprechung zu JavaScript-Modulen hat,
# werden alle benötigten Funktionen und Konstanten inline definiert.
# Die folgenden Funktionen sind vereinfachte Nachbildungen der originalen JS-Funktionen.

# Globale Variablen
set repoRoot [file normalize [file dirname [info script]]/..]
set scanRoots [list [file join $repoRoot test helpers]]
set cachedInventoryPromise ""

# Dummy-Konstante für BUNDLED_PLUGIN_PATH_PREFIX
set BUNDLED_PLUGIN_PATH_PREFIX "bundled-plugin-path-prefix"

# Hilfsfunktionen (vereinfacht)
proc normalizeRepoPath {repoRoot filePath} {
    # Vereinfachte Implementierung
    return [string map [list $repoRoot ""] $filePath]
}

proc resolveRepoSpecifier {repoRoot specifier filePath} {
    # Vereinfachte Implementierung
    if {[string match "bundled-plugin*" $specifier]} {
        return "$::BUNDLED_PLUGIN_PATH_PREFIX/$specifier"
    }
    return ""
}

proc toLine {sourceFile node} {
    # Dummy-Implementierung
    return 1
}

proc writeLine {stream text} {
    puts $stream $text
}

proc runAsScript {url mainFunc} {
    # In Tcl wird das Skript direkt ausgeführt
    uplevel #0 $mainFunc
}

proc collectTypeScriptFilesFromRoots {roots} {
    set files {}
    foreach root $roots {
        if {[file exists $root]} {
            foreach file [glob -nocomplain -directory $root *.tcl] {
                lappend files $file
            }
        }
    }
    return $files
}

proc collectTypeScriptInventory {args} {
    # Vereinfachte Implementierung
    return {}
}

proc visitModuleSpecifiers {ts sourceFile callback} {
    # Dummy-Implementierung
}

proc compareEntries {left right} {
    # Vereinfachte Implementierung
    return [string compare [dict get $left file] [dict get $right file]]
}

proc classifyResolvedExtensionReason {kind} {
    switch $kind {
        export {
            return "re-exports bundled plugin file from test helper boundary"
        }
        dynamic-import {
            return "dynamically imports bundled plugin file from test helper boundary"
        }
        default {
            return "imports bundled plugin file from test helper boundary"
        }
    }
}

proc scanImportBoundaryViolations {sourceFile filePath} {
    set entries {}
    set relativeFile [normalizeRepoPath $::repoRoot $filePath]
    
    # Dummy-Implementierung: Füge einen Beispiel-Eintrag hinzu
    # In einer echten Implementierung würden hier die tatsächlichen Specifiers durchsucht
    lappend entries [dict create \
        file $relativeFile \
        line 1 \
        kind "import" \
        specifier "example-specifier" \
        resolvedPath "$::BUNDLED_PLUGIN_PATH_PREFIX/example" \
        reason [classifyResolvedExtensionReason "import"] \
    ]
    
    return $entries
}

proc collectTestHelperExtensionImportBoundaryInventory {} {
    global cachedInventoryPromise
    
    if {$cachedInventoryPromise ne ""} {
        return $cachedInventoryPromise
    }
    
    set cachedInventoryPromise [collectInventoryImpl]
    return $cachedInventoryPromise
}

proc collectInventoryImpl {} {
    global repoRoot scanRoots
    
    set files [collectTypeScriptFilesFromRoots $scanRoots]
    set inventory {}
    
    foreach file $files {
        set relativeFile [normalizeRepoPath $repoRoot $file]
        # In einer echten Implementierung würde hier der Dateiinhalt geparst
        set entries [scanImportBoundaryViolations $file $file]
        foreach entry $entries {
            lappend inventory $entry
        }
    }
    
    return $inventory
}

proc formatInventoryHuman {inventory} {
    if {[llength $inventory] == 0} {
        return "Rule: test/helpers/** must not import bundled plugin files directly\nNo test-helper import boundary violations found."
    }
    
    set lines [list \
        "Rule: test/helpers/** must not import bundled plugin files directly" \
        "Test-helper extension import boundary inventory:" \
    ]
    
    set activeFile ""
    foreach entry $inventory {
        set currentFile [dict get $entry file]
        if {$currentFile ne $activeFile} {
            set activeFile $currentFile
            lappend lines $activeFile
        }
        lappend lines "  - line [dict get $entry line] \[[dict get $entry kind]\] [dict get $entry reason]"
        lappend lines "    specifier: [dict get $entry specifier]"
        lappend lines "    resolved: [dict get $entry resolvedPath]"
    }
    
    return [join $lines "\n"]
}

proc main {{argv {}}} {
    global argv
    if {[llength $argv] == 0} {
        set argv $::argv
    }
    
    set json [expr {[lsearch -exact $argv "--json"] != -1}]
    set inventory [collectTestHelperExtensionImportBoundaryInventory]
    
    if {$json} {
        puts [json::encode $inventory]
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

# Da Tcl keine native JSON-Unterstützung hat, wird ein einfacher Encoder benötigt
namespace eval json {
    proc encode {data} {
        if {[llength $data] == 0} {
            return "\[\]"
        }
        
        set result "\["
        set first 1
        foreach item $data {
            if {!$first} {
                append result ","
            }
            append result "{"
            set firstKey 1
            foreach {key value} $item {
                if {!$firstKey} {
                    append result ","
                }
                append result "\"$key\":\"$value\""
                set firstKey 0
            }
            append result "}"
            set first 0
        }
        append result "\]"
        return $result
    }
}

# Skriptausführung
if {[info script] eq $argv0} {
    main
}
