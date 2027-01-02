#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "f5d601fb01d5d31eecef4701dd438b4dc55acb675849479e1ed12e006f20c6ad", "source_sha256": "a8f632b705e82ee3f3dfc00972780ca43fc083d62c1b5cbe9de55545118c0768", "target_language": "ruby"}
# import-linear-openclaw-key.py — portiert nach ruby
# Quelle: python, Manager: import-linear-openclaw-key.py
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

# frozen_string_literal: true
#
# Store the separately supplied OpenClaw Linear key without exposing it.

value = ENV['IMPORT_LINEAR_OPENCLAW']
if value.nil? || value.start_with?('lin_api_') == false
  exit 'A valid-looking Linear key was not supplied; nothing imported.'
end

result = Open3.capture2('openclaw', 'secrets', 'store', 'set', 'LINEAR_OPENCLAW_API', '--kind', 'secret', '--allow-host', 'api.linear.app', '--value-file', '-')
if result.exitstatus
  exit 'Import failed; value withheld.'
end

puts 'Stored LINEAR_OPENCLAW_API with Linear host restriction.'
