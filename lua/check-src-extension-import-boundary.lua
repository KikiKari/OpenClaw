#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "3973b232ae355b4d4ce6afff095fed060195e0be70d5e027534948e1e0e33815", "source_sha256": "43893da7a369d263cc790a04340e3ed1d70cb88ee6d81cdd172ddcdedb8ac1d2", "target_language": "lua"}
-- check-src-extension-import-boundary.mjs — portiert nach lua
-- Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-src-extension-import-boundary.mjs
-- Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

local path = require("path")
local url = require("url")
local ts = require("typescript")
local BUNDLED_PLUGIN_PATH_PREFIX = require("./lib/bundled-plugin-paths.mjs")
local collectTypeScriptInventory = require("./lib/guard-inventory-utils.mjs").collectTypeScriptInventory
local normalizeRepoPath = require("./lib/guard-inventory-utils.mjs").normalizeRepoPath
local resolveRepoSpecifier = require("./lib/guard-inventory-utils.mjs").resolveRepoSpecifier
local visitModuleSpecifiers = require("./lib/guard-inventory-utils.mjs").visitModuleSpecifiers
local writeLine = require("./lib/guard-inventory-utils.mjs").writeLine
local collectTypeScriptFilesFromRoots = require("./lib/ts-guard-utils.mjs").collectTypeScriptFilesFromRoots
local resolveSourceRoots = require("./lib/ts-guard-utils.mjs").resolveSourceRoots
local runAsScript = require("./lib/ts-guard-utils.mjs").runAsScript
local toLine = require("./lib/ts-guard-utils.mjs").toLine

local repoRoot = path.resolve(path.dirname(url.fileURLToPath(debug.getinfo(1).source:match("@(.*)"))), "..")
local scanRoots = resolveSourceRoots(repoRoot, {"src"})
local cachedInventoryPromise = nil

function compareEntries(left, right)
  return (
    left.file:localeCompare(right.file) or
    left.line - right.line or
    left.kind:localeCompare(right.kind) or
    left.specifier:localeCompare(right.specifier) or
    left.reason:localeCompare(right.reason)
  )
end

function classifyResolvedExtensionReason(kind)
  local verb
  if kind == "export" then
    verb = "re-exports"
  elseif kind == "dynamic-import" then
    verb = "dynamically imports"
  else
    verb = "imports"
  end
  return verb .. " bundled plugin file from src boundary"
end

function shouldSkipFile(filePath)
  local relativeFile = normalizeRepoPath(repoRoot, filePath)
  return (
    relativeFile:endsWith(".test.ts") or
    relativeFile:endsWith(".test.tsx") or
    relativeFile:endsWith(".e2e.test.ts") or
    relativeFile:endsWith(".e2e.test.tsx")
  )
end

function shouldParseSource(source)
  return source:includes(BUNDLED_PLUGIN_PATH_PREFIX)
end

function scanImportBoundaryViolations(sourceFile, filePath)
  local entries = {}
  local relativeFile = normalizeRepoPath(repoRoot, filePath)

  visitModuleSpecifiers(ts, sourceFile, function(specifierInfo)
    local kind = specifierInfo.kind
    local specifier = specifierInfo.specifier
    local specifierNode = specifierInfo.specifierNode
    
    local resolvedPath = resolveRepoSpecifier(repoRoot, specifier, filePath)
    if not resolvedPath or not resolvedPath:startsWith(BUNDLED_PLUGIN_PATH_PREFIX) then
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

function collectSrcExtensionImportBoundaryInventory()
  if cachedInventoryPromise then
    return cachedInventoryPromise
  end

  cachedInventoryPromise = coroutine.wrap(function()
    local files = collectTypeScriptFilesFromRoots(scanRoots)
    local filteredFiles = {}
    for _, filePath in ipairs(files) do
      if not shouldSkipFile(filePath) then
        table.insert(filteredFiles, filePath)
      end
    end
    
    table.sort(filteredFiles, function(left, right)
      return normalizeRepoPath(repoRoot, left):localeCompare(normalizeRepoPath(repoRoot, right)) < 0
    end)
    
    return collectTypeScriptInventory({
      ts = ts,
      files = filteredFiles,
      compareEntries = compareEntries,
      collectEntries = function(sourceFile, filePath)
        return scanImportBoundaryViolations(sourceFile, filePath)
      end,
      shouldParseSource = shouldParseSource,
    })
  end)

  local success, result = pcall(function()
    return coroutine.resume(cachedInventoryPromise)
  end)
  
  if not success then
    cachedInventoryPromise = nil
    error(result)
  end
  
  return result
end

function formatInventoryHuman(inventory)
  if #inventory == 0 then
    return "Rule: production src/** must not import bundled plugin files\nNo src import boundary violations found."
  end

  local lines = {
    "Rule: production src/** must not import bundled plugin files",
    "Src extension import boundary inventory:",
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

function main(argv, io)
  argv = argv or {}
  local streams = io or { stdout = io.stdout, stderr = io.stderr }
  local json = false
  for _, arg in ipairs(argv) do
    if arg == "--json" then
      json = true
      break
    end
  end
  
  local inventory = collectSrcExtensionImportBoundaryInventory()

  if json then
    writeLine(streams.stdout, require("json").encode(inventory, {indent = true}))
  else
    writeLine(streams.stdout, formatInventoryHuman(inventory))
    if #inventory == 0 then
      writeLine(streams.stdout, "Boundary is clean.")
    else
      writeLine(streams.stdout, "Boundary has violations.")
    end
  end

  return #inventory == 0 and 0 or 1
end

runAsScript(debug.getinfo(1).source:match("@(.*)"), main)
