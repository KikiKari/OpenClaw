#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "a7616d98061c7600431668bd8c6f6a2777ff346b7a39d0f5c67bebfc81f64482", "source_sha256": "88fbcda88e25b0a38b674d52fb246c3b91c66a08da5e4322085901c6ac8c9a99", "target_language": "ruby"}
# __init__.py — portiert nach ruby
# Quelle: python, OpenClaw@main:openclaw/__init__.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

require_relative 'client'
require_relative 'cluster'

module Gateway
  VERSION = "0.1.0a1"
end
