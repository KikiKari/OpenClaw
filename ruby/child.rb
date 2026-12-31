#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "632844ab15035986f12142b1ce0e53e82ac137564e5aee69f87cc95c82fef27d", "source_sha256": "b8fa852757ea26959778992a4985b2fc0a35da72b550692b444ccd669260f014", "target_language": "ruby"}
# child.js — portiert nach ruby
# Quelle: javascript, Manager: child.js
# Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

puts "ready"

keep_alive = nil

shutdown = lambda do
  return unless keep_alive
  keep_alive.stop
end

set_alarm = lambda do
  keep_alive = Process.set_alarm(1.0) { shutdown.call }
end

process.on("SIGTERM", shutdown)
process.on("SIGINT", shutdown)
