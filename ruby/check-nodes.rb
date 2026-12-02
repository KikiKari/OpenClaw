#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "ef630a4900b3dd47eb8809b158b984da3fa3d9ca6c444b79c9cf8048bef508ef", "source_sha256": "51f5b34ff6f398ed9eaabc321590a420a098ce02aa3fd8372b46d7bad8523c19", "target_language": "ruby"}
# check-nodes.ps1 — portiert nach ruby
# Quelle: powershell, OpenClaw@main:examples/check-nodes.ps1
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

require 'net/http'
require 'uri'

# Standardwerte
nodes = ["http://localhost:8080", "http://localhost:8081"]
timeout_seconds = 5

# Kommandozeilenargumente verarbeiten
if ARGV.include?('--help') || ARGV.include?('-h')
  puts "Usage: #{$0} [nodes] --timeout [seconds]"
  puts "Example: #{$0} http://localhost:8080 http://localhost:8081 --timeout 5"
  exit
end

# Timeout-Parameter extrahieren
if ARGV.include?('--timeout')
  timeout_index = ARGV.index('--timeout')
  timeout_seconds = ARGV[timeout_index + 1].to_i
  ARGV.slice!(timeout_index, 2)
end

# Nodes aus den verbleibenden Argumenten oder Standardwerte verwenden
nodes = ARGV.empty? ? nodes : ARGV

nodes.each do |node|
  begin
    uri = URI("#{node}/health")
    req = Net::HTTP::Get.new(uri)
    
    res = Net::HTTP.start(uri.hostname, uri.port, open_timeout: timeout_seconds, read_timeout: timeout_seconds) do |http|
      http.request(req)
    end
    
    puts "OK   #{node} -> #{res.code}"
  rescue => e
    puts "FAIL #{node} -> #{e.message}"
  end
end
