#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "ad7c28c272ba2f2d608b1469dbca5e7e3fc14aa033b305c5597c2b9db3d05a16", "source_sha256": "0c549653d85cf2b19a726227a8686244710c20aeda9967f5647915667bbe0712", "target_language": "ruby"}
# check-plugin-sdk-exports.mjs — portiert nach ruby
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-plugin-sdk-exports.mjs
# Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

# Verifies that the root plugin-sdk runtime surface is present in the compiled
# dist output.
#
# Run after `pnpm build` to catch missing root exports or leaked repo-only type
# aliases before release.

require 'fileutils'
require 'pathname'
require 'set'

# Get the directory of this script
script_dir = File.dirname(File.realpath(__FILE__))
dist_file = File.join(script_dir, '..', 'dist', 'plugin-sdk', 'index.js')

unless File.exist?(dist_file)
  puts "ERROR: dist/plugin-sdk/index.js not found. Run `pnpm build` first."
  exit 1
end

content = File.read(dist_file)

# Extract the final export statement from the compiled output.
# tsdown/rolldown emits a single `export { ... }` at the end of the file.
export_match = content.match(/export\s*\{([^}]+)\}\s*;?\s*$/)
unless export_match
  puts "ERROR: Could not find export statement in dist/plugin-sdk/index.js"
  exit 1
end

exported_names = export_match[1].split(',').map do |s|
  # Handle `foo as bar` aliases — the exported name is the `bar` part
  parts = s.strip.split(/\s+as\s+/)
  parts.last&.strip
end.compact

export_set = Set.new(exported_names)

required_runtime_shim_entries = ['compat.js', 'root-alias.cjs']

# The root plugin-sdk entry intentionally stays tiny. Keep this list aligned
# with src/plugin-sdk/index.ts runtime exports.
required_exports = [
  'emptyPluginConfigSchema',
  'onDiagnosticEvent',
  'registerContextEngine',
  'delegateCompactionToRuntime'
]

missing = 0
required_exports.each do |name|
  unless export_set.include?(name)
    puts "MISSING EXPORT: #{name}"
    missing += 1
  end
end

plugin_sdk_subpaths = %w[
  ai
  api
  compat
  config
  context
  core
  data
  db
  diagnostic
  document
  editor
  event
  fs
  history
  html
  http
  i18n
  image
  index
  input
  json
  keymap
  lsp
  markdown
  menu
  metadata
  metrics
  panel
  path
  plugin
  registry
  rpc
  schema
  search
  selection
  settings
  shell
  store
  style
  sync
  test
  theme
  ui
  url
  util
  view
  workspace
]

plugin_sdk_subpaths.each do |entry|
  js_path = File.join(script_dir, '..', 'dist', 'plugin-sdk', "#{entry}.js")
  dts_path = File.join(script_dir, '..', 'dist', 'plugin-sdk', "#{entry}.d.ts")
  
  unless File.exist?(js_path)
    puts "MISSING SUBPATH JS: dist/plugin-sdk/#{entry}.js"
    missing += 1
  end
  
  unless File.exist?(dts_path)
    puts "MISSING SUBPATH DTS: dist/plugin-sdk/#{entry}.d.ts"
    missing += 1
  end
end

required_runtime_shim_entries.each do |entry|
  shim_path = File.join(script_dir, '..', 'dist', 'plugin-sdk', entry)
  unless File.exist?(shim_path)
    puts "MISSING RUNTIME SHIM: dist/plugin-sdk/#{entry}"
    missing += 1
  end
end

if missing > 0
  puts "\nERROR: #{missing} required plugin-sdk artifact(s) missing (named exports or subpath files)."
  puts "This will break published plugin-sdk artifacts."
  puts "Check src/plugin-sdk/index.ts, generated d.ts rewrites, subpath entries, and rebuild."
  exit 1
end

puts "OK: All #{required_exports.length} required plugin-sdk exports verified."
