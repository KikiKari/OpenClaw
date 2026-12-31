#!/usr/bin/env tclsh8.6
# abstraction-provenance: {"artifact_sha256": "9c933db827723075c2aac6b8e24d2b00ae2a5eda37837f849eb2ac5e71adcb12", "source_sha256": "d98778a027f2c2941bd267f4559b018f2bc745d7899d716557a18afa79e609a4", "target_language": "tcl"}
# check_language_tools.py — portiert nach tcl
# Quelle: python, Manager: check_language_tools.py
# Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

package require exec

set cases [list \
    javascript {node --check} {console.log(1);\n} \
    perl5 {perl -c} {use strict;\nprint 1;\n} \
    python {python3 -m py_compile} {print(1)\n} \
    shell {bash -n} {echo 1\n} \
    perl6 {raku -c} {say 1;\n} \
    ruby {ruby -c} {puts 1\n} \
    lua {luac -p} {print(1)\n} \
    go {gofmt -e} {package main\nfunc main() {}\n} \
    powershell {pwsh -NoProfile -Command "\$null = [ScriptBlock]::Create((Get-Content -Raw '\$file'))"} {Write-Output 1\n} \
    tcl {tclsh /dev/stdin} {} {if {![info complete {set x 1}]} {exit 1}\n}}

set tmpdir [mktemp -d]
catch {exec rm -rf $tmpdir}

foreach name command code $cases {
    set filepath [file join $tmpdir $name]
    set content [string map {[\\] {\}} $code]
    set filehandle [open $filepath w]
    puts -nonewline $filehandle $content
    close $filehandle

    set env_vars [dict create PYTHONDONTWRITEBYTECODE 1]
    set result [exec $command $filepath $env_vars]
    if {[lindex $result 0] != 0} {
        puts "$name FAILED: [lindex $result 1]"
        exit 1
    }
    puts "$name ok"
}

set test_file [file join $tmpdir test.ps1]
set ps_content "Write-Output 1\n"
set filehandle [open $test_file w]
puts -nonewline $filehandle $ps_content
close $filehandle

set result [exec pwsh -NoProfile -Command "\$null = [ScriptBlock]::Create((Get-Content -Raw '$test_file'))"]
if {[lindex $result 0] != 0} {
    puts "powershell FAILED"
    exit 1
}
puts "powershell ok"

set result [exec tclsh /dev/stdin < {if {![info complete {set x 1}]} {exit 1}\n}]
if {[lindex $result 0] != 0} {
    puts "tcl FAILED"
    exit 1
}
puts "tcl ok"

exec rm -rf $tmpdir
