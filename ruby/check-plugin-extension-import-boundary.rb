#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "a381471e36531e90e0b320c0e54bf1d4b25406803c4177f22dafccc8b315ec9d", "source_sha256": "d9b4e806d025bc9d96c1d35eaaa712797b2788ab6927208d35b4aae6eb4ee453", "target_language": "ruby"}
# check-plugin-extension-import-boundary.mjs — portiert nach ruby
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-plugin-extension-import-boundary.mjs
# Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

require 'json'
require 'pathname'
require_relative 'lib/bundled_plugin_paths'
require_relative 'lib/guard_inventory_utils'
require_relative 'lib/ts_guard_utils'

REPO_ROOT = Pathname.new(__FILE__).dirname.parent.to_s.freeze
SCAN_ROOTS = resolve_source_roots(REPO_ROOT, ['src/plugins'])
BASELINE_PATH = File.join(REPO_ROOT, 'test', 'fixtures', 'plugin-extension-import-boundary-inventory.json')

$cached_inventory_promise = nil
$cached_expected_inventory_promise = nil

BUNDLED_WEB_SEARCH_PROVIDERS = Set.new(['brave', 'firecrawl', 'gemini', 'grok', 'kimi', 'perplexity']).freeze
BUNDLED_WEB_SEARCH_PLUGIN_IDS = Set.new(['brave', 'firecrawl', 'google', 'moonshot', 'perplexity', 'xai']).freeze

def compare_entries(left, right)
  left_file_cmp = left['file'] <=> right['file']
  return left_file_cmp unless left_file_cmp == 0
  
  line_cmp = left['line'] <=> right['line']
  return line_cmp unless line_cmp == 0
  
  kind_cmp = left['kind'] <=> right['kind']
  return kind_cmp unless kind_cmp == 0
  
  specifier_cmp = left['specifier'] <=> right['specifier']
  return specifier_cmp unless specifier_cmp == 0
  
  left['reason'] <=> right['reason']
end

def classify_resolved_extension_reason(kind, resolved_path)
  verb = case kind
         when 'export' then 're-exports'
         when 'dynamic-import' then 'dynamically imports'
         else 'imports'
         end
         
  if resolved_path.start_with?('extensions/') && resolved_path.include?('/src/')
    return "#{verb} extension implementation from src/plugins"
  end
  
  if resolved_path.start_with?('extensions/') && resolved_path.include?('/index.')
    return "#{verb} extension entrypoint from src/plugins"
  end
  
  "#{verb} extension-owned file from src/plugins"
end

def push_entry(entries, entry)
  entries << entry
end

def scan_import_boundary_violations(source_file, file_path)
  entries = []
  relative_file = normalize_repo_path(REPO_ROOT, file_path)
  
  visit_module_specifiers(source_file) do |kind, specifier, specifier_node|
    resolved_path = resolve_repo_specifier(REPO_ROOT, specifier, file_path)
    next unless resolved_path&.start_with?(BUNDLED_PLUGIN_PATH_PREFIX)
    
    push_entry(entries, {
      'file' => relative_file,
      'line' => to_line(source_file, specifier_node),
      'kind' => kind,
      'specifier' => specifier,
      'resolvedPath' => resolved_path,
      'reason' => classify_resolved_extension_reason(kind, resolved_path)
    })
  end
  
  entries
end

def scan_web_search_registry_smells(source_file, file_path)
  relative_file = normalize_repo_path(REPO_ROOT, file_path)
  return [] unless relative_file == 'src/plugins/web-search-providers.ts'
  
  entries = []
  lines = source_file['text'].split(/\r?\n/)
  lines.each_with_index do |line, index|
    line_number = index + 1
    
    if line.include?('web-search-plugin-factory.js')
      push_entry(entries, {
        'file' => relative_file,
        'line' => line_number,
        'kind' => 'registry-smell',
        'specifier' => '../agents/tools/web-search-plugin-factory.js',
        'resolvedPath' => 'src/agents/tools/web-search-plugin-factory.js',
        'reason' => 'imports core-owned web search provider factory into plugin registry'
      })
    end
    
    plugin_match = line.match(/pluginId:\s*"([^"]+)"/)
    if plugin_match && BUNDLED_WEB_SEARCH_PLUGIN_IDS.include?(plugin_match[1])
      push_entry(entries, {
        'file' => relative_file,
        'line' => line_number,
        'kind' => 'registry-smell',
        'specifier' => plugin_match[1],
        'resolvedPath' => relative_file,
        'reason' => 'hardcodes bundled web search plugin ownership in core registry'
      })
    end
    
    provider_match = line.match(/id:\s*"(brave|firecrawl|gemini|grok|kimi|perplexity)"/)
    if provider_match && BUNDLED_WEB_SEARCH_PROVIDERS.include?(provider_match[1])
      push_entry(entries, {
        'file' => relative_file,
        'line' => line_number,
        'kind' => 'registry-smell',
        'specifier' => provider_match[1],
        'resolvedPath' => relative_file,
        'reason' => 'hardcodes bundled web search provider metadata in core registry'
      })
    end
  end
  
  entries
end

def should_skip_file(file_path)
  relative_file = normalize_repo_path(REPO_ROOT, file_path)
  return true if relative_file == 'src/plugins/bundled-web-search-registry.ts'
  return true if relative_file.start_with?('src/plugins/contracts/')
  !!(/^src\/plugins\/runtime\/runtime-[^\/]+-contract\.[cm]?(j|t)s$/ =~ relative_file)
end

def collect_plugin_extension_import_boundary_inventory
  return $cached_inventory_promise if $cached_inventory_promise
  
  begin
    files = collect_typescript_files_from_roots(SCAN_ROOTS)
    files.reject! { |file_path| should_skip_file(file_path) }
    files.sort_by! { |file_path| normalize_repo_path(REPO_ROOT, file_path) }
    
    $cached_inventory_promise = collect_typescript_inventory({
      'files' => files,
      'compareEntries' => method(:compare_entries),
      'collectEntries' => lambda { |source_file, file_path|
        scan_import_boundary_violations(source_file, file_path) + 
        scan_web_search_registry_smells(source_file, file_path)
      }
    })
    
    $cached_inventory_promise
  rescue => error
    $cached_inventory_promise = nil
    raise error
  end
end

def read_expected_inventory
  return $cached_expected_inventory_promise if $cached_expected_inventory_promise
  
  begin
    contents = File.read(BASELINE_PATH)
    $cached_expected_inventory_promise = JSON.parse(contents)
    $cached_expected_inventory_promise
  rescue => error
    $cached_expected_inventory_promise = nil
    raise error
  end
end

def diff_inventory(expected, actual)
  diff_inventory_entries(expected, actual, method(:compare_entries))
end

def format_inventory_human(inventory)
  if inventory.empty?
    return "Rule: src/plugins/** must not import bundled plugin files\nNo plugin import boundary violations found."
  end
  
  lines = [
    "Rule: src/plugins/** must not import bundled plugin files",
    "Plugin extension import boundary inventory:"
  ]
  
  active_file = ""
  inventory.each do |entry|
    if entry['file'] != active_file
      active_file = entry['file']
      lines << active_file
    end
    lines << "  - line #{entry['line']} [#{entry['kind']}] #{entry['reason']}"
    lines << "    specifier: #{entry['specifier']}"
    lines << "    resolved: #{entry['resolvedPath']}"
  end
  
  lines.join("\n")
end

def format_entry(entry)
  "#{entry['file']}:#{entry['line']} [#{entry['kind']}] #{entry['reason']} (#{entry['specifier']} -> #{entry['resolvedPath']})"
end

def run_plugin_extension_import_boundary_check(argv = ARGV, io = nil)
  run_baseline_inventory_check({
    'argv' => argv,
    'io' => io,
    'collectActual' => method(:collect_plugin_extension_import_boundary_inventory),
    'readExpected' => method(:read_expected_inventory),
    'diffInventory' => method(:diff_inventory),
    'formatInventoryHuman' => method(:format_inventory_human),
    'formatEntry' => method(:format_entry)
  })
end

def main(argv = ARGV, io = nil)
  exit_code = run_plugin_extension_import_boundary_check(argv, io)
  if !io && exit_code != 0
    exit exit_code
  end
  exit_code
end

if __FILE__ == $0
  main
end
