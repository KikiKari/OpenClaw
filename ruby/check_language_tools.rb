#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "f0121ecdb17ad640ea2a5dac647ad4ae6afb8f1ad57c53133986b33acda41689", "source_sha256": "d98778a027f2c2941bd267f4559b018f2bc745d7899d716557a18afa79e609a4", "target_language": "ruby"}
# check_language_tools.py — portiert nach ruby
# Quelle: python, Manager: check_language_tools.py
# Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

CASES = {
  javascript:  ["node", "--check"],
  perl5:       ["perl", "-c"],
  python:      ["python3", "-m", "py_compile"],
  shell:       ["bash", "-n"],
  perl6:       ["raku", "-c"],
  ruby:        ["ruby", "-c"],
  lua:         ["luac", "-p"],
  go:          ["gofmt", "-e"],
}.freeze

SAMPLES = {
  javascript: "console.log(1);\n",
  perl5:      "use strict;\nprint 1;\n",
  python:     "print(1)\n",
  shell:      "echo 1\n",
  perl6:      "say 1;\n",
  ruby:       "puts 1\n",
  lua:        "print(1)\n",
  go:         "package main\nfunc main() {}\n",
}.freeze

ENV = { **ENV, "PYTHONDONTWRITEBYTECODE" => "1" }.freeze

Dir.mktmpdir do |dir|
  cases.each do |name, (command, code)|
    path = File.join(dir, name)
    File.write(path, code)
    result = IO.popen(command + [path], err: [:child, :pipe], &:read)
    puts "#{name}, #{result.success? ? "ok" : "FAILED: #{result.error.split("\n").first[0, 200]}"}"
    unless result.success?
      exit 1
    end
  end

  path = File.join(dir, "test.ps1")
  File.write(path, "Write-Output 1\n")
  result = IO.popen(["pwsh", "-NoProfile", "-Command",
                     "$null = [ScriptBlock]::Create((Get-Content -Raw '#{path}'))"])
  puts "powershell, #{result.success? ? "ok" : "FAILED"}"
  unless result.success?
    exit 1
  end

  result = IO.popen(["tclsh", "/dev/stdin"], stdin: "if {![info complete {set x 1}]} {exit 1}\n")
  puts "tcl, #{result.success? ? "ok" : "FAILED"}"
  unless result.success?
    exit 1
  end
end
