#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "b49fe47826875e33a31b77a2ff73a5359a9b151dedae241f4167cdd7b98ae62a", "source_sha256": "43893da7a369d263cc790a04340e3ed1d70cb88ee6d81cdd172ddcdedb8ac1d2", "target_language": "ruby"}
# check-src-extension-import-boundary.mjs — portiert nach ruby
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-src-extension-import-boundary.mjs
# Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

require "json"
require "pathname"
require_relative "lib/bundled_plugin_paths"
require_relative "lib/guard_inventory_utils"
require_relative "lib/ts_guard_utils"

REPO_ROOT = Pathname.new(__FILE__).dirname.parent.to_s.freeze
SCAN_ROOTS = resolve_source_roots(REPO_ROOT, ["src"])
$cached_inventory_promise = nil

def compare_entries(left, right)
  left[:file] <=> right[:file] ||
    left[:line] <=> right[:line] ||
    left[:kind] <=> right[:kind] ||
    left[:specifier] <=> right[:specifier] ||
    left[:reason] <=> right[:reason]
end

def classify_resolved_extension_reason(kind)
  verb = case kind
         when "export"
           "re-exports"
         when "dynamic-import"
           "dynamically imports"
         else
           "imports"
         end
  "#{verb} bundled plugin file from src boundary"
end

def should_skip_file(file_path)
  relative_file = normalize_repo_path(REPO_ROOT, file_path)
  relative_file.end_with?(".test.ts") ||
    relative_file.end_with?(".test.tsx") ||
    relative_file.end_with?(".e2e.test.ts") ||
    relative_file.end_with?(".e2e.test.tsx")
end

def should_parse_source(source)
  source.include?(BUNDLED_PLUGIN_PATH_PREFIX)
end

def scan_import_boundary_violations(source_file, file_path)
  entries = []
  relative_file = normalize_repo_path(REPO_ROOT, file_path)

  visit_module_specifiers(source_file) do |kind, specifier, specifier_node|
    resolved_path = resolve_repo_specifier(REPO_ROOT, specifier, file_path)
    unless resolved_path&.start_with?(BUNDLED_PLUGIN_PATH_PREFIX)
      next
    end
    entries.push({
      file: relative_file,
      line: to_line(source_file, specifier_node),
      kind: kind,
      specifier: specifier,
      resolved_path: resolved_path,
      reason: classify_resolved_extension_reason(kind),
    })
  end

  entries
end

def collect_src_extension_import_boundary_inventory
  return $cached_inventory_promise if $cached_inventory_promise

  $cached_inventory_promise = begin
    files = collect_type_script_files_from_roots(SCAN_ROOTS)
             .select { |file_path| !should_skip_file(file_path) }
             .sort_by { |file_path| normalize_repo_path(REPO_ROOT, file_path) }

    collect_type_script_inventory({
      files: files,
      compare_entries: method(:compare_entries),
      collect_entries: ->(source_file, file_path) {
        scan_import_boundary_violations(source_file, file_path)
      },
      should_parse_source: method(:should_parse_source),
    })
  rescue => error
    $cached_inventory_promise = nil
    raise error
  end
end

def format_inventory_human(inventory)
  if inventory.empty?
    return "Rule: production src/** must not import bundled plugin files\nNo src import boundary violations found."
  end

  lines = [
    "Rule: production src/** must not import bundled plugin files",
    "Src extension import boundary inventory:",
  ]
  active_file = ""
  inventory.each do |entry|
    if entry[:file] != active_file
      active_file = entry[:file]
      lines.push(active_file)
    end
    lines.push("  - line #{entry[:line]} [#{entry[:kind]}] #{entry[:reason]}")
    lines.push("    specifier: #{entry[:specifier]}")
    lines.push("    resolved: #{entry[:resolved_path]}")
  end
  lines.join("\n")
end

def main(argv = ARGV, io = { stdout: $stdout, stderr: $stderr })
  json = argv.include?("--json")
  inventory = collect_src_extension_import_boundary_inventory

  if json
    io[:stdout].puts(JSON.pretty_generate(inventory))
  else
    io[:stdout].puts(format_inventory_human(inventory))
    io[:stdout].puts(inventory.empty? ? "Boundary is clean." : "Boundary has violations.")
  end

  inventory.empty? ? 0 : 1
end

if __FILE__ == $0
  exit(main)
end
