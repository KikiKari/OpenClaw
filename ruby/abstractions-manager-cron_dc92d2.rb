#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "ee849cd64174608ea54f086d8547364d1709373b4f6fd6e571501eba96b6482f", "source_sha256": "dc92d263a4de2bfcfe000c77725080966bf593f19606aaea55eceb9a6e1286b5", "target_language": "ruby"}
# abstractions-manager-cron.sh — portiert nach ruby
# Quelle: shell, workspace@local:scripts/abstractions-manager-cron.sh
# Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

# frozen_string_literal: true

ENV['PATH'] = '/home/openclaw/.local/bin:/usr/local/bin:/usr/bin:/bin'

def abort_with(message)
  warn message
  exit 1
end

def expand_env(value)
  value.gsub(/\$(?:\{([A-Za-z_][A-Za-z0-9_]*)\}|([A-Za-z_][A-Za-z0-9_]*))/) do
    name = Regexp.last_match(1) || Regexp.last_match(2)
    ENV[name] || ''
  end
end

def load_env_file(path)
  File.foreach(path) do |line|
    line = line.chomp
    stripped = line.strip
    next if stripped.empty? || stripped.start_with?('#')

    line = line.sub(/\A\s*export\s+/, '')

    if (match = line.match(/\A\s*([A-Za-z_][A-Za-z0-9_]*)\s*\z/))
      ENV[match[1]] ||= ''
      next
    end

    next unless line.include?('=')

    key, raw_value = line.split('=', 2)
    key = key.strip
    next if key.empty?

    raw_value = raw_value.strip

    value =
      if raw_value.start_with?('"') && raw_value.end_with?('"') && raw_value.length >= 2
        inner = raw_value[1..-2]
        inner = inner.gsub(/\\(["\\$`])/) { Regexp.last_match(1) }
        expand_env(inner)
      elsif raw_value.start_with?("'") && raw_value.end_with?("'") && raw_value.length >= 2
        raw_value[1..-2]
      else
        unquoted = raw_value.sub(/\s+#.*\z/, '')
        unquoted = unquoted.gsub(/\\(.)/) { Regexp.last_match(1) }
        expand_env(unquoted)
      end

    ENV[key] = value
  end
rescue Errno::ENOENT
  abort_with "Datei nicht gefunden: #{path}"
rescue StandardError => e
  abort_with "Fehler beim Laden von #{path}: #{e.message}"
end

load_env_file('/home/openclaw/.openclaw/.env')

if ENV['OPENROUTER_API_KEY'].nil? || ENV['OPENROUTER_API_KEY'].empty?
  abort_with 'OPENROUTER_API_KEY fehlt'
end

github_token = ENV['GITHUB_TOKEN']
github_token = ENV['GH_TOKEN'] if github_token.nil? || github_token.empty?
github_token = ENV['GH_ACCESS_TOKEN'] if github_token.nil? || github_token.empty?
ENV['GITHUB_TOKEN'] = github_token || ''

lock_file = '/home/openclaw/.openclaw/locks/abstractions-manager.lock'
python = '/usr/bin/python3'
script = '/home/openclaw/.openclaw/workspace/skills/script-abstractions-manager/scripts/ABSTRACTIONS_MANAGER.py'

begin
  exec('/usr/bin/flock', '--wait', '900', lock_file, python, script, *ARGV)
rescue Errno::ENOENT => e
  warn "exec: #{e.message}"
  exit 127
rescue SystemCallError => e
  warn "exec: #{e.message}"
  exit 126
end
