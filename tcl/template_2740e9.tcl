#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "b0d564ef7e296e906de1ecca8f40d80166577f958483594da715a4774ba4a842", "source_sha256": "2740e97cee85e0083e80c70f1e4156341b17fda711b7f6f6ed7d93c5e6c2beab", "target_language": "tcl"}
# template.html — portiert nach tcl
# Quelle: html, workspace@local:skills/github-clones/openclaw/src/auto-reply/reply/export-html/template.html
# auch in: openclaw-css@local:workspace/skills/github-clones/openclaw/src/auto-reply/reply/export-html/template.html
# Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

if {$argc != 1} {
    puts stderr "Usage: $argv0 output.html"
    exit 2
}

set outputPath [lindex $argv 0]
set ::out [open $outputPath w]
fconfigure $::out -encoding utf-8 -translation lf
set ::depth 0

proc line {value} {
    puts $::out "[string repeat {  } $::depth]$value"
}

proc escapeAttribute {value} {
    return [string map [list & {&amp;} \" {&quot;} < {&lt;} > {&gt;}] $value]
}

proc attributes {pairs} {
    set result ""
    foreach {name value} $pairs {
        append result " $name=\"[escapeAttribute $value]\""
    }
    return $result
}

proc start {name pairs} {
    line "<$name[attributes $pairs]>"
    incr ::depth
}

proc finish {name} {
    incr ::depth -1
    line "</$name>"
}

proc empty {name pairs} {
    line "<$name[attributes $pairs] />"
}

line {<!doctype html>}
start html [list lang en]
start head {}
empty meta [list charset UTF-8]
empty meta [list name viewport content {width=device-width, initial-scale=1.0}]
start title {}
line {Session Export}
finish title
start style {}
line "{{CSS}}"
finish style
finish head

start body {}
start button [list id hamburger title {Open sidebar}]
start svg [list width 14 height 14 viewBox {0 0 24 24} fill currentColor stroke none]
empty circle [list cx 6 cy 6 r 2.5]
empty circle [list cx 6 cy 18 r 2.5]
empty circle [list cx 18 cy 12 r 2.5]
empty rect [list x 5 y 6 width 2 height 12]
empty path [list d {M6 12h10c1 0 2 0 2-2V8}]
finish svg
finish button

start div [list id sidebar-overlay]
finish div
start div [list id app]

start aside [list id sidebar]
start div [list class sidebar-header]
start div [list class sidebar-controls]
empty input [list type text class sidebar-search id tree-search placeholder {Search...}]
finish div
start div [list class sidebar-filters]
start button [list class {filter-btn active} data-filter default title {Hide settings entries}]
line {Default}
finish button
start button [list class filter-btn data-filter no-tools title {Default minus tool results}]
line {No-tools}
finish button
start button [list class filter-btn data-filter user-only title {Only user messages}]
line {User}
finish button
start button [list class filter-btn data-filter labeled-only title {Only labeled entries}]
line {Labeled}
finish button
start button [list class filter-btn data-filter all title {Show everything}]
line {All}
finish button
start button [list class sidebar-close id sidebar-close title Close]
line {✕}
finish button
finish div
finish div

start div [list class tree-container id tree-container]
finish div
start div [list class tree-status id tree-status]
finish div
finish aside

start main [list id content]
start div [list id header-container]
finish div
start div [list id messages]
finish div
finish main

start div [list id image-modal class image-modal]
empty img [list id modal-image src {} alt {}]
finish div
finish div

start script [list id session-data type application/json]
line "{{SESSION_DATA}}"
finish script

line {<!-- Vendored libraries -->}
start script {}
line "\{"
line "  \{"
line {    MARKED_JS;}
line "  \}"
line "\}"
finish script

line {<!-- highlight.js -->}
start script {}
line "\{"
line "  \{"
line {    HIGHLIGHT_JS;}
line "  \}"
line "\}"
finish script

line {<!-- Main application code -->}
start script {}
line "\{"
line "  \{"
line {    JS;}
line "  \}"
line "\}"
finish script

finish body
finish html

close $::out
