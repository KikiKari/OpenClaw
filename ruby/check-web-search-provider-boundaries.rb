#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "4601a4b3edbfca536c9a0a56203f47ba15feb783997cb63094f36830a1ed3ba8", "source_sha256": "c47ace2bc6f762788a05d3adebd1d6a0eab97a57ad4d2b2994bb12d1c4c07dd0", "target_language": "ruby"}
# check-web-search-provider-boundaries.mjs — portiert nach ruby
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-web-search-provider-boundaries.mjs
# Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

require 'json'
require 'pathname'
require 'set'

REPO_ROOT = Pathname.new(__dir__).parent.to_s
BASELINE_PATH = File.join(REPO_ROOT, "test", "fixtures", "web-search-provider-boundary-inventory.json")

SCAN_ROOTS = ["src"]
SCAN_EXTENSIONS = Set.new([".ts", ".js", ".mjs", ".cjs"])
IGNORED_DIR_NAMES = Set.new([
  ".artifacts",
  ".git",
  ".turbo",
  "build",
  "coverage",
  "dist",
  "extensions",
  "node_modules",
])

BUNDLED_PROVIDER_PLUGIN_TO_SEARCH_PROVIDER = {
  "brave" => "brave",
  "firecrawl" => "firecrawl",
  "google" => "gemini",
  "moonshot" => "kimi",
  "perplexity" => "perplexity",
  "xai" => "grok"
}.freeze

PROVIDER_IDS = Set.new([
  "brave",
  "firecrawl",
  "gemini",
  "grok",
  "kimi",
  "perplexity",
  "shared"
]).freeze

ALLOWED_GENERIC_FILES = Set.new([
  "src/agents/tools/web-search.ts",
  "src/commands/onboard-search.ts",
  "src/plugins/bundled-web-search-registry.ts",
  "src/secrets/runtime-web-tools.ts",
  "src/web-search/runtime.ts"
]).freeze

IGNORED_FILES = Set.new([
  "src/config/config.web-search-provider.test.ts",
  "src/plugins/contracts/loader.contract.test.ts",
  "src/plugins/contracts/registry.contract.test.ts",
  "src/plugins/web-search-providers.test.ts",
  "src/secrets/runtime-web-tools.test.ts"
]).freeze

def compare_inventory_entries(left, right)
  provider_compare = left["provider"] <=> right["provider"]
  return provider_compare unless provider_compare == 0
  
  file_compare = left["file"] <=> right["file"]
  return file_compare unless file_compare == 0
  
  line_compare = left["line"] <=> right["line"]
  return line_compare unless line_compare == 0
  
  left["reason"] <=> right["reason"]
end

def push_entry(inventory, entry)
  unless PROVIDER_IDS.include?(entry["provider"])
    raise "Unknown provider id in boundary inventory: #{entry["provider"]}"
  end
  inventory << entry
end

def scan_web_search_provider_registry(lines, relative_file, inventory)
  lines.each_with_index do |line, index|
    line_number = index + 1

    if line.include?("firecrawl-search-provider.js")
      push_entry(inventory, {
        "provider" => "shared",
        "file" => relative_file,
        "line" => line_number,
        "reason" => "imports extension web search provider implementation into core registry"
      })
    end

    if line.include?("web-search-plugin-factory.js")
      push_entry(inventory, {
        "provider" => "shared",
        "file" => relative_file,
        "line" => line_number,
        "reason" => "imports shared web search provider registration helper into core registry"
      })
    end

    plugin_match = line.match(/pluginId:\s*"([^"]+)"/)
    provider_from_plugin = plugin_match ? BUNDLED_PROVIDER_PLUGIN_TO_SEARCH_PROVIDER[plugin_match[1]] : nil
    if provider_from_plugin
      push_entry(inventory, {
        "provider" => provider_from_plugin,
        "file" => relative_file,
        "line" => line_number,
        "reason" => "hardcodes bundled web search plugin ownership in core registry"
      })
    end

    provider_match = line.match(/id:\s*"(brave|firecrawl|gemini|grok|kimi|perplexity)"/)
    if provider_match
      push_entry(inventory, {
        "provider" => provider_match[1],
        "file" => relative_file,
        "line" => line_number,
        "reason" => "hardcodes bundled web search provider id in core registry"
      })
    end
  end
end

def scan_generic_core_imports(lines, relative_file, inventory)
  return if ALLOWED_GENERIC_FILES.include?(relative_file)
  
  lines.each_with_index do |line, index|
    line_number = index + 1
    if line.include?("web-search-providers.js")
      push_entry(inventory, {
        "provider" => "shared",
        "file" => relative_file,
        "line" => line_number,
        "reason" => "imports bundled web search registry outside allowed generic plumbing"
      })
    end
    if line.include?("web-search-plugin-factory.js")
      push_entry(inventory, {
        "provider" => "shared",
        "file" => relative_file,
        "line" => line_number,
        "reason" => "imports web search provider registration helper outside extensions"
      })
    end
  end
end

def collect_source_file_contents(repo_root:, scan_roots:, scan_extensions:, ignored_dir_names:)
  files = []
  
  scan_roots.each do |scan_root|
    full_scan_path = File.join(repo_root, scan_root)
    next unless Dir.exist?(full_scan_path)
    
    Dir.glob(File.join(full_scan_path, "**", "*")).each do |file_path|
      next unless File.file?(file_path)
      
      relative_path = Pathname.new(file_path).relative_path_from(Pathname.new(repo_root)).to_s
      
      next unless scan_extensions.include?(File.extname(file_path))
      
      dir_parts = relative_path.split(File::SEPARATOR)
      ignored = dir_parts.any? { |part| ignored_dir_names.include?(part) }
      next if ignored
      
      content = File.read(file_path, encoding: 'utf-8')
      files << { "relativeFile" => relative_path, "content" => content }
    end
  end
  
  files
end

def collect_web_search_provider_boundary_inventory
  inventory = []
  files = collect_source_file_contents(
    repo_root: REPO_ROOT,
    scan_roots: SCAN_ROOTS,
    scan_extensions: SCAN_EXTENSIONS,
    ignored_dir_names: IGNORED_DIR_NAMES
  )

  files.each do |file|
    relative_file = file["relativeFile"]
    next if IGNORED_FILES.include?(relative_file) || relative_file.include?(".test.")
    
    lines = file["content"].split(/\r?\n/)

    if relative_file == "src/plugins/web-search-providers.ts"
      scan_web_search_provider_registry(lines, relative_file, inventory)
      next
    end

    scan_generic_core_imports(lines, relative_file, inventory)
  end

  inventory.sort! { |a, b| compare_inventory_entries(a, b) }
  inventory
end

def read_expected_inventory
  return [] unless File.exist?(BASELINE_PATH)
  JSON.parse(File.read(BASELINE_PATH, encoding: 'utf-8'))
rescue Errno::ENOENT
  []
end

def diff_inventory_entries(expected, actual, compare_fn)
  expected_set = Set.new(expected.map { |entry| [entry["provider"], entry["file"], entry["line"], entry["reason"]] })
  actual_set = Set.new(actual.map { |entry| [entry["provider"], entry["file"], entry["line"], entry["reason"]] })
  
  added = actual_set - expected_set
  removed = expected_set - actual_set
  
  {
    "added" => added.map { |entry| { "provider" => entry[0], "file" => entry[1], "line" => entry[2], "reason" => entry[3] } },
    "removed" => removed.map { |entry| { "provider" => entry[0], "file" => entry[1], "line" => entry[2], "reason" => entry[3] } }
  }
end

def diff_inventory(expected, actual)
  diff_inventory_entries(expected, actual, method(:compare_inventory_entries))
end

def format_inventory_human(inventory)
  if inventory.empty?
    return "No web search provider boundary inventory entries found."
  end
  
  lines = ["Web search provider boundary inventory:"]
  active_provider = ""
  
  inventory.each do |entry|
    if entry["provider"] != active_provider
      active_provider = entry["provider"]
      lines << "#{active_provider}:"
    end
    lines << "  - #{entry["file"]}:#{entry["line"]} #{entry["reason"]}"
  end
  
  lines.join("\n")
end

def format_entry(entry)
  "#{entry["provider"]} #{entry["file"]}:#{entry["line"]} #{entry["reason"]}"
end

def run_baseline_inventory_check(argv:, io:, collect_actual:, read_expected:, diff_inventory:, format_inventory_human:, format_entry:)
  actual = collect_actual.call
  expected = read_expected.call
  
  if argv.include?("--update")
    File.write(BASELINE_PATH, JSON.pretty_generate(actual) + "\n")
    io&.puts("Updated baseline inventory at #{BASELINE_PATH}")
    return 0
  end
  
  if argv.include?("--show")
    io&.puts(format_inventory_human(actual))
    return 0
  end
  
  diff = diff_inventory.call(expected, actual)
  
  if diff["added"].empty? && diff["removed"].empty?
    io&.puts("✓ Web search provider boundary inventory matches baseline")
    return 0
  end
  
  io&.puts("✗ Web search provider boundary inventory does not match baseline")
  
  unless diff["added"].empty?
    io&.puts("Added entries:")
    diff["added"].each do |entry|
      io&.puts("  + #{format_entry(entry)}")
    end
  end
  
  unless diff["removed"].empty?
    io&.puts("Removed entries:")
    diff["removed"].each do |entry|
      io&.puts("  - #{format_entry(entry)}")
    end
  end
  
  io&.puts("\nRun with --update to update the baseline inventory")
  1
end

def run_web_search_provider_boundary_check(argv = ARGV, io = nil)
  run_baseline_inventory_check(
    argv: argv,
    io: io,
    collect_actual: method(:collect_web_search_provider_boundary_inventory),
    read_expected: method(:read_expected_inventory),
    diff_inventory: method(:diff_inventory),
    format_inventory_human: method(:format_inventory_human),
    format_entry: method(:format_entry)
  )
end

def main(argv = ARGV, io = nil)
  exit_code = run_web_search_provider_boundary_check(argv, io)
  if io.nil? && exit_code != 0
    exit(exit_code)
  end
  exit_code
end

if __FILE__ == $0
  main
end
