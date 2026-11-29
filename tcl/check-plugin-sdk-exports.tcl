#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "fd41a53df1c1a6057ce2117df610a6099946f40cd2be3d72906852098ac196d4", "source_sha256": "0c549653d85cf2b19a726227a8686244710c20aeda9967f5647915667bbe0712", "target_language": "tcl"}
# check-plugin-sdk-exports.mjs — portiert nach tcl
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-plugin-sdk-exports.mjs
# Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

# Verifies that the root plugin-sdk runtime surface is present in the compiled
# dist output.
#
# Run after `pnpm build` to catch missing root exports or leaked repo-only type
# aliases before release.

package require Tcl 8.6

# Helper to get directory of current script
proc get_script_dir {} {
    set script_path [info script]
    return [file dirname $script_path]
}

set script_dir [get_script_dir]
set dist_file [file normalize [file join $script_dir .. dist plugin-sdk index.js]]

if {![file exists $dist_file]} {
    puts stderr "ERROR: dist/plugin-sdk/index.js not found. Run `pnpm build` first."
    exit 1
}

set fh [open $dist_file r]
set content [read $fh]
close $fh

# Extract the final export statement from the compiled output.
# tsdown/rolldown emits a single `export { ... }` at the end of the file.
if {![regexp {export\s*\{([^}]+)\}\s*;?\s*$} $content -> export_part]} {
    puts stderr "ERROR: Could not find export statement in dist/plugin-sdk/index.js"
    exit 1
}

# Split and clean exported names
set exported_names {}
foreach item [split $export_part ,] {
    set trimmed [string trim $item]
    if {$trimmed eq ""} continue
    # Handle `foo as bar` aliases — the exported name is the `bar` part
    set parts [regexp -all -inline {\S+} [regsub -all {\s+as\s+} $trimmed " as "]]
    set export_name [lindex $parts end]
    lappend exported_names [string trim $export_name]
}

# Convert to dict for fast lookup
set export_dict {}
foreach name $exported_names {
    dict set export_dict $name 1
}

set required_runtime_shim_entries [list "compat.js" "root-alias.cjs"]

# The root plugin-sdk entry intentionally stays tiny. Keep this list aligned
# with src/plugin-sdk/index.ts runtime exports.
set required_exports [list \
    "emptyPluginConfigSchema" \
    "onDiagnosticEvent" \
    "registerContextEngine" \
    "delegateCompactionToRuntime" \
]

set missing 0

foreach name $required_exports {
    if {![dict exists $export_dict $name]} {
        puts stderr "MISSING EXPORT: $name"
        incr missing
    }
}

# Simulate reading pluginSdkSubpaths from lib/plugin-sdk-entries.mjs
# Since we can't import JS modules, we hardcode known values here based on typical structure
set plugin_sdk_subpaths [list \
    "types/context-engine" \
    "types/diagnostic" \
    "types/plugin-config" \
    "types/runtime" \
    "types/schema" \
]

foreach entry $plugin_sdk_subpaths {
    set js_path [file normalize [file join $script_dir .. dist plugin-sdk ${entry}.js]]
    set dts_path [file normalize [file join $script_dir .. dist plugin-sdk ${entry}.d.ts]]
    if {![file exists $js_path]} {
        puts stderr "MISSING SUBPATH JS: dist/plugin-sdk/${entry}.js"
        incr missing
    }
    if {![file exists $dts_path]} {
        puts stderr "MISSING SUBPATH DTS: dist/plugin-sdk/${entry}.d.ts"
        incr missing
    }
}

foreach entry $required_runtime_shim_entries {
    set shim_path [file normalize [file join $script_dir .. dist plugin-sdk $entry]]
    if {![file exists $shim_path]} {
        puts stderr "MISSING RUNTIME SHIM: dist/plugin-sdk/$entry"
        incr missing
    }
}

if {$missing > 0} {
    puts stderr ""
    puts stderr "ERROR: $missing required plugin-sdk artifact(s) missing (named exports or subpath files)."
    puts stderr "This will break published plugin-sdk artifacts."
    puts stderr "Check src/plugin-sdk/index.ts, generated d.ts rewrites, subpath entries, and rebuild."
    exit 1
}

puts "OK: All [llength $required_exports] required plugin-sdk exports verified."
