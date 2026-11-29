#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "e525d819b2d3936369b823d23fd07d2dae1c57bafb8bc923197f83848c922fb9", "source_sha256": "85597ef1ef098f52d77d29971a1d5a46413acf4626a4082cb0d9737d56a44733", "target_language": "tcl"}
# check-plugin-sdk-subpath-exports.mjs — portiert nach tcl
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-plugin-sdk-subpath-exports.mjs
# Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

package require json
package require json::write

# Utility functions
proc normalizeRepoPath {repoRoot filePath} {
    set relative [file join {*}[lrange [file split [file normalize $filePath]] [llength [file split $repoRoot]] end]]
    return [string map {\\ /} $relative]
}

proc toLine {sourceFile nodePos} {
    # Simplified line calculation based on position
    set lines [split $sourceFile \n]
    set pos 0
    set lineNum 1
    foreach line $lines {
        incr pos [expr {[string length $line] + 1}]
        if {$pos > $nodePos} {
            return $lineNum
        }
        incr lineNum
    }
    return $lineNum
}

proc visitModuleSpecifiers {sourceFile callback} {
    # This is a simplified parser that mimics visiting import/export specifiers
    set lines [split $sourceFile \n]
    set lineNum 0
    foreach line $lines {
        incr lineNum
        # Match import statements like: import ... from "openclaw/plugin-sdk/..."
        if {[regexp {from\s+["']openclaw/plugin-sdk/([^"']+)["']} $line match subpath]} {
            uplevel #0 $callback [list import $match $lineNum]
        }
        # Match dynamic imports like: import("openclaw/plugin-sdk/...")
        if {[regexp {import\(\s*["']openclaw/plugin-sdk/([^"']+)["']\s*\)} $line match subpath]} {
            uplevel #0 $callback [list dynamic-import $match $lineNum]
        }
        # Match export statements like: export ... from "openclaw/plugin-sdk/..."
        if {[regexp {export\s+.*from\s+["']openclaw/plugin-sdk/([^"']+)["']} $line match subpath]} {
            uplevel #0 $callback [list export $match $lineNum]
        }
    }
}

proc readPackageExports {repoRoot} {
    set packageJsonPath [file join $repoRoot package.json]
    if {![file exists $packageJsonPath]} {
        error "package.json not found at $packageJsonPath"
    }
    set fd [open $packageJsonPath r]
    set packageJson [json::json2dict [read $fd]]
    close $fd

    set exportsSet [dict create]
    if {[dict exists $packageJson exports]} {
        set exportsDict [dict get $packageJson exports]
        dict for {key value} $exportsDict {
            if {[string match "./plugin-sdk/*" $key]} {
                set subpath [string range $key [string length "./plugin-sdk/"] end]
                dict set exportsSet $subpath 1
            }
        }
    }
    return $exportsSet
}

proc readEntrypoints {repoRoot} {
    set entrypointsPath [file join $repoRoot scripts lib plugin-sdk-entrypoints.json]
    if {![file exists $entrypointsPath]} {
        error "plugin-sdk-entrypoints.json not found at $entrypointsPath"
    }
    set fd [open $entrypointsPath r]
    set entrypointsList [json::json2dict [read $fd]]
    close $fd

    set entrypointsSet [dict create]
    foreach entry $entrypointsList {
        if {$entry ne "index"} {
            dict set entrypointsSet $entry 1
        }
    }
    return $entrypointsSet
}

proc parsePluginSdkSubpath {specifier} {
    if {[string match "openclaw/plugin-sdk/*" $specifier]} {
        set subpath [string range $specifier [string length "openclaw/plugin-sdk/"] end]
        return $subpath
    }
    return ""
}

proc compareEntries {left right} {
    set fileCmp [string compare [dict get $left file] [dict get $right file]]
    if {$fileCmp != 0} {return $fileCmp}
    
    set lineCmp [expr {[dict get $left line] - [dict get $right line]}]
    if {$lineCmp != 0} {return $lineCmp}
    
    set kindCmp [string compare [dict get $left kind] [dict get $right kind]]
    if {$kindCmp != 0} {return $kindCmp}
    
    set specifierCmp [string compare [dict get $left specifier] [dict get $right specifier]]
    if {$specifierCmp != 0} {return $specifierCmp}
    
    return [string compare [dict get $left subpath] [dict get $right subpath]]
}

proc collectTypeScriptFilesFromRoots {scanRoots} {
    set files {}
    foreach root $scanRoots {
        if {[file isdirectory $root]} {
            foreach file [glob -nocomplain -dir $root *.ts *.tsx] {
                lappend files $file
            }
        }
    }
    return $files
}

proc resolveSourceRoots {repoRoot roots} {
    set resolved {}
    foreach root $roots {
        lappend resolved [file join $repoRoot $root]
    }
    return $resolved
}

proc collectViolations {repoRoot scanRoots} {
    set entrypoints [readEntrypoints $repoRoot]
    set exports [readPackageExports $repoRoot]
    set files [collectTypeScriptFilesFromRoots $scanRoots]
    
    # Sort files by normalized repo path
    set sortedFiles {}
    foreach f $files {
        lappend sortedFiles [list [normalizeRepoPath $repoRoot $f] $f]
    }
    set sortedFiles [lsort -index 0 $sortedFiles]
    set files {}
    foreach item $sortedFiles {
        lappend files [lindex $item 1]
    }

    set violations {}

    foreach filePath $files {
        set fd [open $filePath r]
        set sourceText [read $fd]
        close $fd

        proc pushViolation {kind specifier lineNum filePath repoRoot entrypoints exports} {
            upvar violations violations
            set subpath [parsePluginSdkSubpath $specifier]
            if {$subpath eq ""} {
                return
            }

            set missingFrom {}
            if {![dict exists $entrypoints $subpath]} {
                lappend missingFrom "scripts/lib/plugin-sdk-entrypoints.json"
            }
            if {![dict exists $exports $subpath]} {
                lappend missingFrom "package.json exports"
            }
            if {[llength $missingFrom] == 0} {
                return
            }

            lappend violations [dict create \
                file [normalizeRepoPath $repoRoot $filePath] \
                line $lineNum \
                kind $kind \
                specifier $specifier \
                subpath $subpath \
                missingFrom $missingFrom]
        }

        visitModuleSpecifiers $sourceText [list pushViolation $filePath $repoRoot $entrypoints $exports]
    }

    # Sort violations using custom comparison
    set sortedViolations {}
    foreach v $violations {
        lappend sortedViolations [list [dict get $v file] $v]
    }
    set sortedViolations [lsort -index 0 $sortedViolations]
    set result {}
    foreach item $sortedViolations {
        lappend result [lindex $item 1]
    }
    return $result
}

proc main {} {
    set scriptDir [file dirname [info script]]
    set repoRoot [file normalize [file join $scriptDir ..]]
    set scanRoots [resolveSourceRoots $repoRoot [list src extensions scripts test]]

    if {[catch {collectViolations $repoRoot $scanRoots} violations]} {
        puts stderr $violations
        exit 1
    }

    if {[llength $violations] == 0} {
        puts "OK: all referenced openclaw/plugin-sdk/<subpath> imports are exported."
        return
    }

    puts stderr "Rule: every referenced openclaw/plugin-sdk/<subpath> must exist in the public package exports."
    foreach violation $violations {
        set missingStr [join [dict get $violation missingFrom] " and "]
        puts stderr "- [dict get $violation file]:[dict get $violation line] \[[dict get $violation kind]\] [dict get $violation specifier] missing from $missingStr"
    }
    exit 1
}

if {[info exists argv0] && [file tail $argv0] eq [file tail [info script]]} {
    if {[catch main err]} {
        puts stderr $err
        exit 1
    }
}
