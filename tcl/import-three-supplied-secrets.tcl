#!/usr/bin/tclsh
# abstraction-provenance: {"artifact_sha256": "5f6a9078a700705546e92ad58d1ecd767a7f0d12d1e530f90c16e8cbcb3176e3", "source_sha256": "6da2ae66917d8b555cc83f4ac75518a06847a1958663a861ccc73ef6b1bf7242", "target_language": "tcl"}
# import-three-supplied-secrets.py — portiert nach tcl
# Quelle: python, Manager: import-three-supplied-secrets.py
# Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

# Store three user-supplied values without printing them.
set names {VECTEEZY_API AIRTABLE_KEY FIGMA_API}
set values {}
foreach name $names {
    set val [env get "IMPORT_$name"]
    if {$val ne ""} {
        set values($name) $val
    }
}
if {[llength $values] < 3} {
    puts -nonewline "A supplied value is missing; nothing imported."
    exit 1
}
set payload ""
foreach name $names {
    set val [lindex $values $::arrayindex($name)]
    append payload "$name=" [string map -replace "\"", "\\\"" $val] "\n"
}
# Create a temporary file to hold the payload for openclaw
set tmpfile [mktemp]
puts -nonewline $tmpfile $payload
close $tmpfile

# Run openclaw command
set result [exec {openclaw secrets store import --from $tmpfile --kind secret --yes}]
if {$result ne 0} {
    puts -nonewline "Import failed; values withheld."
    exit 1
}

puts "Imported: [join $names ", "]"
