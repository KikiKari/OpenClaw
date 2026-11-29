#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "58964644c860b15a1b7b8b9e5f0638aa325cfa9b8d6fb38ecccd84c5c61dcdb7", "source_sha256": "985a6e74b1c93d7da6785e84948f538b4b674666c43573cc204c1a016a1871ba", "target_language": "lua"}
-- check-web-fetch-provider-boundaries.mjs — portiert nach lua
-- Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-web-fetch-provider-boundaries.mjs
-- Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

local fs = require("lfs")
local json = require("cjson")

local repoRoot = arg[0]:match("(.+)/[^/]+$") or "."
repoRoot = repoRoot .. "/.."

local scanExtensions = {
  [".ts"] = true,
  [".js"] = true,
  [".mjs"] = true,
  [".cjs"] = true,
}

local ignoredDirNames = {
  [".artifacts"] = true,
  [".git"] = true,
  [".turbo"] = true,
  ["build"] = true,
  ["coverage"] = true,
  ["dist"] = true,
  ["extensions"] = true,
  ["node_modules"] = true,
}

local allowedFiles = {
  ["src/agents/tools/web-fetch.test-harness.ts"] = true,
  ["src/config/legacy-web-fetch.ts"] = true,
  ["src/config/zod-schema.agent-runtime.ts"] = true,
  ["src/secrets/target-registry-data.ts"] = true,
}

local suspiciousPatterns = {
  "fetchFirecrawlContent",
  "firecrawl%-fetch%-provider%.js",
  "createFirecrawlWebFetchProvider",
  'providerId:%s*"firecrawl"',
  'provider:%s*"firecrawl"',
  'id:%s*"firecrawl"',
}

local function fileExists(file)
  local f = io.open(file, "r")
  if f then
    f:close()
    return true
  end
  return false
end

local function readFile(file)
  local f = io.open(file, "r")
  if not f then return nil end
  local content = f:read("*all")
  f:close()
  return content
end

local function endsWith(str, ending)
  return ending == "" or str:sub(-#ending) == ending
end

local function startsWith(str, start)
  return str:sub(1, #start) == start
end

local function split(str, sep)
  local fields = {}
  local pattern = string.format("([^%s]+)", sep)
  str:gsub(pattern, function(c) fields[#fields+1] = c end)
  return fields
end

local function collectSourceFileContents(options)
  local files = {}
  local function scanDirectory(dir)
    for file in fs.dir(dir) do
      if file ~= "." and file ~= ".." then
        local fullPath = dir .. "/" .. file
        local attr = fs.attributes(fullPath)
        if attr.mode == "directory" then
          if not ignoredDirNames[file] then
            scanDirectory(fullPath)
          end
        elseif attr.mode == "file" then
          local ext = file:match("^.+(%.[^./]+)$")
          if ext and scanExtensions[ext] then
            local relativeFile = fullPath:sub(#options.repoRoot + 2)
            local content = readFile(fullPath)
            if content then
              table.insert(files, {
                relativeFile = relativeFile,
                content = content
              })
            end
          end
        end
      end
    end
  end

  for _, root in ipairs(options.scanRoots) do
    local fullPath = options.repoRoot .. "/" .. root
    if fs.attributes(fullPath) then
      scanDirectory(fullPath)
    end
  end

  return files
end

local function collectWebFetchProviderBoundaryViolations()
  local violations = {}
  local files = collectSourceFileContents({
    repoRoot = repoRoot,
    scanRoots = {"src"},
    scanExtensions = scanExtensions,
    ignoredDirNames = ignoredDirNames,
  })

  for _, fileData in ipairs(files) do
    local relativeFile = fileData.relativeFile
    local content = fileData.content

    if allowedFiles[relativeFile] or relativeFile:find("%.test%.") then
      goto continue
    end

    local lines = split(content, "\n")
    for lineIndex, line in ipairs(lines) do
      if not line:find("firecrawl") and not line:find("Firecrawl") then
        goto continue_line
      end

      local hasSuspiciousPattern = false
      for _, pattern in ipairs(suspiciousPatterns) do
        if line:find(pattern) then
          hasSuspiciousPattern = true
          break
        end
      end

      if not hasSuspiciousPattern then
        goto continue_line
      end

      table.insert(violations, {
        file = relativeFile,
        line = lineIndex,
        reason = "core web-fetch runtime/tooling contains Firecrawl-specific fetch logic"
      })

      ::continue_line::
    end

    ::continue::
  end

  -- Sort violations by file name and line number
  table.sort(violations, function(a, b)
    if a.file == b.file then
      return a.line < b.line
    else
      return a.file < b.file
    end
  end)

  return violations
end

local function main(argv, stdout, stderr)
  local args = argv or arg
  local jsonOutput = false
  
  for _, arg in ipairs(args) do
    if arg == "--json" then
      jsonOutput = true
      break
    end
  end

  local violations = collectWebFetchProviderBoundaryViolations()
  
  local writeStdout = stdout or io.write
  local writeStderr = stderr or io.stderr.write

  if jsonOutput then
    writeStdout(json.encode(violations) .. "\n")
  elseif #violations > 0 then
    for _, violation in ipairs(violations) do
      writeStderr(violation.file .. ":" .. violation.line .. " " .. violation.reason .. "\n")
    end
  end

  return #violations == 0 and 0 or 1
end

-- Run as script
if arg[0] == nil or arg[0]:find("check%-web%-fetch%-provider%-boundaries") then
  local exitCode = main(arg)
  if exitCode ~= 0 then
    os.exit(exitCode)
  end
end

return {
  collectWebFetchProviderBoundaryViolations = collectWebFetchProviderBoundaryViolations,
  main = main
}
