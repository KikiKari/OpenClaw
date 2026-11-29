#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "f1404dc1524557c44a14d3fc3144cb19c3a03b2f45559516e833b0aac952162d", "source_sha256": "985a6e74b1c93d7da6785e84948f538b4b674666c43573cc204c1a016a1871ba", "target_language": "ruby"}
# check-web-fetch-provider-boundaries.mjs — portiert nach ruby
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-web-fetch-provider-boundaries.mjs
# Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

require 'json'
require 'pathname'

def repo_root
  Pathname.new(__FILE__).dirname.parent.to_s
end

SCAN_EXTENSIONS = %w[.ts .js .mjs .cjs].to_set
IGNORED_DIR_NAMES = %w[.artifacts .git .turbo build coverage dist extensions node_modules].to_set
ALLOWED_FILES = %w[
  src/agents/tools/web-fetch.test-harness.ts
  src/config/legacy-web-fetch.ts
  src/config/zod-schema.agent-runtime.ts
  src/secrets/target-registry-data.ts
].to_set

SUSPICIOUS_PATTERNS = [
  /fetchFirecrawlContent/,
  /firecrawl-fetch-provider\.js/,
  /createFirecrawlWebFetchProvider/,
  /providerId:\s*"firecrawl"/,
  /provider:\s*"firecrawl"/,
  /id:\s*"firecrawl"/,
].freeze

def collect_source_file_contents(repo_root:, scan_roots:, scan_extensions:, ignored_dir_names:)
  files = []
  
  scan_roots.each do |scan_root|
    base_path = File.join(repo_root, scan_root)
    Find.find(base_path) do |path|
      next unless File.file?(path)
      
      relative_path = Pathname.new(path).relative_path_from(Pathname.new(repo_root)).to_s
      
      dir_parts = relative_path.split('/')
      next if dir_parts.any? { |dir| ignored_dir_names.include?(dir) }
      
      ext = File.extname(path)
      next unless scan_extensions.include?(ext)
      
      content = File.read(path)
      files << { relative_file: relative_path, content: content }
    end
  end
  
  files
end

def collect_web_fetch_provider_boundary_violations
  violations = []
  
  files = collect_source_file_contents(
    repo_root: repo_root,
    scan_roots: ['src'],
    scan_extensions: SCAN_EXTENSIONS,
    ignored_dir_names: IGNORED_DIR_NAMES
  )
  
  files.each do |file_data|
    relative_file = file_data[:relative_file]
    content = file_data[:content]
    
    next if ALLOWED_FILES.include?(relative_file) || relative_file.include?('.test.')
    
    lines = content.split(/\r?\n/)
    lines.each_with_index do |line, index|
      next unless line.include?('firecrawl') || line.include?('Firecrawl')
      next unless SUSPICIOUS_PATTERNS.any? { |pattern| pattern.match(line) }
      
      violations.push({
        file: relative_file,
        line: index + 1,
        reason: 'core web-fetch runtime/tooling contains Firecrawl-specific fetch logic'
      })
    end
  end
  
  violations.sort_by { |v| [v[:file], v[:line]] }
end

def main(argv = ARGV, io = nil)
  json = argv.include?('--json')
  violations = collect_web_fetch_provider_boundary_violations
  
  write_stdout = ->(chunk) {
    if io&.dig(:stdout)&.respond_to?(:write)
      io[:stdout].write(chunk)
    else
      $stdout.write(chunk)
    end
  }
  
  write_stderr = ->(chunk) {
    if io&.dig(:stderr)&.respond_to?(:write)
      io[:stderr].write(chunk)
    else
      $stderr.write(chunk)
    end
  }
  
  if json
    write_stdout.call(JSON.pretty_generate(violations) + "\n")
  elsif violations.length > 0
    violations.each do |violation|
      write_stderr.call("#{violation[:file]}:#{violation[:line]} #{violation[:reason]}\n")
    end
  end
  
  violations.length == 0 ? 0 : 1
end

if __FILE__ == $0
  exit_code = main
  exit(exit_code) if exit_code != 0
end
