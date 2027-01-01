#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "d4cf1f66cad7adfccc2868bfb37849e3307b0077abca521b4424496782f24afa", "source_sha256": "29d2e21ac4534f07cf98551e0c0155ed77ed0feeff6865d1958ea81545634e11", "target_language": "tcl"}
# placeholders.go — portiert nach tcl
# Quelle: go, Manager: placeholders.go
# Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

package main

proc NewPlaceholderState {text} {
    set s [PlaceholderState::new $text]
    return [list $s]
}

proc PlaceholderState::new {text} {
    set used [list]
    set hits [PlaceholderRe::findAllString $text]
    foreach hit $hits {
        lappend used $hit
    }
    return [PlaceholderState::newState $used]
}

proc PlaceholderState::newState {used} {
    set counter 900000
    return [list $counter $used]
}

proc PlaceholderState::next {} {
    set state [lindex $argv 0]
    set counter [lindex $state 0]
    set used [lindex $state 1]
    set candidate [PlaceholderState::make $counter]
    set counter [expr {$counter + 1}]
    if {[lsearch -exact -list $used $candidate] >= 0} {
        return [PlaceholderState::next $state $counter $used]
    }
    lappend used $candidate
    return [list $counter $used]
}

proc PlaceholderState::make {counter} {
    return "__OC_I18N_[expr {$counter}]__"
}

proc PlaceholderRe::findAllString {text} {
    set result [list]
    set re [regexp -all -inline -nocapture {__OC_I18N_(\d+)__} $text]
    if {[llength $re] > 0} {
        foreach hit $re {
            lappend result "__OC_I18N_[expr {$hit}]__"
        }
    }
    return $result
}

proc main {} {
    set text [lindex $argv 0]
    set state [lindex [NewPlaceholderState $text] 0]
    set candidate [PlaceholderState::next $state]
    puts $candidate
}

if {[info argc] > 0} {
    main
}
