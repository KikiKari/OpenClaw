#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "65df854d2fe2ecf35c7ccf025f482879287571320e54870598029952d172d10a", "source_sha256": "a4d351e4c3dad9a919cecf089b6b2af2edbda15d418fad836696f0ce9c8250d3", "target_language": "ruby"}
# openclaw-gateway-analyse.py — portiert nach ruby
# Quelle: python, Manager: openclaw-gateway-analyse.py
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

require 'fileutils'
require 'pathname'
require 'json'
require 'set'

path = ARGV[1] || Pathname.new('/home/openclaw/.openclaw/workspace/OPENCLAW-GATEWAY-DIAGNOSE.md')

if path.symlink? || !path.file?
  exit "Kein regulärer Bericht"
end

content = path.read(encoding: 'UTF-8', invalid_char_handler: :replace)

header_check = content.scan(/^## (\d\d) /, re:multiline).flatten.sort.map { |i| i.to_s.rjust(2, '0') }
expected_headers = (1..42).map { |i| i.to_s.rjust(2, '0') }

if header_check != expected_headers || !content.match?(/\n## Diagnose abgeschlossen\s+\*\*Endzeit:\*\* [0-9T:+-]+\s*$/)
  exit "Bericht unvollständig oder Format unbekannt"
end

sections = content.split(/^## \d\d /, re:multiline)

puts '42 Abschnitte', content.strip.split("\n").last

[3, 42].each do |i|
  sections[i].split("\n").each do |line|
    if line.start_with?('top -','%Cpu','Mem:','Swap:') || line.end_with?(' llama-server')
      puts line[0...170]
    end
  end
end

[17, 18, 19].each do |i|
  matches = sections[i].scan(/OLLAMA_KEEP_ALIVE=([0-9a-z.]+)/)
  puts i, matches.inspect
end

counts = Hash.new(0)
sections[26].split("\n").each do |line|
  next unless line.include?('[GIN]') && line.include?('"/api/chat"')
  parts = line.split('|').map(&:strip)
  next if parts.size < 5
  key = [parts[3], parts[1], parts[2]]
  counts[key] += 1
end

puts 'Ollama /api/chat', counts.values.sum

sorted_ips = counts.keys.map { |k| k[0..1] }.uniq.sort
sorted_ips.each do |ip_status|
  times = {}
  counts.select { |key, val| key[0..1] == ip_status }.each do |key, val|
    times[key[2]] = val
  end
  puts ip_status, sorted_ips.find { |s| s.include?(ip_status) }, times.values.sum, times
end

puts 'node.invoke um 600 s', content.scan(/node\.invoke 600\d{3}ms/).size

puts 'OOM-Treffer', content.scan(/oom-kill|killed process|out of memory/, re:IGNORECASE).size
