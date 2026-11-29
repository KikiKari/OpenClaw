#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "3e23598a03785775347c64f91e0d0b36e47d41cfdc61d6f1b07ea8474ff281a8", "source_sha256": "a2bb6cadad0221dc458ec39d8757c24436eae2b030a5fe4dab46372ffa53b9fb", "target_language": "ruby"}
# check-test-helper-extension-import-boundary.mjs — portiert nach ruby
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-test-helper-extension-import-boundary.mjs
# Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

require 'pathname'
require 'json'
require_relative 'lib/bundled_plugin_paths'
require_relative 'lib/guard_inventory_utils'
require_relative 'lib/ts_guard_utils'

REPO_ROOT = Pathname.new(__FILE__).dirname.parent.to_s
SCAN_ROOTS = resolve_source_roots(REPO_ROOT, ['test/helpers'])
$cached_inventory_promise = nil

def compare_entries(left, right)
  [
    left[:file] <=> right[:file],
    left[:line] <=> right[:line],
    left[:kind] <=> right[:kind],
    left[:specifier] <=> right[:specifier],
    left[:reason] <=> right[:reason]
  ].find { |result| result != 0 } || 0
end

def classify_resolved_extension_reason(kind)
  verb = case kind
         when 'export' then 're-exports'
         when 'dynamic-import' then 'dynamically imports'
         else 'imports'
         end
  "#{verb} bundled plugin file from test helper boundary"
end

def scan_import_boundary_violations(source_file, file_path)
  entries = []
  relative_file = normalize_repo_path(REPO_ROOT, file_path)

  visit_module_specifiers(source_file) do |kind, specifier, specifier_node|
    resolved_path = resolve_repo_specifier(REPO_ROOT, specifier, file_path)
    next unless resolved_path&.start_with?(BUNDLED_PLUGIN_PATH_PREFIX)

    entries << {
      file: relative_file,
      line: to_line(source_file, specifier_node),
      kind: kind,
      specifier: specifier,
      resolved_path: resolved_path,
      reason: classify_resolved_extension_reason(kind)
    }
  end

  entries
end

def collect_test_helper_extension_import_boundary_inventory
  return $cached_inventory_promise if $cached_inventory_promise

  begin
    files = collect_type_script_files_from_roots(SCAN_ROOTS).sort do |left, right|
      normalize_repo_path(REPO_ROOT, left) <=> normalize_repo_path(REPO_ROOT, right)
    end

    $cached_inventory_promise = collect_type_script_inventory(
      files: files,
      compare_entries: method(:compare_entries),
      collect_entries: ->(source_file, file_path) {
        scan_import_boundary_violations(source_file, file_path)
      }
    )
  rescue => error
    $cached_inventory_promise = nil
    raise error
  end

  $cached_inventory_promise
end

def format_inventory_human(inventory)
  if inventory.empty?
    return "Rule: test/helpers/** must not import bundled plugin files directly\nNo test-helper import boundary violations found."
  end

  lines = [
    "Rule: test/helpers/** must not import bundled plugin files directly",
    "Test-helper extension import boundary inventory:"
  ]
  
  active_file = ""
  inventory.each do |entry|
    if entry[:file] != active_file
      active_file = entry[:file]
      lines << active_file
    end
    lines << "  - line #{entry[:line]} [#{entry[:kind]}] #{entry[:reason]}"
    lines << "    specifier: #{entry[:specifier]}"
    lines << "    resolved: #{entry[:resolved_path]}"
  end
  
  lines.join("\n")
end

def main(argv = ARGV, io = nil)
  streams = io || { stdout: $stdout, stderr: $stderr }
  json_flag = argv.include?('--json')
  inventory = collect_test_helper_extension_import_boundary_inventory

  if json_flag
    write_line(streams[:stdout], JSON.pretty_generate(inventory))
  else
    write_line(streams[:stdout], format_inventory_human(inventory))
    status = inventory.empty? ? "Boundary is clean." : "Boundary has violations."
    write_line(streams[:stdout], status)
  end

  inventory.empty? ? 0 : 1
end

if __FILE__ == $0
  exit(main)
end
