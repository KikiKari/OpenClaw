#!/usr/bin/env tclsh8.6
# abstraction-provenance: {"artifact_sha256": "b63d45501475698e297cdf633e201f308440fb7f296905850df7556cf937b40c", "source_sha256": "a4d351e4c3dad9a919cecf089b6b2af2edbda15d418fad836696f0ce9c8250d3", "target_language": "tcl"}
# openclaw-gateway-analyse.py — portiert nach tcl
# Quelle: python, Manager: openclaw-gateway-analyse.py
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

package require regex
package require json

set argv [lrange $argv 1 end]
if {[llength $argv] > 0} {
    set p [file normalize [lindex $argv 0]]
} else {
    set p "/home/openclaw/.openclaw/workspace/OPENCLAW-GATEWAY-DIAGNOSE.md"
}

# Check if file exists and is not a symlink
if {[file islink $p]} || ![file isfile $p] {
    puts "Kein regulärer Bericht"
    exit 1
}

set s [read_file_utf8 $p]

# Validate header sections
set expected_headers [list "01" "02" "03" "04" "05" "06" "07" "08" "09" "10" "11" "12" "13" "14" "15" "16" "17" "18" "19" "20" "21" "22" "23" "24" "25" "26" "27" "28" "29" "30" "31" "32" "33" "34" "35" "36" "37" "38" "39" "40" "41" "42"]
set found_headers [regexp_all -all -lines "^## (\d\d) " $s]

if {[llength $found_headers] != 42} {
    puts "Bericht unvollständig oder Format unbekannt"
    exit 1
}

# Check footer format
if {![regexp {^## Diagnose abgeschlossen\s+\*\*Endzeit:\*\* [0-9T:+-]+\s*$} $s]} {
    puts "Bericht unvollständig oder Format unbekannt"
    exit 1
}

# Split content by section headers
set a [regexp_split -all -lines "^## \d\d " $s]

puts "42 Abschnitte"
puts [string trimright [lindex [split $s "\n"] end]]

# Process sections 3 and 42
foreach i {3 42} {
    foreach l [split [lindex $a $i] "\n"] {
        if {[string match "top -" $l]} || \
           {[string match "%Cpu" $l]} || \
           {[string match "Mem:" $l]} || \
           {[string match "Swap:" $l]} || \
           {[string ends_with $l " llama-server"]} {
            puts [string range $l 0 169]
        }
    }
}

# Process sections 17, 18, 19 for OLLAMA_KEEP_ALIVE
foreach i {17 18 19} {
    set matches [regexp_all -all -lines "OLLAMA_KEEP_ALIVE=([0-9a-z.]+)" [lindex $a $i]]
    puts $i $matches
}

# Process section 26 for API chat counts
set counts [dict create]
foreach l [split [lindex $a 26] "\n"] {
    if {[string contains $l "[GIN]"]} && ![string contains $l '"/api/chat"'] {
        continue
    }
    set parts [regexp_split -all -lines "|" $l]
    if {[llength $parts] >= 5} {
        set key [list [string trim [lindex $parts 3]] [string trim [lindex $parts 1]] [string trim [lindex $parts 2]]]
        dict incr counts $key
    }
}
puts "Ollama /api/chat" [dict size $counts]

# Group and print results by IP and status
set unique_keys [dict keys $counts]
set sorted_keys [lsort -string $unique_keys]

foreach key $sorted_keys {
    set ip_status [lindex $key 0]
    set ip [lindex $ip_status 0]
    set status [lindex $ip_status 1]
    
    set times [dict create]
    foreach k $unique_keys {
        if {[string equal [lindex $k 0] $ip]} && {[string equal [lindex $k 1] $status]} {
            dict set times [lindex $k 2] [dict get $counts $k]
        }
    }
    puts $ip $status [dict size $times] $times
}

# Check node.invoke duration in section 30
set count_invoke [regexp_count -all "node.invoke 600[0-9]{3}ms" [lindex $a 30]]
puts "node.invoke um 600 s" $count_invoke

# Check OOM kills in section 40
set oom_matches [regexp_all -all -nocase "oom-kill|killed process|out of memory" [lindex $a 40]]
puts "OOM-Treffer" [llength $oom_matches]
