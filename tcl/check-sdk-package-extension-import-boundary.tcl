#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "75cdd36106e5dc979a9c11c98106e9a56989d20a9b330c5a61cd42e3f01cfc01", "source_sha256": "36769f4d9068a7dcc3e9eadc13797e636b9ff8e95177f59ed474f4c15952f4db", "target_language": "tcl"}
# check-sdk-package-extension-import-boundary.mjs — portiert nach tcl
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-sdk-package-extension-import-boundary.mjs
# Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

package require Tcl 8.6

# Stub implementation for Node.js path module
proc path_resolve {args} {
    # Simplified path resolution
    set result [join $args "/"]
    # Normalize path separators
    regsub -all {\\} $result "/" result
    # Remove double slashes
    regsub -all {//+} $result "/" result
    return $result
}

proc path_dirname {path} {
    # Extract directory part of path
    regexp {^(.*)/[^/]*$} $path -> dir
    return $dir
}

# Stub for fileURLToPath equivalent
proc fileURLToPath {url} {
    # Remove file:// prefix if present
    regsub {^file://} $url "" path
    return $path
}

# Constants
set BUNDLED_PLUGIN_PATH_PREFIX "./dist/"

# Utility functions
proc normalizeRepoPath {repoRoot filePath} {
    # Make path relative to repo root
    set normalized [string range $filePath [string length $repoRoot] end]
    if {[string index $normalized 0] eq "/"} {
        set normalized [string range $normalized 1 end]
    }
    return $normalized
}

proc resolveRepoSpecifier {repoRoot specifier filePath} {
    # Resolve specifier to actual path
    if {[string match ".*" $specifier]} {
        # Relative path resolution
        set baseDir [file dirname $filePath]
        set resolved [file join $baseDir $specifier]
        # Convert to repo-relative path
        return [normalizeRepoPath $repoRoot $resolved]
    } else {
        return $specifier
    }
}

proc toLine {sourceFile node} {
    # Return line number (stub implementation)
    return 1
}

proc writeLine {stream text} {
    puts $stream $text
}

# TypeScript AST traversal stubs
proc visitModuleSpecifiers {ts sourceFile callback} {
    # This would normally traverse the AST
    # For Tcl implementation, we'll simulate with regex on source
    # In a real implementation this would parse TypeScript properly
}

# File collection utilities
proc collectTypeScriptFilesFromRoots {scanRoots} {
    set files {}
    foreach root $scanRoots {
        # Recursively find .ts files
        if {[file exists $root]} {
            lappend files {*}[findTsFiles $root]
        }
    }
    return $files
}

proc findTsFiles {dir} {
    set result {}
    if {[catch {glob -directory $dir -types f *.ts} files]} {
        set files {}
    }
    foreach f $files {
        lappend result $f
    }
    
    # Recurse into subdirectories
    if {[catch {glob -directory $dir -types d *} dirs]} {
        set dirs {}
    }
    foreach d $dirs {
        lappend result {*}[findTsFiles $d]
    }
    
    return $result
}

proc resolveSourceRoots {repoRoot roots} {
    set resolved {}
    foreach root $roots {
        lappend resolved [file join $repoRoot $root]
    }
    return $resolved
}

# Main logic functions
proc compareEntries {left right} {
    set fileComp [string compare [dict get $left file] [dict get $right file]]
    if {$fileComp != 0} {
        return $fileComp
    }
    
    set lineComp [expr {[dict get $left line] - [dict get $right line]}]
    if {$lineComp != 0} {
        return $lineComp
    }
    
    set kindComp [string compare [dict get $left kind] [dict get $right kind]]
    if {$kindComp != 0} {
        return $kindComp
    }
    
    return [string compare [dict get $left specifier] [dict get $right specifier]]
}

proc classifyResolvedExtensionReason {kind} {
    switch $kind {
        "export" {
            return "re-exports bundled plugin file from sdk/package boundary"
        }
        "dynamic-import" {
            return "dynamically imports bundled plugin file from sdk/package boundary"
        }
        default {
            return "imports bundled plugin file from sdk/package boundary"
        }
    }
}

proc shouldSkipFile {repoRoot filePath} {
    set relativeFile [normalizeRepoPath $repoRoot $filePath]
    return [string match "packages/plugin-sdk/dist/*" $relativeFile]
}

proc shouldParseSource {source} {
    global BUNDLED_PLUGIN_PATH_PREFIX
    return [string first $BUNDLED_PLUGIN_PATH_PREFIX $source] >= 0
}

proc scanImportBoundaryViolations {repoRoot sourceFile filePath} {
    set entries {}
    set relativeFile [normalizeRepoPath $repoRoot $filePath]
    
    # Read file content
    if {![file exists $filePath]} {
        return $entries
    }
    
    set fh [open $filePath r]
    set content [read $fh]
    close $fh
    
    # Simple regex-based detection of import statements
    set patterns {
        {import\s+.*from\s+["'](.*?\.(?:plugin|extension)[^"']*)["']} 
        {from\s+["'](.*?\.(?:plugin|extension)[^"']*)["']}
        {require\(["'](.*?\.(?:plugin|extension)[^"']*)["']\)}
    }
    
    foreach pattern $patterns {
        foreach {match specifier} [regexp -inline -all $pattern $content] {
            set resolvedPath [resolveRepoSpecifier $repoRoot $specifier $filePath]
            if {[string first $::BUNDLED_PLUGIN_PATH_PREFIX $resolvedPath] == 0} {
                lappend entries [dict create \
                    file $relativeFile \
                    line 1 \
                    kind import \
                    specifier $specifier \
                    resolvedPath $resolvedPath \
                    reason [classifyResolvedExtensionReason import] \
                ]
            }
        }
    }
    
    return $entries
}

# Inventory collection
set cachedInventoryPromise {}

proc collectSdkPackageExtensionImportBoundaryInventory {repoRoot scanRoots} {
    global cachedInventoryPromise
    
    if {[info exists cachedInventoryPromise] && $cachedInventoryPromise ne ""} {
        return $cachedInventoryPromise
    }
    
    # Collect files
    set files [collectTypeScriptFilesFromRoots $scanRoots]
    
    # Filter files
    set filteredFiles {}
    foreach filePath $files {
        if {![shouldSkipFile $repoRoot $filePath]} {
            lappend filteredFiles $filePath
        }
    }
    
    # Sort files
    set sortedFiles {}
    foreach filePath $filteredFiles {
        lappend sortedEntries [list [normalizeRepoPath $repoRoot $filePath] $filePath]
    }
    set sortedFiles [lsort -index 0 $sortedEntries]
    set files {}
    foreach entry $sortedFiles {
        lappend files [lindex $entry 1]
    }
    
    # Process files
    set inventory {}
    foreach filePath $files {
        set entries [scanImportBoundaryViolations $repoRoot {} $filePath]
        foreach entry $entries {
            lappend inventory $entry
        }
    }
    
    # Sort inventory
    set inventory [lsort -command compareEntries $inventory]
    
    set cachedInventoryPromise $inventory
    return $inventory
}

proc formatInventoryHuman {inventory} {
    if {[llength $inventory] == 0} {
        return "Rule: src/plugin-sdk/** and packages/** must not import bundled plugin files\nNo sdk/package import boundary violations found."
    }
    
    set lines [list \
        "Rule: src/plugin-sdk/** and packages/** must not import bundled plugin files" \
        "SDK/package extension import boundary inventory:" \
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

proc main {argv} {
    global argc argv0
    
    # Determine repo root
    set scriptPath [info script]
    set repoRoot [file dirname [file dirname $scriptPath]]
    
    # Define scan roots
    set scanRoots [resolveSourceRoots $repoRoot [list "src/plugin-sdk" "packages"]]
    
    # Parse arguments
    set json false
    foreach arg $argv {
        if {$arg eq "--json"} {
            set json true
        }
    }
    
    # Collect inventory
    set inventory [collectSdkPackageExtensionImportBoundaryInventory $repoRoot $scanRoots]
    
    # Output results
    if {$json} {
        puts [json_encode $inventory]
    } else {
        puts [formatInventoryHuman $inventory]
        if {[llength $inventory] == 0} {
            puts "Boundary is clean."
        } else {
            puts "Boundary has violations."
        }
    }
    
    # Return exit code
    if {[llength $inventory] == 0} {
        return 0
    } else {
        return 1
    }
}

# JSON encoding helper
proc json_encode {data} {
    if {[llength $data] == 0} {
        return "\[\]"
    }
    
    set result "\["
    set first true
    foreach item $data {
        if {!$first} {
            append result ","
        }
        append result "{"
        set firstKey true
        foreach {key value} $item {
            if {!$firstKey} {
                append result ","
            }
            append result "\"$key\":\"$value\""
            set firstKey false
        }
        append result "}"
        set first false
    }
    append result "\]"
    return $result
}

# Run as script
if {[info script] eq $argv0} {
    exit [main $argv]
}
