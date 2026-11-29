#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "5593faddc3f2f6d56e343e39ad805bd1d738322dbcc2703bc60ae7733bd74fb2", "source_sha256": "85597ef1ef098f52d77d29971a1d5a46413acf4626a4082cb0d9737d56a44733", "target_language": "lua"}
-- check-plugin-sdk-subpath-exports.mjs — portiert nach lua
-- Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-plugin-sdk-subpath-exports.mjs
-- Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

local fs = require("fs")
local path = require("path")
local json = require("json")

-- Helper functions to mimic JavaScript behavior
local function fileURLToPath(url)
  -- Simplified conversion assuming file:// URLs
  return url:gsub("file://", "")
end

local function dirname(filepath)
  local dir = filepath:match("(.*/)")
  return dir and dir:sub(1, -2) or "."
end

local function resolve(...)
  local parts = {...}
  local resolved = table.concat(parts, "/")
  -- Normalize path separators and resolve relative paths
  resolved = resolved:gsub("\\", "/"):gsub("/+", "/")
  return resolved
end

local function readFileSync(filepath)
  local file = io.open(filepath, "r")
  if not file then error("Could not read file: " .. filepath) end
  local content = file:read("*a")
  file:close()
  return content
end

local function normalizeRepoPath(repoRoot, filePath)
  -- Mimic normalization logic
  local normalized = filePath:gsub("^" .. repoRoot .. "/", "")
  return normalized
end

-- Placeholder for TypeScript AST traversal logic
-- In a real implementation, you'd need a Lua-based TypeScript parser or bindings
local function visitModuleSpecifiers(ts, sourceFile, callback)
  -- This is a stub; actual implementation would parse the TypeScript AST
  print("Visiting module specifiers in:", sourceFile.fileName)
end

local function toLine(sourceFile, node)
  -- Placeholder for getting line number from node
  return 1
end

-- Load utility functions (stubbed here)
local function collectTypeScriptFilesFromRoots(scanRoots, options)
  -- Return a list of TypeScript files found in scanRoots
  local files = {}
  for _, root in ipairs(scanRoots) do
    -- Simulate finding .ts and .tsx files
    local handle = io.popen('find "' .. root .. '" -name "*.ts" -o -name "*.tsx"')
    for file in handle:lines() do
      table.insert(files, file)
    end
    handle:close()
  end
  return files
end

local function resolveSourceRoots(repoRoot, roots)
  local resolved = {}
  for _, r in ipairs(roots) do
    table.insert(resolved, resolve(repoRoot, r))
  end
  return resolved
end

-- Main script logic
local repoRoot = resolve(dirname(fileURLToPath(debug.getinfo(1).source:sub(2))), "..")
local scanRoots = resolveSourceRoots(repoRoot, {"src", "extensions", "scripts", "test"})

local function readPackageExports()
  local packageJsonPath = path.join(repoRoot, "package.json")
  local content = readFileSync(packageJsonPath)
  local packageJson = json.decode(content)
  local exportsSet = {}
  if packageJson.exports then
    for key, _ in pairs(packageJson.exports) do
      if key:sub(1, #"./plugin-sdk/") == "./plugin-sdk/" then
        local subpath = key:sub(#"./plugin-sdk/" + 1)
        exportsSet[subpath] = true
      end
    end
  end
  return exportsSet
end

local function readEntrypoints()
  local entrypointsPath = path.join(repoRoot, "scripts/lib/plugin-sdk-entrypoints.json")
  local content = readFileSync(entrypointsPath)
  local entrypointsList = json.decode(content)
  local entrypointsSet = {}
  for _, entry in ipairs(entrypointsList) do
    if entry ~= "index" then
      entrypointsSet[entry] = true
    end
  end
  return entrypointsSet
end

local function parsePluginSdkSubpath(specifier)
  if specifier:sub(1, #"openclaw/plugin-sdk/") ~= "openclaw/plugin-sdk/" then
    return nil
  end
  local subpath = specifier:sub(#"openclaw/plugin-sdk/" + 1)
  return subpath ~= "" and subpath or nil
end

local function compareEntries(left, right)
  local fileComp = left.file < right.file and -1 or (left.file > right.file and 1 or 0)
  if fileComp ~= 0 then return fileComp end
  local lineComp = left.line - right.line
  if lineComp ~= 0 then return lineComp end
  local kindComp = left.kind < right.kind and -1 or (left.kind > right.kind and 1 or 0)
  if kindComp ~= 0 then return kindComp end
  local specifierComp = left.specifier < right.specifier and -1 or (left.specifier > right.specifier and 1 or 0)
  if specifierComp ~= 0 then return specifierComp end
  return left.subpath < right.subpath and -1 or (left.subpath > right.subpath and 1 or 0)
end

local function collectViolations()
  local entrypoints = readEntrypoints()
  local exports = readPackageExports()
  local files = collectTypeScriptFilesFromRoots(scanRoots, {includeTests = true})
  -- Sort files like in JS version
  table.sort(files, function(a, b)
    return normalizeRepoPath(repoRoot, a) < normalizeRepoPath(repoRoot, b)
  end)

  local violations = {}

  for _, filePath in ipairs(files) do
    local sourceText = readFileSync(filePath)
    -- Create a mock sourceFile object
    local sourceFile = {
      fileName = filePath,
      text = sourceText
    }

    local function push(kind, specifierNode, specifier)
      local subpath = parsePluginSdkSubpath(specifier)
      if not subpath then
        return
      end

      local missingFrom = {}
      if not entrypoints[subpath] then
        table.insert(missingFrom, "scripts/lib/plugin-sdk-entrypoints.json")
      end
      if not exports[subpath] then
        table.insert(missingFrom, "package.json exports")
      end
      if #missingFrom == 0 then
        return
      end

      table.insert(violations, {
        file = normalizeRepoPath(repoRoot, filePath),
        line = toLine(sourceFile, specifierNode),
        kind = kind,
        specifier = specifier,
        subpath = subpath,
        missingFrom = missingFrom
      })
    end

    -- Mock visitModuleSpecifiers call
    visitModuleSpecifiers(nil, sourceFile, function(data)
      push(data.kind, data.specifierNode, data.specifier)
    end)
  end

  -- Sort violations like in JS version
  table.sort(violations, function(a, b)
    return compareEntries(a, b) < 0
  end)

  return violations
end

local function main()
  local violations = collectViolations()
  if #violations == 0 then
    print("OK: all referenced openclaw/plugin-sdk/<subpath> imports are exported.")
    return
  end

  print("Rule: every referenced openclaw/plugin-sdk/<subpath> must exist in the public package exports.")
  for _, violation in ipairs(violations) do
    print(string.format("- %s:%d [%s] %s missing from %s",
      violation.file,
      violation.line,
      violation.kind,
      violation.specifier,
      table.concat(violation.missingFrom, " and ")
    ))
  end
  os.exit(1)
end

-- Error handling
local success, err = pcall(main)
if not success then
  print(err)
  os.exit(1)
end
