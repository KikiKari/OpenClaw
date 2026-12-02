#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "43d2ebb73627addd0c3bb3cb0c13bfd2cf883f0835014113ec9ee5a21d152be9", "source_sha256": "e45ad3f76644881e552858a435e133f2d7b303ae118b2ff872c4de7845436b6c", "target_language": "ruby"}
# ABSTRACTIONS_MANAGER.py — portiert nach ruby
# Quelle: python, OpenClaw@gateway2:ABSTRACTIONS_MANAGER.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# frozen_string_literal: true

# Kompatibilitaetseinstieg fuer den kanonischen Abstractions Manager.

require 'pathname'

KANONISCHER_MANAGER = Pathname.new('/home/openclaw/.openclaw/workspace/abstractions/ABSTRACTIONS_MANAGER.py')

if __FILE__ == $0
  unless KANONISCHER_MANAGER.file?
    abort "Kanonischer Abstractions Manager fehlt: #{KANONISCHER_MANAGER}"
  end

  # Führe das Python-Skript aus
  system('python3', KANONISCHER_MANAGER.to_s)
  exit($?.exitstatus)
end
