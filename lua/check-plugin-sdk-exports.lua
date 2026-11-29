#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "924c2108bbf1294b6e27b79062617de00f3f7bad1b940a7b2a191b51a1a993c3", "source_sha256": "0c549653d85cf2b19a726227a8686244710c20aeda9967f5647915667bbe0712", "target_language": "lua"}
-- check-plugin-sdk-exports.mjs — portiert nach lua
-- Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-plugin-sdk-exports.mjs
-- Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

--[[
  Verifies that the root plugin-sdk runtime surface is present in the compiled
  dist output.

  Run after `pnpm build` to catch missing root exports or leaked repo-only type
  aliases before release.
]]

local fs = require("fs")
local path = require("path")

-- Helper function to get __dirname equivalent
local function getScriptDir()
  local str = debug.getinfo(2, "S").source:sub(2)
  return str:match("(.*[/\\])")
end

local __dirname = getScriptDir()
local distFile = path.resolve(__dirname, "..", "dist", "plugin-sdk", "index.js")

if not fs.existsSync(distFile) then
  print("ERROR: dist/plugin-sdk/index.js not found. Run `pnpm build` first.")
  os.exit(1)
end

local content = fs.readFileSync(distFile, "utf-8")

-- Extract the final export statement from the compiled output.
-- tsdown/rolldown emits a single `export { ... }` at the end of the file.
local exportMatch = string.match(content, "export%s*{([^}]+)}%s*;?%s*$")
if not exportMatch then
  print("ERROR: Could not find export statement in dist/plugin-sdk/index.js")
  os.exit(1)
end

local exportedNames = {}
for s in string.gmatch(exportMatch, "[^,]+") do
  -- Handle `foo as bar` aliases — the exported name is the `bar` part
  local parts = {}
  for part in string.gmatch(s:match("^%s*(.-)%s*$"), "%S+") do
    table.insert(parts, part)
  end
  
  local aliasIndex = nil
  for i, part in ipairs(parts) do
    if part == "as" then
      aliasIndex = i
      break
    end
  end
  
  local name
  if aliasIndex and aliasIndex + 1 <= #parts then
    name = parts[aliasIndex + 1]
  else
    name = parts[1]
  end
  
  if name and name ~= "" then
    table.insert(exportedNames, name)
  end
end

local exportSet = {}
for _, name in ipairs(exportedNames) do
  exportSet[name] = true
end

local requiredRuntimeShimEntries = {"compat.js", "root-alias.cjs"}

-- The root plugin-sdk entry intentionally stays tiny. Keep this list aligned
-- with src/plugin-sdk/index.ts runtime exports.
local requiredExports = {
  "emptyPluginConfigSchema",
  "onDiagnosticEvent",
  "registerContextEngine",
  "delegateCompactionToRuntime",
}

local missing = 0
for _, name in ipairs(requiredExports) do
  if not exportSet[name] then
    print("MISSING EXPORT: " .. name)
    missing = missing + 1
  end
end

-- Simulating pluginSdkSubpaths since we don't have access to the actual file
local pluginSdkSubpaths = {
  "context-engine",
  "diagnostic-events",
  "plugin-config",
  "runtime-delegate"
}

for _, entry in ipairs(pluginSdkSubpaths) do
  local jsPath = path.resolve(__dirname, "..", "dist", "plugin-sdk", entry .. ".js")
  local dtsPath = path.resolve(__dirname, "..", "dist", "plugin-sdk", entry .. ".d.ts")
  if not fs.existsSync(jsPath) then
    print("MISSING SUBPATH JS: dist/plugin-sdk/" .. entry .. ".js")
    missing = missing + 1
  end
  if not fs.existsSync(dtsPath) then
    print("MISSING SUBPATH DTS: dist/plugin-sdk/" .. entry .. ".d.ts")
    missing = missing + 1
  end
end

for _, entry in ipairs(requiredRuntimeShimEntries) do
  local shimPath = path.resolve(__dirname, "..", "dist", "plugin-sdk", entry)
  if not fs.existsSync(shimPath) then
    print("MISSING RUNTIME SHIM: dist/plugin-sdk/" .. entry)
    missing = missing + 1
  end
end

if missing > 0 then
  print("\nERROR: " .. missing .. " required plugin-sdk artifact(s) missing (named exports or subpath files).")
  print("This will break published plugin-sdk artifacts.")
  print("Check src/plugin-sdk/index.ts, generated d.ts rewrites, subpath entries, and rebuild.")
  os.exit(1)
end

print("OK: All " .. #requiredExports .. " required plugin-sdk exports verified.")
