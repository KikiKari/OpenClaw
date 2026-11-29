#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "ebee74a0dd423556aed343f2d2f58dbca296965326ca8fb2302889ee2ff40e6e", "source_sha256": "a2bb6cadad0221dc458ec39d8757c24436eae2b030a5fe4dab46372ffa53b9fb", "target_language": "lua"}
-- check-test-helper-extension-import-boundary.mjs — portiert nach lua
-- Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-test-helper-extension-import-boundary.mjs
-- Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

local path = require("path")
local url = require("url")
local ts = require("typescript")
local bundled_plugin_paths = require("./lib/bundled-plugin-paths.mjs")
local guard_inventory_utils = require("./lib/guard-inventory-utils.mjs")
local ts_guard_utils = require("./lib/ts-guard-utils.mjs")

local BUNDLED_PLUGIN_PATH_PREFIX = bundled_plugin_paths.BUNDLED_PLUGIN_PATH_PREFIX
local collectTypeScriptInventory = guard_inventory_utils.collectTypeScriptInventory
local normalizeRepoPath = guard_inventory_utils.normalizeRepoPath
local resolveRepoSpecifier = guard_inventory_utils.resolveRepoSpecifier
local visitModuleSpecifiers = guard_inventory_utils.visitModuleSpecifiers
local writeLine = guard_inventory_utils.writeLine
local collectTypeScriptFilesFromRoots = ts_guard_utils.collectTypeScriptFilesFromRoots
local resolveSourceRoots = ts_guard_utils.resolveSourceRoots
local runAsScript = ts_guard_utils.runAsScript
local toLine = ts_guard_utils.toLine

local __filename = url.fileURLToPath(debug.getinfo(1).source:sub(2))
local repoRoot = path.resolve(path.dirname(__filename), "..")
local scanRoots = resolveSourceRoots(repoRoot, {"test/helpers"})
local cachedInventoryPromise = nil

local function compareEntries(left, right)
  return left.file < right.file and -1 or left.file > right.file and 1 or
         left.line < right.line and -1 or left.line > right.line and 1 or
         left.kind < right.kind and -1 or left.kind > right.kind and 1 or
         left.specifier < right.specifier and -1 or left.specifier > right.specifier and 1 or
         left.reason < right.reason and -1 or left.reason > right.reason and 1 or 0
end

local function classifyResolvedExtensionReason(kind)
  local verb
  if kind == "export" then
    verb = "re-exports"
  elseif kind == "dynamic-import" then
    verb = "dynamically imports"
  else
    verb = "imports"
  end
  return verb .. " bundled plugin file from test helper boundary"
end

local function scanImportBoundaryViolations(sourceFile, filePath)
  local entries = {}
  local relativeFile = normalizeRepoPath(repoRoot, filePath)

  visitModuleSpecifiers(ts, sourceFile, function(specifierInfo)
    local kind = specifierInfo.kind
    local specifier = specifierInfo.specifier
    local specifierNode = specifierInfo.specifierNode
    local resolvedPath = resolveRepoSpecifier(repoRoot, specifier, filePath)
    if not resolvedPath or not string.find(resolvedPath, BUNDLED_PLUGIN_PATH_PREFIX, 1, true) then
      return
    end
    table.insert(entries, {
      file = relativeFile,
      line = toLine(sourceFile, specifierNode),
      kind = kind,
      specifier = specifier,
      resolvedPath = resolvedPath,
      reason = classifyResolvedExtensionReason(kind),
    })
  end)

  return entries
end

local function collectTestHelperExtensionImportBoundaryInventory()
  if cachedInventoryPromise then
    return cachedInventoryPromise
  end

  cachedInventoryPromise = (function()
    local files = collectTypeScriptFilesFromRoots(scanRoots)
    table.sort(files, function(left, right)
      return normalizeRepoPath(repoRoot, left) < normalizeRepoPath(repoRoot, right)
    end)
    
    return collectTypeScriptInventory({
      ts = ts,
      files = files,
      compareEntries = compareEntries,
      collectEntries = function(sourceFile, filePath)
        return scanImportBoundaryViolations(sourceFile, filePath)
      end,
    })
  end)()

  local success, result = pcall(function()
    return cachedInventoryPromise
  end)
  
  if not success then
    cachedInventoryPromise = nil
    error(result)
  end
  
  return result
end

local function formatInventoryHuman(inventory)
  if #inventory == 0 then
    return "Rule: test/helpers/** must not import bundled plugin files directly\nNo test-helper import boundary violations found."
  end

  local lines = {
    "Rule: test/helpers/** must not import bundled plugin files directly",
    "Test-helper extension import boundary inventory:",
  }
  local activeFile = ""
  
  for _, entry in ipairs(inventory) do
    if entry.file ~= activeFile then
      activeFile = entry.file
      table.insert(lines, activeFile)
    end
    table.insert(lines, "  - line " .. entry.line .. " [" .. entry.kind .. "] " .. entry.reason)
    table.insert(lines, "    specifier: " .. entry.specifier)
    table.insert(lines, "    resolved: " .. entry.resolvedPath)
  end
  
  return table.concat(lines, "\n")
end

local function main(argv, io)
  argv = argv or {}
  io = io or { stdout = io.stdout or {}, stderr = io.stderr or {} }
  
  local json = false
  for _, arg in ipairs(argv) do
    if arg == "--json" then
      json = true
      break
    end
  end
  
  local inventory = collectTestHelperExtensionImportBoundaryInventory()
  
  if json then
    writeLine(io.stdout, require("cjson").encode(inventory, nil, 2))
  else
    writeLine(io.stdout, formatInventoryHuman(inventory))
    if #inventory == 0 then
      writeLine(io.stdout, "Boundary is clean.")
    else
      writeLine(io.stdout, "Boundary has violations.")
    end
  end
  
  return #inventory == 0 and 0 or 1
end

runAsScript(debug.getinfo(1).source:sub(2), main)

return {
  collectTestHelperExtensionImportBoundaryInventory = collectTestHelperExtensionImportBoundaryInventory,
  main = main
}
