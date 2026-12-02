#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "7ea61c92a2130b043cdbd6ba6233ead54a8dc4a4d0f4bc93acbf48b197c1fa80", "source_sha256": "c2b5c6193e772e1d85d1d38851933adae8efc85d22a8077ad5708434a5d6ad51", "target_language": "ruby"}
# TcpProbe.fs — portiert nach ruby
# Quelle: fsharp, OpenClaw@main:examples/TcpProbe.fs
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

require 'socket'

# OpenClaw TCP port probe (Ruby) — checks gateway nodes
def probe(host, port, timeout_ms)
  socket = TCPSocket.new(host, port, connect_timeout: timeout_ms)
  socket.close
  true
rescue StandardError
  false
end

def main
  nodes = [
    ['localhost', 8080],
    ['localhost', 8081]
  ]

  nodes.each do |host, port|
    status = probe(host, port, 3000) ? 'OK  ' : 'FAIL'
    puts "#{status} #{host}:#{port}"
  end

  0
end

exit(main) if __FILE__ == $0
