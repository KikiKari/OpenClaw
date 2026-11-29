#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "777f64191407513404bcc0113b00c55229fb1b28fc002a5edb5968b642c76c15", "source_sha256": "d9b4e806d025bc9d96c1d35eaaa712797b2788ab6927208d35b4aae6eb4ee453", "target_language": "tcl"}
# check-plugin-extension-import-boundary.mjs — portiert nach tcl
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-plugin-extension-import-boundary.mjs
# Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

package require Tcl 8.6
package require json
package require fileutil

# Globale Variablen
set repoRoot [file normalize [file dirname [info script]]/..]
set scanRoots [list [file join $repoRoot src plugins]]
set baselinePath [file join $repoRoot test fixtures plugin-extension-import-boundary-inventory.json]

# Caches für Inventar
array set cachedInventory {}
array set cachedExpectedInventory {}

# Sets für Web Search Provider
array set bundledWebSearchProviders {}
foreach item {brave firecrawl gemini grok kimi perplexity} {
    set bundledWebSearchProviders($item) 1
}
array set bundledWebSearchPluginIds {}
foreach item {brave firecrawl google moonshot perplexity xai} {
    set bundledWebSearchPluginIds($item) 1
}

proc compareEntries {left right} {
    global repoRoot
    set leftFile [normalizeRepoPath $repoRoot [dict get $left file]]
    set rightFile [normalizeRepoPath $repoRoot [dict get $right file]]
    
    set cmp [string compare $leftFile $rightFile]
    if {$cmp != 0} {return $cmp}
    
    set cmp [expr {[dict get $left line] - [dict get $right line]}]
    if {$cmp != 0} {return $cmp}
    
    set cmp [string compare [dict get $left kind] [dict get $right kind]]
    if {$cmp != 0} {return $cmp}
    
    set cmp [string compare [dict get $left specifier] [dict get $right specifier]]
    if {$cmp != 0} {return $cmp}
    
    return [string compare [dict get $left reason] [dict get $right reason]]
}

proc classifyResolvedExtensionReason {kind resolvedPath} {
    switch $kind {
        export {set verb "re-exports"}
        dynamic-import {set verb "dynamically imports"}
        default {set verb "imports"}
    }
    
    if {[regexp {^extensions/[^/]+/src/} $resolvedPath]} {
        return "$verb extension implementation from src/plugins"
    }
    if {[regexp {^extensions/[^/]+/index\.[^/]+$} $resolvedPath]} {
        return "$verb extension entrypoint from src/plugins"
    }
    return "$verb extension-owned file from src/plugins"
}

proc pushEntry {entries_var entry} {
    upvar $entries_var entries
    lappend entries $entry
}

proc scanImportBoundaryViolations {sourceFile filePath} {
    global repoRoot BUNDLED_PLUGIN_PATH_PREFIX
    
    set entries {}
    set relativeFile [normalizeRepoPath $repoRoot $filePath]
    
    # Diese Funktion simuliert das Parsen von TypeScript-Dateien
    # In einer echten Implementierung würde hier ein AST-Parsing stattfinden
    set content [readFile $filePath]
    
    # Suche nach Import-Anweisungen (vereinfachte Regex-Version)
    foreach {line_num line} [enumerateLines $content] {
        if {[regexp {from\s+["']([^"']*)["']} $line match specifier]} {
            set resolvedPath [resolveRepoSpecifier $repoRoot $specifier $filePath]
            if {[info exists ::BUNDLED_PLUGIN_PATH_PREFIX] && 
                [string first $::BUNDLED_PLUGIN_PATH_PREFIX $resolvedPath] == 0} {
                
                set entry [dict create \
                    file $relativeFile \
                    line $line_num \
                    kind import \
                    specifier $specifier \
                    resolvedPath $resolvedPath \
                    reason [classifyResolvedExtensionReason import $resolvedPath] \
                ]
                pushEntry entries $entry
            }
        }
    }
    
    return $entries
}

proc scanWebSearchRegistrySmells {sourceFile filePath} {
    global repoRoot bundledWebSearchProviders bundledWebSearchPluginIds
    
    set relativeFile [normalizeRepoPath $repoRoot $filePath]
    if {$relativeFile ne "src/plugins/web-search-providers.ts"} {
        return {}
    }
    
    set entries {}
    set content [readFile $filePath]
    
    foreach {line_num line} [enumerateLines $content] {
        if {[string first "web-search-plugin-factory.js" $line] >= 0} {
            set entry [dict create \
                file $relativeFile \
                line $line_num \
                kind registry-smell \
                specifier "../agents/tools/web-search-plugin-factory.js" \
                resolvedPath "src/agents/tools/web-search-plugin-factory.js" \
                reason "imports core-owned web search provider factory into plugin registry" \
            ]
            pushEntry entries $entry
        }
        
        if {[regexp {pluginId:\s*"([^"]+)"} $line match pluginId]} {
            if {[info exists bundledWebSearchPluginIds($pluginId)]} {
                set entry [dict create \
                    file $relativeFile \
                    line $line_num \
                    kind registry-smell \
                    specifier $pluginId \
                    resolvedPath $relativeFile \
                    reason "hardcodes bundled web search plugin ownership in core registry" \
                ]
                pushEntry entries $entry
            }
        }
        
        if {[regexp {id:\s*"([^"]+)"} $line match id]} {
            if {[info exists bundledWebSearchProviders($id)]} {
                set entry [dict create \
                    file $relativeFile \
                    line $line_num \
                    kind registry-smell \
                    specifier $id \
                    resolvedPath $relativeFile \
                    reason "hardcodes bundled web search provider metadata in core registry" \
                ]
                pushEntry entries $entry
            }
        }
    }
    
    return $entries
}

proc shouldSkipFile {filePath} {
    global repoRoot
    
    set relativeFile [normalizeRepoPath $repoRoot $filePath]
    if {$relativeFile eq "src/plugins/bundled-web-search-registry.ts"} {
        return 1
    }
    if {[string first "src/plugins/contracts/" $relativeFile] == 0} {
        return 1
    }
    if {[regexp {^src/plugins/runtime/runtime-[^/]+-contract\.[cm]?[jt]s$} $relativeFile]} {
        return 1
    }
    return 0
}

proc collectPluginExtensionImportBoundaryInventory {} {
    global cachedInventory repoRoot scanRoots
    
    if {[info exists cachedInventory(result)]} {
        return $cachedInventory(result)
    }
    
    # Sammle TypeScript-Dateien
    set files {}
    foreach root $scanRoots {
        foreach file [glob -nocomplain -dir $root *.ts] {
            if {![shouldSkipFile $file]} {
                lappend files $file
            }
        }
    }
    
    # Sortiere Dateien
    set sorted_files {}
    foreach file $files {
        lappend sorted_files [list [normalizeRepoPath $repoRoot $file] $file]
    }
    set sorted_files [lsort -index 0 $sorted_files]
    
    set all_entries {}
    foreach item $sorted_files {
        set filePath [lindex $item 1]
        set sourceFile [readFile $filePath]
        
        set entries [concat \
            [scanImportBoundaryViolations $sourceFile $filePath] \
            [scanWebSearchRegistrySmells $sourceFile $filePath] \
        ]
        set all_entries [concat $all_entries $entries]
    }
    
    # Sortiere Einträge
    set sorted_entries {}
    foreach entry $all_entries {
        lappend sorted_entries [list [compareEntries $entry [dict create]] $entry]
    }
    set sorted_entries [lsort -index 0 -integer $sorted_entries]
    
    set result {}
    foreach item $sorted_entries {
        lappend result [lindex $item 1]
    }
    
    set cachedInventory(result) $result
    return $result
}

proc readExpectedInventory {} {
    global cachedExpectedInventory baselinePath
    
    if {[info exists cachedExpectedInventory(result)]} {
        return $cachedExpectedInventory(result)
    }
    
    set content [readFile $baselinePath]
    set result [json::json2dict $content]
    set cachedExpectedInventory(result) $result
    return $result
}

proc diffInventory {expected actual} {
    # Vereinfachte Differenzberechnung
    set expected_set {}
    foreach item $expected {
        dict set expected_set [dict get $item file]:[dict get $item line]:[dict get $item specifier] $item
    }
    
    set actual_set {}
    foreach item $actual {
        dict set actual_set [dict get $item file]:[dict get $item line]:[dict get $item specifier] $item
    }
    
    set missing {}
    set extra {}
    
    # Finde fehlende Einträge
    foreach key [dict keys $expected_set] {
        if {![dict exists $actual_set $key]} {
            lappend missing [dict get $expected_set $key]
        }
    }
    
    # Finde zusätzliche Einträge
    foreach key [dict keys $actual_set] {
        if {![dict exists $expected_set $key]} {
            lappend extra [dict get $actual_set $key]
        }
    }
    
    return [list missing $missing extra $extra]
}

proc formatInventoryHuman {inventory} {
    if {[llength $inventory] == 0} {
        return "Rule: src/plugins/** must not import bundled plugin files\nNo plugin import boundary violations found."
    }
    
    set lines [list \
        "Rule: src/plugins/** must not import bundled plugin files" \
        "Plugin extension import boundary inventory:" \
    ]
    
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

proc formatEntry {entry} {
    return "[dict get $entry file]:[dict get $entry line] \[[dict get $entry kind]\] [dict get $entry reason] ([dict get $entry specifier] -> [dict get $entry resolvedPath])"
}

proc runPluginExtensionImportBoundaryCheck {{argv {}} {io ""}} {
    # Sammle aktuelles Inventar
    set actual [collectPluginExtensionImportBoundaryInventory]
    
    # Lese erwartetes Inventar
    set expected [readExpectedInventory]
    
    # Berechne Unterschiede
    set diff_result [diffInventory $expected $actual]
    set missing [dict get $diff_result missing]
    set extra [dict get $diff_result extra]
    
    # Prüfe auf Abweichungen
    if {[llength $missing] > 0 || [llength $extra] > 0} {
        puts "Found differences in plugin extension import boundary:"
        if {[llength $missing] > 0} {
            puts "Missing entries:"
            foreach entry $missing {
                puts "  [formatEntry $entry]"
            }
        }
        if {[llength $extra] > 0} {
            puts "Extra entries:"
            foreach entry $extra {
                puts "  [formatEntry $entry]"
            }
        }
        return 1
    } else {
        puts [formatInventoryHuman $actual]
        return 0
    }
}

proc main {{argv {}} {io ""}} {
    set exitCode [runPluginExtensionImportBoundaryCheck $argv $io]
    if {$io eq "" && $exitCode != 0} {
        exit $exitCode
    }
    return $exitCode
}

# Hilfsfunktionen
proc readFile {path} {
    set fp [open $path r]
    set content [read $fp]
    close $fp
    return $content
}

proc normalizeRepoPath {repoRoot filePath} {
    # Entferne das Repo-Root-Prefix
    set normalized [string range $filePath [string length $repoRoot]+1 end]
    return [string map {\\ /} $normalized]
}

proc resolveRepoSpecifier {repoRoot specifier filePath} {
    # Vereinfachte Implementierung
    if {[string first "." $specifier] == 0} {
        # Relativer Pfad
        set dir [file dirname $filePath]
        set resolved [file join $dir $specifier]
        return [normalizeRepoPath $repoRoot $resolved]
    } else {
        # Absoluter Pfad innerhalb des Repos
        return $specifier
    }
}

proc enumerateLines {content} {
    set lines [split $content "\n"]
    set result {}
    set i 1
    foreach line $lines {
        lappend result [list $i $line]
        incr i
    }
    return $result
}

# Setze globale Konstanten
set BUNDLED_PLUGIN_PATH_PREFIX "bundled-plugins"

# Führe Hauptprogramm aus, wenn direkt aufgerufen
if {[info script] eq $argv0} {
    main $argv
}
