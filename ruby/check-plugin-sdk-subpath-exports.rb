#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "a07c2647569c66b0a4fd3a5e9cc09b717395cc5d50bf8e72cb71ab0ec44776b7", "source_sha256": "85597ef1ef098f52d77d29971a1d5a46413acf4626a4082cb0d9737d56a44733", "target_language": "ruby"}
# check-plugin-sdk-subpath-exports.mjs — portiert nach ruby
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-plugin-sdk-subpath-exports.mjs
# Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

require 'json'
require 'pathname'
require_relative 'lib/guard_inventory_utils'
require_relative 'lib/ts_guard_utils'

REPO_ROOT = Pathname.new(__dir__).parent.to_s.freeze
SCAN_ROOTS = resolve_source_roots(REPO_ROOT, %w[src extensions scripts test]).freeze

def read_package_exports
  package_json_path = File.join(REPO_ROOT, 'package.json')
  package_json = JSON.parse(File.read(package_json_path))
  exports = package_json['exports'] || {}
  
  exports.keys
    .select { |key| key.start_with?('./plugin-sdk/') }
    .map { |key| key['./plugin-sdk/'.length..] }
    .to_set
end

def read_entrypoints
  entrypoints_path = File.join(REPO_ROOT, 'scripts/lib/plugin-sdk-entrypoints.json')
  entrypoints = JSON.parse(File.read(entrypoints_path))
  entrypoints.reject { |entry| entry == 'index' }.to_set
end

def parse_plugin_sdk_subpath(specifier)
  return nil unless specifier.start_with?('openclaw/plugin-sdk/')
  subpath = specifier['openclaw/plugin-sdk/'.length..]
  subpath.empty? ? nil : subpath
end

def compare_entries(left, right)
  [
    left[:file] <=> right[:file],
    left[:line] <=> right[:line],
    left[:kind] <=> right[:kind],
    left[:specifier] <=> right[:specifier],
    left[:subpath] <=> right[:subpath]
  ].find { |cmp| cmp != 0 } || 0
end

def collect_violations
  entrypoints = read_entrypoints
  exports = read_package_exports
  files = collect_typescript_files_from_roots(SCAN_ROOTS, include_tests: true)
           .sort_by { |file| normalize_repo_path(REPO_ROOT, file) }
  
  violations = []
  
  files.each do |file_path|
    source_text = File.read(file_path)
    
    # Simulating TypeScript AST parsing with a simplified approach
    # In a real implementation, you'd need a proper TypeScript parser for Ruby
    lines = source_text.split("\n")
    lines.each_with_index do |line, line_index|
      # This is a simplified pattern matching - not as robust as TypeScript AST
      if line.match(/from\s+['"](openclaw\/plugin-sdk\/[^'"]+)['"]/) ||
         line.match(/import\(['"](openclaw\/plugin-sdk\/[^'"]+)['"]\)/)
        
        specifier = $1
        subpath = parse_plugin_sdk_subpath(specifier)
        next unless subpath
        
        missing_from = []
        missing_from << 'scripts/lib/plugin-sdk-entrypoints.json' unless entrypoints.include?(subpath)
        missing_from << 'package.json exports' unless exports.include?(subpath)
        next if missing_from.empty?
        
        violations << {
          file: normalize_repo_path(REPO_ROOT, file_path),
          line: line_index + 1,
          kind: line.match?(/import\(/) ? 'dynamic import' : 'static import',
          specifier: specifier,
          subpath: subpath,
          missing_from: missing_from
        }
      end
    end
  end
  
  violations.sort { |left, right| compare_entries(left, right) }
end

def main
  violations = collect_violations
  if violations.empty?
    puts 'OK: all referenced openclaw/plugin-sdk/<subpath> imports are exported.'
    return
  end
  
  STDERR.puts 'Rule: every referenced openclaw/plugin-sdk/<subpath> must exist in the public package exports.'
  violations.each do |violation|
    STDERR.puts "- #{violation[:file]}:#{violation[:line]} [#{violation[:kind]}] #{violation[:specifier]} missing from #{violation[:missing_from].join(' and ')}"
  end
  exit 1
rescue => e
  STDERR.puts e
  exit 1
end

main if __FILE__ == $0
