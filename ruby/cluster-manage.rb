#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "19573fa7e46f5437189866532ced2dcaf03da7426ad747033874d571a2b14571", "source_sha256": "114fbf96a97520dcaaa500856f24e0a322ef5d74f968eb5c209a1df6a3b39a06", "target_language": "ruby"}
# cluster-manage.ps1 — portiert nach ruby
# Quelle: powershell, OpenClaw@main:examples/cluster-manage.ps1
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# OpenClaw cluster management — Ruby

require 'net/http'
require 'json'
require 'uri'

# Command line argument parsing
action = ARGV[0] || "Health"
nodes = ARGV[1] ? ARGV[1].split(',') : ["http://localhost:8080", "http://localhost:8081"]
timeout_sec = (ARGV[2] || 5).to_i

def invoke_node_request(uri, method = "GET", timeout_sec = 5)
  begin
    url = URI(uri)
    http = Net::HTTP.new(url.host, url.port)
    http.read_timeout = timeout_sec
    http.open_timeout = timeout_sec
    
    case method.upcase
    when "GET"
      req = Net::HTTP::Get.new(url)
    when "POST"
      req = Net::HTTP::Post.new(url)
    else
      raise "Unsupported HTTP method: #{method}"
    end
    
    response = http.request(req)
    {
      success: true,
      status_code: response.code.to_i,
      body: response.body
    }
  rescue => e
    {
      success: false,
      status_code: 0,
      error: e.message
    }
  end
end

case action
when "Health"
  results = nodes.map do |node|
    r = invoke_node_request("#{node}/health", "GET", timeout_sec)
    {
      node: node,
      status: r[:success] ? "OK" : "FAIL",
      code: r[:status_code]
    }
  end
  
  # Print table-like output
  puts "%-20s %-10s %s" % ["Node", "Status", "Code"]
  puts "-" * 40
  results.each do |res|
    puts "%-20s %-10s %d" % [res[:node], res[:status], res[:code]]
  end
  
  failed_count = results.count { |r| r[:status] == "FAIL" }
  if failed_count > 0
    warn "#{failed_count} node(s) unreachable"
    exit 1
  end

when "Restart"
  nodes.each do |node|
    puts "Restarting #{node}..."
    r = invoke_node_request("#{node}/admin/restart", "POST", timeout_sec)
    if r[:success]
      puts "  OK"
    else
      puts "  WARN: #{r[:error]}"
    end
  end

when "Status"
  nodes.each do |node|
    r = invoke_node_request("#{node}/status", "GET", timeout_sec)
    status_text = r[:success] ? r[:body] : r[:error]
    puts "#{node}: #{status_text}"
  end

when "Logs"
  # In PowerShell version this was empty, so we keep it as a valid option that does nothing
  # If needed, implement log fetching here similar to Status

else
  warn "Invalid action '#{action}'. Valid actions are: Health, Restart, Logs, Status"
  exit 1
end
