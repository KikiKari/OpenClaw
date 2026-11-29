#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "9d491283aa8d365b29b36905418cbe8f831be6a7953064a948f2892a996aadf1", "source_sha256": "36769f4d9068a7dcc3e9eadc13797e636b9ff8e95177f59ed474f4c15952f4db", "target_language": "ruby"}
# check-sdk-package-extension-import-boundary.mjs — portiert nach ruby
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-sdk-package-extension-import-boundary.mjs
# Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

require "json"
require "pathname"
require_relative "lib/bundled_plugin_paths"
require_relative "lib/guard_inventory_utils"
require_relative "lib/ts_guard_utils"

REPO_ROOT = Pathname.new(__FILE__).dirname.parent.to_s.freeze
SCAN_ROOTS = resolve_source_roots(REPO_ROOT, ["src/plugin-sdk", "packages"])
$cached_inventory_promise = nil

def compare_entries(left, right)
  result = left[:file].casecmp(right[:file])
  return result unless result.zero?

  result = left[:line] <=> right[:line]
  return result unless result.zero?

  result = left[:kind].casecmp(right[:kind])
  return result unless result.zero?

  left[:specifier].casecmp(right[:specifier])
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
  "#{verb} bundled plugin file from sdk/package boundary"
end

def should_skip_file(file_path)
  relative_file = normalize_repo_path(REPO_ROOT, file_path)
  relative_file.start_with?("packages/plugin-sdk/dist/")
end

def should_parse_source(source)
  source.include?(BUNDLED_PLUGIN_PATH_PREFIX)
end

def scan_import_boundary_violations(source_file, file_path)
  entries = []
  relative_file = normalize_repo_path(REPO_ROOT, file_path)

  visit_module_specifiers(source_file) do |kind, specifier, specifier_node|
    resolved_path = resolve_repo_specifier(REPO_ROOT, specifier, file_path)
    next unless resolved_path&.start_with?(BUNDLED_PLUGIN_PATH_PREFIX)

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

def collect_sdk_package_extension_import_boundary_inventory
  return $cached_inventory_promise if $cached_inventory_promise

  $cached_inventory_promise = lambda do
    files = collect_type_script_files_from_roots(SCAN_ROOTS)
            .select { |file_path| !should_skip_file(file_path) }
            .sort_by { |file_path| normalize_repo_path(REPO_ROOT, file_path) }

    collect_type_script_inventory({
      files: files,
      compare_entries: method(:compare_entries),
      collect_entries: lambda { |source_file, file_path|
        scan_import_boundary_violations(source_file, file_path)
      },
      should_parse_source: method(:should_parse_source),
    })
  end.call

  $cached_inventory_promise
rescue StandardError
  $cached_inventory_promise = nil
  raise
end

def format_inventory_human(inventory)
  if inventory.empty?
    return "Rule: src/plugin-sdk/** and packages/** must not import bundled plugin files\nNo sdk/package import boundary violations found."
  end

  lines = [
    "Rule: src/plugin-sdk/** and packages/** must not import bundled plugin files",
    "SDK/package extension import boundary inventory:",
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
  inventory = collect_sdk_package_extension_import_boundary_inventory

  if json
    write_line(io[:stdout], JSON.pretty_generate(inventory))
  else
    write_line(io[:stdout], format_inventory_human(inventory))
    write_line(
      io[:stdout],
      inventory.empty? ? "Boundary is clean." : "Boundary has violations.",
    )
  end

  inventory.empty? ? 0 : 1
end

run_as_script(__FILE__, method(:main))
