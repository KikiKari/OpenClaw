#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "0734269207238397ea05006b71502ae0a1b4e6eae5e22483a10afbbda235eb98", "source_sha256": "c47ace2bc6f762788a05d3adebd1d6a0eab97a57ad4d2b2994bb12d1c4c07dd0", "target_language": "tcl"}
# check-web-search-provider-boundaries.mjs — portiert nach tcl
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-web-search-provider-boundaries.mjs
# Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

package require json
package require fileutil

# Define repository root and baseline path
set repoRoot [file normalize [file join [file dirname [info script]] ..]]
set baselinePath [file join $repoRoot test fixtures web-search-provider-boundary-inventory.json]

# Scan configuration
set scanRoots [list src]
set scanExtensions [dict create .ts {} .js {} .mjs {} .cjs {}]
set ignoredDirNames [dict create .artifacts {} .git {} .turbo {} build {} coverage {} dist {} extensions {} node_modules {}]

# Provider mappings
array set bundledProviderPluginToSearchProvider {
    brave brave
    firecrawl firecrawl
    google gemini
    moonshot kimi
    perplexity perplexity
    xai grok
}

# Provider IDs
set providerIds [dict create brave {} firecrawl {} gemini {} grok {} kimi {} perplexity {} shared {}]

# Allowed generic files
set allowedGenericFiles [dict create \
    src/agents/tools/web-search.ts {} \
    src/commands/onboard-search.ts {} \
    src/plugins/bundled-web-search-registry.ts {} \
    src/secrets/runtime-web-tools.ts {} \
    src/web-search/runtime.ts {}]

# Ignored files
set ignoredFiles [dict create \
    src/config/config.web-search-provider.test.ts {} \
    src/plugins/contracts/loader.contract.test.ts {} \
    src/plugins/contracts/registry.contract.test.ts {} \
    src/plugins/web-search-providers.test.ts {} \
    src/secrets/runtime-web-tools.test.ts {}]

# Global inventory promise variable
set webSearchProviderInventoryPromise ""

proc compareInventoryEntries {left right} {
    set providerComparison [string compare [dict get $left provider] [dict get $right provider]]
    if {$providerComparison != 0} {
        return $providerComparison
    }
    
    set fileComparison [string compare [dict get $left file] [dict get $right file]]
    if {$fileComparison != 0} {
        return $fileComparison
    }
    
    set lineComparison [expr {[dict get $left line] - [dict get $right line]}]
    if {$lineComparison != 0} {
        return $lineComparison
    }
    
    return [string compare [dict get $left reason] [dict get $right reason]]
}

proc pushEntry {inventoryVar entry} {
    global providerIds
    
    set provider [dict get $entry provider]
    if {![dict exists $providerIds $provider]} {
        error "Unknown provider id in boundary inventory: $provider"
    }
    
    upvar $inventoryVar inventory
    lappend inventory $entry
}

proc scanWebSearchProviderRegistry {lines relativeFile inventoryVar} {
    global bundledProviderPluginToSearchProvider providerIds
    
    upvar $inventoryVar inventory
    
    set lineNumber 0
    foreach line $lines {
        incr lineNumber
        
        if {[string first "firecrawl-search-provider.js" $line] != -1} {
            set entry [dict create \
                provider shared \
                file $relativeFile \
                line $lineNumber \
                reason "imports extension web search provider implementation into core registry"]
            pushEntry inventory $entry
        }
        
        if {[string first "web-search-plugin-factory.js" $line] != -1} {
            set entry [dict create \
                provider shared \
                file $relativeFile \
                line $lineNumber \
                reason "imports shared web search provider registration helper into core registry"]
            pushEntry inventory $entry
        }
        
        if {[regexp {pluginId:\s*"([^"]+)"} $line match pluginId]} {
            if {[dict exists $bundledProviderPluginToSearchProvider $pluginId]} {
                set providerFromPlugin [dict get $bundledProviderPluginToSearchProvider $pluginId]
                set entry [dict create \
                    provider $providerFromPlugin \
                    file $relativeFile \
                    line $lineNumber \
                    reason "hardcodes bundled web search plugin ownership in core registry"]
                pushEntry inventory $entry
            }
        }
        
        if {[regexp {id:\s*"(brave|firecrawl|gemini|grok|kimi|perplexity)"} $line match providerId]} {
            set entry [dict create \
                provider $providerId \
                file $relativeFile \
                line $lineNumber \
                reason "hardcodes bundled web search provider id in core registry"]
            pushEntry inventory $entry
        }
    }
}

proc scanGenericCoreImports {lines relativeFile inventoryVar} {
    global allowedGenericFiles
    
    upvar $inventoryVar inventory
    
    if {[dict exists $allowedGenericFiles $relativeFile]} {
        return
    }
    
    set lineNumber 0
    foreach line $lines {
        incr lineNumber
        
        if {[string first "web-search-providers.js" $line] != -1} {
            set entry [dict create \
                provider shared \
                file $relativeFile \
                line $lineNumber \
                reason "imports bundled web search registry outside allowed generic plumbing"]
            pushEntry inventory $entry
        }
        
        if {[string first "web-search-plugin-factory.js" $line] != -1} {
            set entry [dict create \
                provider shared \
                file $relativeFile \
                line $lineNumber \
                reason "imports web search provider registration helper outside extensions"]
            pushEntry inventory $entry
        }
    }
}

proc collectSourceFileContents {args} {
    global repoRoot scanRoots scanExtensions ignoredDirNames
    
    array set options $args
    
    set repoRoot [dict get options repoRoot]
    set scanRoots [dict get options scanRoots]
    set scanExtensions [dict get options scanExtensions]
    set ignoredDirNames [dict get options ignoredDirNames]
    
    set result {}
    
    foreach scanRoot $scanRoots {
        set fullPath [file join $repoRoot $scanRoot]
        if {[file isdirectory $fullPath]} {
            foreach filePath [glob -nocomplain -dir $fullPath -types f *] {
                # Check if any parent directory is ignored
                set shouldIgnore 0
                set dirPath [file dirname $filePath]
                while {$dirPath ne $fullPath && $dirPath ne "/"} {
                    if {[dict exists $ignoredDirNames [file tail $dirPath]]} {
                        set shouldIgnore 1
                        break
                    }
                    set dirPath [file dirname $dirPath]
                }
                
                if {!$shouldIgnore} {
                    set ext [file extension $filePath]
                    if {[dict exists $scanExtensions $ext]} {
                        set relativeFile [file join $scanRoot [file tail $filePath]]
                        set content [readFileIfExists $filePath]
                        if {$content ne ""} {
                            lappend result [dict create relativeFile $relativeFile content $content]
                        }
                    }
                }
            }
        }
    }
    
    return $result
}

proc readFileIfExists {filename} {
    if {[file readable $filename]} {
        set fh [open $filename r]
        set content [read $fh]
        close $fh
        return $content
    }
    return ""
}

proc collectWebSearchProviderBoundaryInventory {} {
    global webSearchProviderInventoryPromise repoRoot scanRoots scanExtensions ignoredDirNames ignoredFiles allowedGenericFiles
    
    if {$webSearchProviderInventoryPromise eq ""} {
        set inventory {}
        
        set files [collectSourceFileContents \
            repoRoot $repoRoot \
            scanRoots $scanRoots \
            scanExtensions $scanExtensions \
            ignoredDirNames $ignoredDirNames]
        
        foreach fileInfo $files {
            set relativeFile [dict get $fileInfo relativeFile]
            set content [dict get $fileInfo content]
            
            if {[dict exists $ignoredFiles $relativeFile] || [string match "*.test.*" $relativeFile]} {
                continue
            }
            
            set lines [split $content "\n"]
            
            if {$relativeFile eq "src/plugins/web-search-providers.ts"} {
                scanWebSearchProviderRegistry $lines $relativeFile inventory
                continue
            }
            
            scanGenericCoreImports $lines $relativeFile inventory
        }
        
        # Sort inventory using custom comparison
        set sortedInventory {}
        foreach entry [lsort -command compareInventoryEntries $inventory] {
            lappend sortedInventory $entry
        }
        
        set webSearchProviderInventoryPromise $sortedInventory
    }
    
    return $webSearchProviderInventoryPromise
}

proc readExpectedInventory {} {
    global baselinePath
    
    if {[file exists $baselinePath]} {
        set fh [open $baselinePath r]
        set content [read $fh]
        close $fh
        return [json::json2dict $content]
    } else {
        return {}
    }
}

proc diffInventoryEntries {expected actual compareFunc} {
    set added {}
    set removed {}
    
    # Convert lists to dictionaries for easier lookup
    set expectedDict {}
    foreach item $expected {
        dict set expectedDict [dict get $item provider],[dict get $item file],[dict get $item line] $item
    }
    
    set actualDict {}
    foreach item $actual {
        dict set actualDict [dict get $item provider],[dict get $item file],[dict get $item line] $item
    }
    
    # Find added entries (in actual but not in expected)
    foreach key [dict keys $actualDict] {
        if {![dict exists $expectedDict $key]} {
            lappend added [dict get $actualDict $key]
        }
    }
    
    # Find removed entries (in expected but not in actual)
    foreach key [dict keys $expectedDict] {
        if {![dict exists $actualDict $key]} {
            lappend removed [dict get $expectedDict $key]
        }
    }
    
    return [list added $added removed $removed]
}

proc diffInventory {expected actual} {
    return [diffInventoryEntries $expected $actual compareInventoryEntries]
}

proc formatInventoryHuman {inventory} {
    if {[llength $inventory] == 0} {
        return "No web search provider boundary inventory entries found."
    }
    
    set lines [list "Web search provider boundary inventory:"]
    set activeProvider ""
    
    foreach entry $inventory {
        set provider [dict get $entry provider]
        if {$provider ne $activeProvider} {
            set activeProvider $provider
            lappend lines "${provider}:"
        }
        lappend lines "  - [dict get $entry file]:[dict get $entry line] [dict get $entry reason]"
    }
    
    return [join $lines "\n"]
}

proc formatEntry {entry} {
    return "[dict get $entry provider] [dict get $entry file]:[dict get $entry line] [dict get $entry reason]"
}

proc runBaselineInventoryCheck {options} {
    set collectActual [dict get $options collectActual]
    set readExpected [dict get $options readExpected]
    set diffInventory [dict get $options diffInventory]
    set formatInventoryHuman [dict get $options formatInventoryHuman]
    set formatEntry [dict get $options formatEntry]
    
    set expected [$readExpected]
    set actual [$collectActual]
    set diffs [$diffInventory $expected $actual]
    
    set added [dict get $diffs added]
    set removed [dict get $diffs removed]
    
    set hasDiffs 0
    
    if {[llength $added] > 0} {
        puts "Added entries:"
        foreach entry $added {
            puts "  [+][eval $formatEntry {$entry}]"
        }
        set hasDiffs 1
    }
    
    if {[llength $removed] > 0} {
        puts "Removed entries:"
        foreach entry $removed {
            puts "  [-][eval $formatEntry {$entry}]"
        }
        set hasDiffs 1
    }
    
    if {$hasDiffs} {
        puts ""
        puts "To update the baseline, run this script with --update-baseline"
        return 1
    } else {
        puts [$formatInventoryHuman $actual]
        return 0
    }
}

proc runWebSearchProviderBoundaryCheck {{argv ""}} {
    set updateBaseline 0
    
    # Parse arguments
    foreach arg $argv {
        if {$arg eq "--update-baseline"} {
            set updateBaseline 1
        }
    }
    
    if {$updateBaseline} {
        global baselinePath
        set inventory [collectWebSearchProviderBoundaryInventory]
        set fh [open $baselinePath w]
        puts $fh [json::dict2json $inventory]
        close $fh
        puts "Updated baseline at $baselinePath"
        return 0
    } else {
        return [runBaselineInventoryCheck [dict create \
            collectActual collectWebSearchProviderBoundaryInventory \
            readExpected readExpectedInventory \
            diffInventory diffInventory \
            formatInventoryHuman formatInventoryHuman \
            formatEntry formatEntry]]
    }
}

proc main {{argv ""}} {
    set exitCode [runWebSearchProviderBoundaryCheck $argv]
    if {$exitCode != 0} {
        exit $exitCode
    }
    return $exitCode
}

# Run as script if called directly
if {[info script] eq $argv0} {
    main $argv
}
