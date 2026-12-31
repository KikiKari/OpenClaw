#!/usr/bin/env bash
# abstraction-provenance: {"artifact_sha256": "515b16746fd5c738d5df63ee4ae51afae5e47246975f1efbd819b7bb3fa81666", "source_sha256": "d98778a027f2c2941bd267f4559b018f2bc745d7899d716557a18afa79e609a4", "target_language": "shell"}
# check_language_tools.py — portiert nach shell
# Quelle: python, Manager: check_language_tools.py
# Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# cases: name -> (command, sample source)
cases=(
  [javascript]="node --check console.log(1);
"
  [perl5]="perl -c use strict;
print 1;
"
  [python]="python3 -m py_compile print(1)
"
  [shell]="bash -n echo 1
"
  [perl6]="raku -c say 1;
"
  [ruby]="ruby -c puts 1
"
  [lua]="luac -p print(1)
"
  [go]="gofmt -e package main
func main() {}
"
)

# Work in a temporary directory so the samples never leak into the tree.
tmpd=$(mktemp -d)
trap 'rm -rf "$tmpd"' EXIT

for name in "${!cases[@]}"; do
  command="${cases[$name]%% *}"
  code="${cases[$name]##* }"

  printf '%s' "$code" > "$tmpd/$name"

  output=$(eval "$command $tmpd/$name" 2>&1)
  status=$?

  if (( status != 0 )); then
    printf '%s FAILED: %s\n' "$name" "${output:0:200}"
    exit 1
  fi

  printf '%s ok\n' "$name"
done

# PowerShell: compile a script block from the sample file.
tmpd/pw.ps1="Write-Output 1
"
printf '%s' "$(cat "$tmpd/pw.ps1")" > "$tmpd/pw.ps1"

output=$(pwsh -NoProfile -Command '$null = [ScriptBlock]::Create((Get-Content -Raw "$PWD/$tmpd/pw.ps1"))' 2>&1)
status=$?
if (( status != 0 )); then
  printf 'powershell FAILED\n'
  exit 1
fi
printf 'powershell ok\n'

# Tcl: parse a snippet read from stdin.
output=$(tclsh /dev/stdin <<< 'if {![info complete {set x 1}]} {exit 1}
')
status=$?
if (( status != 0 )); then
  printf 'tcl FAILED\n'
  exit 1
fi
printf 'tcl ok\n'
