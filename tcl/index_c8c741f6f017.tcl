#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "7be18a34500986d6779ee9aeb22c5a42eff40f96acc04175e835164106a8d3cb", "source_sha256": "daf22c296c801d3d533083361cc59fbdc22e5bfe528aa4bad1973b54cc5448a4", "target_language": "tcl"}
# index.css — portiert nach tcl
# Quelle: css, OpenClaw@main:src/index.css
# Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

if {[llength $argv] != 1} {
    puts stderr "Usage: [file tail $argv0] <output.css>"
    exit 1
}
set outfile [lindex $argv 0]

set rules [list \
    [list body [list \
        [list margin {0}] \
        [list font-family [list \
            {-apple-system, BlinkMacSystemFont, 'Segoe UI', 'Roboto', 'Oxygen',} \
            {'Ubuntu', 'Cantarell', 'Fira Sans', 'Droid Sans', 'Helvetica Neue',} \
            {sans-serif} \
        ]] \
        [list -webkit-font-smoothing {antialiased}] \
        [list -moz-osx-font-smoothing {grayscale}] \
    ]] \
    [list code [list \
        [list font-family [list \
            {source-code-pro, Menlo, Monaco, Consolas, 'Courier New',} \
            {monospace} \
        ]] \
    ]] \
]

set css ""
set ruleCount [llength $rules]
for {set i 0} {$i < $ruleCount} {incr i} {
    set rule [lindex $rules $i]
    set selector [lindex $rule 0]
    set declarations [lindex $rule 1]

    append css $selector " {\n"
    foreach decl $declarations {
        set prop [lindex $decl 0]
        set lines [lindex $decl 1]
        append css "  " $prop ": " [join $lines "\n    "] ";\n"
    }
    append css "}"

    if {$i < $ruleCount - 1} {
        append css "\n\n"
    } else {
        append css "\n"
    }
}

set fh [open $outfile w]
fconfigure $fh -encoding utf-8
puts -nonewline $fh $css
close $fh
