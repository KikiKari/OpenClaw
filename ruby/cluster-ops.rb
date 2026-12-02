#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "450057c96c866a289b725ab81e946b667a1ffa119937a390a994be9c7a264388", "source_sha256": "0ddf6eb5c981851b5be274e42b67906239d67dd8aa2d938e70eea7372f07c614", "target_language": "ruby"}
# cluster-ops.sh — portiert nach ruby
# Quelle: shell, OpenClaw@main:examples/cluster-ops.sh
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# OpenClaw cluster operations — health check, restart, log tail

require 'net/http'
require 'uri'
require 'timeout'

NODES = ENV['OPENCLAW_NODES']&.split || ['localhost:8080', 'localhost:8081']
TIMEOUT = 5

def usage
  puts "Usage: #{$0} [health|restart|logs]"
  exit 1
end

def health
  ok = 0
  fail = 0
  NODES.each do |node|
    begin
      uri = URI("http://#{node}/health")
      Net::HTTP.start(uri.host, uri.port, open_timeout: TIMEOUT, read_timeout: TIMEOUT) do |http|
        request = Net::HTTP::Get.new(uri)
        response = http.request(request)
        if response.code.to_i.between?(200, 299)
          puts "  OK    #{node}"
          ok += 1
        else
          puts "  FAIL  #{node}"
          fail += 1
        end
      end
    rescue StandardError
      puts "  FAIL  #{node}"
      fail += 1
    end
  end
  puts "--- #{ok} OK / #{fail} FAIL"
  exit 1 if fail != 0
end

def restart
  NODES.each do |node|
    puts "Restarting #{node}..."
    begin
      uri = URI("http://#{node}/admin/restart")
      Net::HTTP.start(uri.host, uri.port, open_timeout: TIMEOUT, read_timeout: TIMEOUT) do |http|
        request = Net::HTTP::Post.new(uri)
        response = http.request(request)
        unless response.code.to_i.between?(200, 299)
          puts "  WARNING: #{node} did not respond"
        end
      end
    rescue StandardError
      puts "  WARNING: #{node} did not respond"
    end
  end
end

def logs(node = NODES.first)
  puts "Streaming logs from #{node} (Ctrl+C to stop)..."
  begin
    uri = URI("http://#{node}/logs/stream")
    Net::HTTP.start(uri.host, uri.port, open_timeout: TIMEOUT, read_timeout: nil) do |http|
      request = Net::HTTP::Get.new(uri)
      http.request(request) do |response|
        response.read_body do |chunk|
          print chunk
        end
      end
    end
  rescue Interrupt
    puts "\nStopped streaming."
  rescue StandardError => e
    puts "Error streaming logs: #{e.message}"
  end
end

command = ARGV[0] || 'health'
case command
when 'health'
  health
when 'restart'
  restart
when 'logs'
  logs(ARGV[1])
else
  usage
end
