#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "e37a5fbddcc7d91b1bc9dffe72e5c9ee5dc70be0539dcc0d7e3fa428661db759", "source_sha256": "08fdd65a33a6ec90261b4ce48be82ca8338400da1b321dfc70a57bedabfa45aa", "target_language": "tcl"}
# App.css — portiert nach tcl
# Quelle: css, OpenClaw@main:src/App.css
# Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

proc render_declaration {decl} {
    lassign $decl prop value multiline

    if {$multiline} {
        set out "  $prop:"
        set n [llength $value]
        for {set i 0} {$i < $n} {incr i} {
            set line [lindex $value $i]
            if {$i == $n - 1} {
                append out "\n    $line;"
            } else {
                append out "\n    $line"
            }
        }
        return $out
    }

    return "  $prop: $value;"
}

proc render_rule {rule} {
    lassign $rule selectors declarations

    set out "[join $selectors ",\n"] {\n"
    set rendered {}
    foreach decl $declarations {
        lappend rendered [render_declaration $decl]
    }
    append out [join $rendered "\n"]
    append out "\n}"
    return $out
}

if {[llength $argv] < 1} {
    puts stderr "Usage: [file tail $argv0] <output-file>"
    exit 1
}

set outfile [lindex $argv 0]

set rules [list \
    [list [list ":root"] [list \
        [list "color-scheme" "dark" 0] \
        [list "font-family" {Inter, ui-sans-serif, system-ui, -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif} 0] \
        [list "background" "#0b1020" 0] \
        [list "color" "#eef2ff" 0] \
    ]] \
    [list [list "*"] [list \
        [list "box-sizing" "border-box" 0] \
    ]] \
    [list [list "body"] [list \
        [list "margin" "0" 0] \
        [list "min-width" "320px" 0] \
        [list "min-height" "100vh" 0] \
        [list "background" [list \
            "radial-gradient(circle at 20% 20%, rgba(56, 189, 248, 0.22), transparent 30rem)," \
            "radial-gradient(circle at 80% 10%, rgba(168, 85, 247, 0.2), transparent 28rem)," \
            "linear-gradient(135deg, #050816 0%, #111827 55%, #172033 100%)" \
        ] 1] \
    ]] \
    [list [list ".page-shell"] [list \
        [list "min-height" "100vh" 0] \
        [list "display" "grid" 0] \
        [list "place-items" "center" 0] \
        [list "padding" "2rem" 0] \
    ]] \
    [list [list ".hero-card"] [list \
        [list "width" "min(100%, 56rem)" 0] \
        [list "padding" "clamp(2rem, 6vw, 4.5rem)" 0] \
        [list "border" "1px solid rgba(148, 163, 184, 0.28)" 0] \
        [list "border-radius" "2rem" 0] \
        [list "background" "rgba(15, 23, 42, 0.72)" 0] \
        [list "box-shadow" "0 2rem 6rem rgba(0, 0, 0, 0.35)" 0] \
        [list "backdrop-filter" "blur(18px)" 0] \
    ]] \
    [list [list ".eyebrow"] [list \
        [list "margin" "0 0 1rem" 0] \
        [list "color" "#67e8f9" 0] \
        [list "font-size" "0.8rem" 0] \
        [list "font-weight" "700" 0] \
        [list "letter-spacing" "0.18em" 0] \
        [list "text-transform" "uppercase" 0] \
    ]] \
    [list [list "h1"] [list \
        [list "margin" "0" 0] \
        [list "max-width" "12ch" 0] \
        [list "font-size" "clamp(2.75rem, 8vw, 6rem)" 0] \
        [list "line-height" "0.95" 0] \
        [list "letter-spacing" "-0.06em" 0] \
    ]] \
    [list [list ".lead"] [list \
        [list "margin" "1.5rem 0 0" 0] \
        [list "max-width" "42rem" 0] \
        [list "color" "#cbd5e1" 0] \
        [list "font-size" "clamp(1.05rem, 2vw, 1.35rem)" 0] \
        [list "line-height" "1.65" 0] \
    ]] \
    [list [list ".link-grid"] [list \
        [list "display" "grid" 0] \
        [list "gap" "0.85rem" 0] \
        [list "margin-top" "2rem" 0] \
    ]] \
    [list [list ".link-grid a"] [list \
        [list "display" "flex" 0] \
        [list "align-items" "center" 0] \
        [list "justify-content" "space-between" 0] \
        [list "gap" "1rem" 0] \
        [list "padding" "1rem 1.15rem" 0] \
        [list "border" "1px solid rgba(148, 163, 184, 0.25)" 0] \
        [list "border-radius" "1rem" 0] \
        [list "color" "#f8fafc" 0] \
        [list "text-decoration" "none" 0] \
        [list "background" "rgba(255, 255, 255, 0.06)" 0] \
    ]] \
    [list [list ".link-grid a:hover" ".link-grid a:focus-visible"] [list \
        [list "border-color" "rgba(103, 232, 249, 0.75)" 0] \
        [list "outline" "none" 0] \
        [list "background" "rgba(103, 232, 249, 0.12)" 0] \
    ]] \
]

set parts {}
foreach rule $rules {
    lappend parts [render_rule $rule]
}
set css [join $parts "\n\n"]

set fh [open $outfile w]
fconfigure $fh -encoding utf-8
puts -nonewline $fh $css
puts $fh ""
close $fh
