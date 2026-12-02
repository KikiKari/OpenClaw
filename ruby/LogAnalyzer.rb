#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "a061a0218588e61a7ba04703e30df95b3ad8eca96e28eb184989cb01c39e3b15", "source_sha256": "ec25e54f5742292c5e08814a4c0a4fcad165fd0f2eee4607e9d5fe063f54f92f", "target_language": "ruby"}
# LogAnalyzer.fs — portiert nach ruby
# Quelle: fsharp, OpenClaw@main:examples/LogAnalyzer.fs
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# OpenClaw log analyzer (Ruby) — parses gateway access logs from stdin
pattern = /^(\S+)\s+(INFO|WARN|ERROR)\s+(\S+)\s+(.+)$/

counts = {}
%w[INFO WARN ERROR].each { |level| counts[level] = 0 }

while line = STDIN.gets
  match = pattern.match(line.chomp)
  if match
    level = match[2]
    counts[level] += 1
    if level == "ERROR"
      puts "⚠ #{match[1]} [#{match[3]}] #{match[4]}"
    end
  end
end

puts "\n--- Summary ---"
%w[ERROR INFO WARN].each { |level| puts "#{level}: #{counts[level]}" }
