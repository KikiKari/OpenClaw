#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "bfe6b754a440fb524da0c045d26cafc6d3284f1538249c217fa683daab53e2bc", "source_sha256": "eaf7c1b9d4ce662922c771188667edd2de81df1b7322f1413bed8305d21ccde2", "target_language": "ruby"}
# cli.js — portiert nach ruby
# Quelle: javascript, OpenClaw@gateway1:skills/model-usage/cli.js
# auch in: OpenClaw@gateway2:skills/model-usage/cli.js
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

require_relative 'index'
skill = ModelUsageSkill.new
skill.run(ARGV)
