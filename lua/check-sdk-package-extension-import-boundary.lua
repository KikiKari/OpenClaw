#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "befc7860ccc32a29601272008548363a87ed7cb2bfa59de4b8c6381df5a8a7bc", "source_sha256": "36769f4d9068a7dcc3e9eadc13797e636b9ff8e95177f59ed474f4c15952f4db", "target_language": "lua"}
-- check-sdk-package-extension-import-boundary.mjs — portiert nach lua
-- Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-sdk-package-extension-import-boundary.mjs
-- Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

local path = require("path")
local fs = require("fs")
local ts = require("typescript")
local bundled_plugin_paths = require("./lib/bundled-plugin-paths.lua")
local guard_inventory_utils = require("./lib/guard-inventory-utils.lua")
local ts_guard_utils = require("./lib/ts-guard-utils.lua")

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

local repoRoot = path.resolve(debug.getinfo(1).source:match("@(.*)"), "..")
local scanRoots = resolveSourceRoots(repoRoot, {"src/plugin-sdk", "packages"})
local cachedInventoryPromise = nil

local function compareEntries(left, right)
  local fileComp = left.file < right.file and -1 or (left.file > right.file and 1 or 0)
  if fileComp ~= 0 then return fileComp end
  
  local lineComp = left.line - right.line
  if lineComp ~= 0 then return lineComp end
  
  local kindComp = left.kind < right.kind and -1 or (left.kind > right.kind and 1 or 0)
  if kindComp ~= 0 then return kindComp end
  
  return left.specifier < right.specifier and -1 or (left.specifier > right.specifier and 1 or 0)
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
  return verb .. " bundled plugin file from sdk/package boundary"
end

local function shouldSkipFile(filePath)
  local relativeFile = normalizeRepoPath(repoRoot, filePath)
  return string.sub(relativeFile, 1, #("packages/plugin-sdk/dist/")) == "packages/plugin-sdk/dist/"
end

local function shouldParseSource(source)
  return string.find(source, BUNDLED_PLUGIN_PATH_PREFIX) ~= nil
end

local function scanImportBoundaryViolations(sourceFile, filePath)
  local entries = {}
  local relativeFile = normalizeRepoPath(repoRoot, filePath)

  visitModuleSpecifiers(ts, sourceFile, function(specInfo)
    local kind = specInfo.kind
    local specifier = specInfo.specifier
    local specifierNode = specInfo.specifierNode
    
    local resolvedPath = resolveRepoSpecifier(repoRoot, specifier, filePath)
    if not resolvedPath or string.sub(resolvedPath, 1, #BUNDLED_PLUGIN_PATH_PREFIX) ~= BUNDLED_PLUGIN_PATH_PREFIX then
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

local function collectSdkPackageExtensionImportBoundaryInventory()
  if cachedInventoryPromise then
    return cachedInventoryPromise
  end

  local co = coroutine.create(function()
    local files = collectTypeScriptFilesFromRoots(scanRoots)
    local filtered_files = {}
    
    for _, filePath in ipairs(files) do
      if not shouldSkipFile(filePath) then
        table.insert(filtered_files, filePath)
      end
    end
    
    table.sort(filtered_files, function(left, right)
      return normalizeRepoPath(repoRoot, left) < normalizeRepoPath(repoRoot, right)
    end)
    
    local result = collectTypeScriptInventory({
      ts = ts,
      files = filtered_files,
      compareEntries = compareEntries,
      collectEntries = function(sourceFile, filePath)
        return scanImportBoundaryViolations(sourceFile, filePath)
      end,
      shouldParseSource = shouldParseSource,
    })
    
    return result
  end)
  
  local success, inventory = coroutine.resume(co)
  if not success then
    cachedInventoryPromise = nil
    error(inventory)
  end
  
  cachedInventoryPromise = inventory
  return inventory
end

local function formatInventoryHuman(inventory)
  if #inventory == 0 then
    return "Rule: src/plugin-sdk/** and packages/** must not import bundled plugin files\nNo sdk/package import boundary violations found."
  end

  local lines = {
    "Rule: src/plugin-sdk/** and packages/** must not import bundled plugin files",
    "SDK/package extension import boundary inventory:",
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
  
  local inventory = collectSdkPackageExtensionImportBoundaryInventory()

  if json then
    writeLine(io.stdout, require("cjson").encode(inventory, true))
  else
    writeLine(io.stdout, formatInventoryHuman(inventory))
    local status = (#inventory == 0) and "Boundary is clean." or "Boundary has violations."
    writeLine(io.stdout, status)
  end

  return (#inventory == 0) and 0 or 1
end

runAsScript(debug.getinfo(1).source, main)

return {
  collectSdkPackageExtensionImportBoundaryInventory = collectSdkPackageExtensionImportBoundaryInventory,
  main = main
}
