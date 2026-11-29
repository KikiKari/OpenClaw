#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "25508f9824a2a38d75574bf38373528e8f6130b39ee66d38843303e01b54b3fc", "source_sha256": "d9b4e806d025bc9d96c1d35eaaa712797b2788ab6927208d35b4aae6eb4ee453", "target_language": "lua"}
-- check-plugin-extension-import-boundary.mjs — portiert nach lua
-- Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-plugin-extension-import-boundary.mjs
-- Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

local fs = require("lfs")
local path = require("path")
local json = require("cjson")

local BUNDLED_PLUGIN_PATH_PREFIX = "src/plugins/"
local repoRoot = path.resolve(path.dirname(debug.getinfo(1, "S").source:sub(2)), "..")
local scanRoots = { path.join(repoRoot, "src", "plugins") }
local baselinePath = path.join(repoRoot, "test", "fixtures", "plugin-extension-import-boundary-inventory.json")

local bundledWebSearchProviders = {
    brave = true,
    firecrawl = true,
    gemini = true,
    grok = true,
    kimi = true,
    perplexity = true
}
local bundledWebSearchPluginIds = {
    brave = true,
    firecrawl = true,
    google = true,
    moonshot = true,
    perplexity = true,
    xai = true
}

local function normalizeRepoPath(root, filePath)
    return path.relative(root, filePath):gsub("\\", "/")
end

local function resolveRepoSpecifier(root, specifier, filePath)
    if specifier:sub(1, 1) == "." then
        local resolved = path.resolve(path.dirname(filePath), specifier)
        return normalizeRepoPath(root, resolved)
    elseif specifier:sub(1, #BUNDLED_PLUGIN_PATH_PREFIX) == BUNDLED_PLUGIN_PATH_PREFIX then
        return specifier
    end
    return nil
end

local function toLine(text, pos)
    local line = 1
    for i = 1, pos do
        if text:sub(i, i) == "\n" then
            line = line + 1
        end
    end
    return line
end

local function compareEntries(left, right)
    local fileComp = left.file < right.file and -1 or (left.file > right.file and 1 or 0)
    if fileComp ~= 0 then return fileComp end
    
    local lineComp = left.line - right.line
    if lineComp ~= 0 then return lineComp < 0 and -1 or (lineComp > 0 and 1 or 0) end
    
    local kindComp = left.kind < right.kind and -1 or (left.kind > right.kind and 1 or 0)
    if kindComp ~= 0 then return kindComp end
    
    return left.specifier < right.specifier and -1 or (left.specifier > right.specifier and 1 or 0)
end

local function classifyResolvedExtensionReason(kind, resolvedPath)
    local verb = 
        kind == "export" and "re-exports" or
        kind == "dynamic-import" and "dynamically imports" or
        "imports"
    
    if resolvedPath:match("^extensions/[^/]+/src/") then
        return verb .. " extension implementation from src/plugins"
    end
    
    if resolvedPath:match("^extensions/[^/]+/index%.[^/]+$") then
        return verb .. " extension entrypoint from src/plugins"
    end
    
    return verb .. " extension-owned file from src/plugins"
end

local function pushEntry(entries, entry)
    table.insert(entries, entry)
end

local function visitModuleSpecifiers(content, visitor)
    -- Simple regex-based visitor for module specifiers
    for lineNum, line in ipairs(content:split("\n")) do
        -- Match import/export statements
        local specifier = line:match("from%s+[\"'](%.[^\"']+)[\"']")
        if not specifier then
            specifier = line:match("import%(.-[\"'](%.[^\"']+)[\"']")  -- dynamic imports
        end
        
        if specifier then
            local kind = line:find("import%(") and "dynamic-import" or 
                        (line:find("export") and "export" or "import")
            visitor({
                kind = kind,
                specifier = specifier,
                specifierNode = { pos = 0 },  -- simplified position
                line = lineNum
            })
        end
    end
end

local function readFileContent(filePath)
    local file = io.open(filePath, "r")
    if not file then return nil end
    local content = file:read("*all")
    file:close()
    return content
end

local function scanImportBoundaryViolations(content, filePath)
    local entries = {}
    local relativeFile = normalizeRepoPath(repoRoot, filePath)

    visitModuleSpecifiers(content, function(specData)
        local resolvedPath = resolveRepoSpecifier(repoRoot, specData.specifier, filePath)
        if not resolvedPath or not resolvedPath:sub(1, #BUNDLED_PLUGIN_PATH_PREFIX) == BUNDLED_PLUGIN_PATH_PREFIX then
            return
        end
        
        pushEntry(entries, {
            file = relativeFile,
            line = specData.line,
            kind = specData.kind,
            specifier = specData.specifier,
            resolvedPath = resolvedPath,
            reason = classifyResolvedExtensionReason(specData.kind, resolvedPath)
        })
    end)
    
    return entries
end

local function scanWebSearchRegistrySmells(content, filePath)
    local relativeFile = normalizeRepoPath(repoRoot, filePath)
    if relativeFile ~= "src/plugins/web-search-providers.ts" then
        return {}
    end

    local entries = {}
    local lines = {}
    for line in content:gmatch("[^\r\n]+") do
        table.insert(lines, line)
    end
    
    for lineNumber, line in ipairs(lines) do
        if line:find("web%-search%-plugin%-factory%.js") then
            pushEntry(entries, {
                file = relativeFile,
                line = lineNumber,
                kind = "registry-smell",
                specifier = "../agents/tools/web-search-plugin-factory.js",
                resolvedPath = "src/agents/tools/web-search-plugin-factory.js",
                reason = "imports core-owned web search provider factory into plugin registry"
            })
        end

        local pluginMatch = line:match('pluginId:%s*"([^"]+)"')
        if pluginMatch and bundledWebSearchPluginIds[pluginMatch] then
            pushEntry(entries, {
                file = relativeFile,
                line = lineNumber,
                kind = "registry-smell",
                specifier = pluginMatch,
                resolvedPath = relativeFile,
                reason = "hardcodes bundled web search plugin ownership in core registry"
            })
        end

        local providerMatch = line:match('id:%s*"(brave|firecrawl|gemini|grok|kimi|perplexity)"')
        if providerMatch and bundledWebSearchProviders[providerMatch] then
            pushEntry(entries, {
                file = relativeFile,
                line = lineNumber,
                kind = "registry-smell",
                specifier = providerMatch,
                resolvedPath = relativeFile,
                reason = "hardcodes bundled web search provider metadata in core registry"
            })
        end
    end

    return entries
end

local function shouldSkipFile(filePath)
    local relativeFile = normalizeRepoPath(repoRoot, filePath)
    return relativeFile == "src/plugins/bundled-web-search-registry.ts" or
           relativeFile:sub(1, #"src/plugins/contracts/") == "src/plugins/contracts/" or
           relativeFile:match("^src/plugins/runtime/runtime-[^/]+-contract%.[cm]?[jt]s$")
end

local function collectTypeScriptFilesFromRoots(roots)
    local files = {}
    
    local function scanDir(dir)
        for file in lfs.dir(dir) do
            if file ~= "." and file ~= ".." then
                local fullPath = path.join(dir, file)
                local attr = lfs.attributes(fullPath)
                if attr.mode == "directory" then
                    scanDir(fullPath)
                elseif file:match("%.ts$") or file:match("%.tsx$") then
                    table.insert(files, fullPath)
                end
            end
        end
    end
    
    for _, root in ipairs(roots) do
        scanDir(root)
    end
    
    table.sort(files)
    return files
end

local cachedInventory = nil
local cachedExpectedInventory = nil

local function collectPluginExtensionImportBoundaryInventory()
    if cachedInventory then
        return cachedInventory
    end

    local files = collectTypeScriptFilesFromRoots(scanRoots)
    local filteredFiles = {}
    for _, filePath in ipairs(files) do
        if not shouldSkipFile(filePath) then
            table.insert(filteredFiles, filePath)
        end
    end
    
    local entries = {}
    for _, filePath in ipairs(filteredFiles) do
        local content = readFileContent(filePath)
        if content then
            local importViolations = scanImportBoundaryViolations(content, filePath)
            local registrySmells = scanWebSearchRegistrySmells(content, filePath)
            
            for _, entry in ipairs(importViolations) do
                table.insert(entries, entry)
            end
            for _, entry in ipairs(registrySmells) do
                table.insert(entries, entry)
            end
        end
    end
    
    -- Sort entries using compareEntries logic
    table.sort(entries, function(a, b)
        return compareEntries(a, b) < 0
    end)
    
    cachedInventory = entries
    return entries
end

local function readExpectedInventory()
    if cachedExpectedInventory then
        return cachedExpectedInventory
    end
    
    local file = io.open(baselinePath, "r")
    if not file then
        error("Could not read expected inventory file: " .. baselinePath)
    end
    
    local content = file:read("*all")
    file:close()
    
    cachedExpectedInventory = json.decode(content)
    return cachedExpectedInventory
end

local function diffInventoryEntries(expected, actual, compareFunc)
    local diffs = {}
    
    local i, j = 1, 1
    while i <= #expected or j <= #actual do
        if i > #expected then
            table.insert(diffs, { type = "added", entry = actual[j] })
            j = j + 1
        elseif j > #actual then
            table.insert(diffs, { type = "removed", entry = expected[i] })
            i = i + 1
        else
            local comp = compareFunc(expected[i], actual[j])
            if comp < 0 then
                table.insert(diffs, { type = "removed", entry = expected[i] })
                i = i + 1
            elseif comp > 0 then
                table.insert(diffs, { type = "added", entry = actual[j] })
                j = j + 1
            else
                i = i + 1
                j = j + 1
            end
        end
    end
    
    return diffs
end

local function diffInventory(expected, actual)
    return diffInventoryEntries(expected, actual, compareEntries)
end

local function formatInventoryHuman(inventory)
    if #inventory == 0 then
        return "Rule: src/plugins/** must not import bundled plugin files\nNo plugin import boundary violations found."
    end

    local lines = {
        "Rule: src/plugins/** must not import bundled plugin files",
        "Plugin extension import boundary inventory:"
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

local function formatEntry(entry)
    return entry.file .. ":" .. entry.line .. " [" .. entry.kind .. "] " .. entry.reason .. " (" .. entry.specifier .. " -> " .. entry.resolvedPath .. ")"
end

local function runBaselineInventoryCheck(opts)
    local actual = opts.collectActual()
    local expected = opts.readExpected()
    local diffs = opts.diffInventory(expected, actual)
    
    if #diffs == 0 then
        print(opts.formatInventoryHuman(actual))
        return 0
    end
    
    local added = {}
    local removed = {}
    for _, diff in ipairs(diffs) do
        if diff.type == "added" then
            table.insert(added, opts.formatEntry(diff.entry))
        else
            table.insert(removed, opts.formatEntry(diff.entry))
        end
    end
    
    if #added > 0 then
        print("NEW VIOLATIONS DETECTED:")
        for _, msg in ipairs(added) do
            print("  " .. msg)
        end
    end
    
    if #removed > 0 then
        print("VIOLATIONS REMOVED:")
        for _, msg in ipairs(removed) do
            print("  " .. msg)
        end
    end
    
    return #added > 0 and 1 or 0
end

local function runPluginExtensionImportBoundaryCheck(argv)
    argv = argv or {}
    return runBaselineInventoryCheck({
        collectActual = collectPluginExtensionImportBoundaryInventory,
        readExpected = readExpectedInventory,
        diffInventory = diffInventory,
        formatInventoryHuman = formatInventoryHuman,
        formatEntry = formatEntry
    })
end

local function main(argv)
    argv = argv or {}
    local exitCode = runPluginExtensionImportBoundaryCheck(argv)
    if exitCode ~= 0 then
        os.exit(exitCode)
    end
    return exitCode
end

-- Run if called as script
if arg and arg[0] and arg[0]:find("check-plugin-extension-import-boundary.lua", 1, true) then
    main(arg)
end

return {
    collectPluginExtensionImportBoundaryInventory = collectPluginExtensionImportBoundaryInventory,
    readExpectedInventory = readExpectedInventory,
    diffInventory = diffInventory,
    runPluginExtensionImportBoundaryCheck = runPluginExtensionImportBoundaryCheck,
    main = main
}
