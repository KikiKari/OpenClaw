#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "937d6ed6481c4fa1b6c93b7b0c41ea4e49aa1d3b22f05938352965b445ddd0c8", "source_sha256": "d9b4e806d025bc9d96c1d35eaaa712797b2788ab6927208d35b4aae6eb4ee453", "target_language": "powershell"}
# check-plugin-extension-import-boundary.mjs — portiert nach powershell
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-plugin-extension-import-boundary.mjs
# Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

param(
    [string[]]$Arguments = $args
)

# PowerShell does not have direct equivalents for Node.js modules
# We'll implement the core functionality using PowerShell cmdlets and .NET methods

$ErrorActionPreference = "Stop"

# Define constants
$BUNDLED_PLUGIN_PATH_PREFIX = "src/plugins/"
$repoRoot = Join-Path $PSScriptRoot ".."
$scanRoots = @("$repoRoot/src/plugins")
$baselinePath = Join-Path $repoRoot "test/fixtures/plugin-extension-import-boundary-inventory.json"

# Caching variables
$cachedInventory = $null
$cachedExpectedInventory = $null

$bundledWebSearchProviders = @("brave", "firecrawl", "gemini", "grok", "kimi", "perplexity")
$bundledWebSearchPluginIds = @("brave", "firecrawl", "google", "moonshot", "perplexity", "xai")

function Compare-Entries {
    param(
        [object]$left,
        [object]$right
    )
    
    $fileComparison = $left.file.CompareTo($right.file)
    if ($fileComparison -ne 0) { return $fileComparison }
    
    $lineComparison = $left.line - $right.line
    if ($lineComparison -ne 0) { return $lineComparison }
    
    $kindComparison = $left.kind.CompareTo($right.kind)
    if ($kindComparison -ne 0) { return $kindComparison }
    
    $specifierComparison = $left.specifier.CompareTo($right.specifier)
    if ($specifierComparison -ne 0) { return $specifierComparison }
    
    return $left.reason.CompareTo($right.reason)
}

function Classify-ResolvedExtensionReason {
    param(
        [string]$kind,
        [string]$resolvedPath
    )
    
    $verb = switch ($kind) {
        "export" { "re-exports" }
        "dynamic-import" { "dynamically imports" }
        default { "imports" }
    }
    
    if ($resolvedPath -match "^extensions/[^/]+/src/") {
        return "$verb extension implementation from src/plugins"
    }
    
    if ($resolvedPath -match "^extensions/[^/]+/index\.[^/]+$") {
        return "$verb extension entrypoint from src/plugins"
    }
    
    return "$verb extension-owned file from src/plugins"
}

function Push-Entry {
    param(
        [ref]$entries,
        [object]$entry
    )
    
    $entries.Value += $entry
}

function Scan-ImportBoundaryViolations {
    param(
        [string]$filePath,
        [string]$fileContent
    )
    
    $entries = @()
    $relativeFile = Normalize-RepoPath $repoRoot $filePath
    
    # Find import statements in the file content
    $lines = $fileContent -split "`r?`n"
    for ($i = 0; $i -lt $lines.Count; $i++) {
        $line = $lines[$i]
        $lineNumber = $i + 1
        
        # Match various import patterns
        if ($line -match '(import\s+.*from\s+["''])(.*?)(["''])' -or 
            $line -match '(import\s*\()(.*)' -or
            $line -match '(require\()(.*)') {
            
            $specifier = $matches[2]
            
            # Check if it's a bundled plugin path
            if ($specifier.StartsWith($BUNDLED_PLUGIN_PATH_PREFIX)) {
                $resolvedPath = Resolve-RepoSpecifier $repoRoot $specifier $filePath
                $kind = "import"
                
                if ($line -match "export") { $kind = "export" }
                if ($line -match "import\(") { $kind = "dynamic-import" }
                
                $reason = Classify-ResolvedExtensionReason $kind $resolvedPath
                
                $entries += [PSCustomObject]@{
                    file = $relativeFile
                    line = $lineNumber
                    kind = $kind
                    specifier = $specifier
                    resolvedPath = $resolvedPath
                    reason = $reason
                }
            }
        }
    }
    
    return $entries
}

function Scan-WebSearchRegistrySmells {
    param(
        [string]$filePath,
        [string]$fileContent
    )
    
    $relativeFile = Normalize-RepoPath $repoRoot $filePath
    if ($relativeFile -ne "src/plugins/web-search-providers.ts") {
        return @()
    }
    
    $entries = @()
    $lines = $fileContent -split "`r?`n"
    
    for ($i = 0; $i -lt $lines.Count; $i++) {
        $line = $lines[$i]
        $lineNumber = $i + 1
        
        if ($line.Contains("web-search-plugin-factory.js")) {
            $entries += [PSCustomObject]@{
                file = $relativeFile
                line = $lineNumber
                kind = "registry-smell"
                specifier = "../agents/tools/web-search-plugin-factory.js"
                resolvedPath = "src/agents/tools/web-search-plugin-factory.js"
                reason = "imports core-owned web search provider factory into plugin registry"
            }
        }
        
        # Check for pluginId pattern
        if ($line -match 'pluginId:\s*"([^"]+)"') {
            $pluginId = $matches[1]
            if ($bundledWebSearchPluginIds -contains $pluginId) {
                $entries += [PSCustomObject]@{
                    file = $relativeFile
                    line = $lineNumber
                    kind = "registry-smell"
                    specifier = $pluginId
                    resolvedPath = $relativeFile
                    reason = "hardcodes bundled web search plugin ownership in core registry"
                }
            }
        }
        
        # Check for provider id pattern
        if ($line -match 'id:\s*"(brave|firecrawl|gemini|grok|kimi|perplexity)"') {
            $providerId = $matches[1]
            if ($bundledWebSearchProviders -contains $providerId) {
                $entries += [PSCustomObject]@{
                    file = $relativeFile
                    line = $lineNumber
                    kind = "registry-smell"
                    specifier = $providerId
                    resolvedPath = $relativeFile
                    reason = "hardcodes bundled web search provider metadata in core registry"
                }
            }
        }
    }
    
    return $entries
}

function Should-SkipFile {
    param([string]$filePath)
    
    $relativeFile = Normalize-RepoPath $repoRoot $filePath
    return (
        $relativeFile -eq "src/plugins/bundled-web-search-registry.ts" -or
        $relativeFile.StartsWith("src/plugins/contracts/") -or
        $relativeFile -match "^src/plugins/runtime/runtime-[^/]+-contract\.[cm]?[jt]s$"
    )
}

function Normalize-RepoPath {
    param(
        [string]$repoRoot,
        [string]$filePath
    )
    
    # Convert to relative path
    if (Test-Path $filePath) {
        $relativePath = Resolve-Path -Relative $filePath
        return $relativePath.TrimStart(".\").Replace("\", "/")
    }
    return $filePath.Replace("\", "/")
}

function Resolve-RepoSpecifier {
    param(
        [string]$repoRoot,
        [string]$specifier,
        [string]$filePath
    )
    
    # Simple resolution logic - in real implementation this would be more complex
    if ($specifier.StartsWith($BUNDLED_PLUGIN_PATH_PREFIX)) {
        return $specifier
    }
    return $null
}

function Collect-TypeScriptFilesFromRoots {
    param([string[]]$roots)
    
    $files = @()
    foreach ($root in $roots) {
        if (Test-Path $root) {
            $tsFiles = Get-ChildItem -Path $root -Recurse -Include "*.ts", "*.tsx" | Where-Object { !$_.PSIsContainer }
            $files += $tsFiles.FullName
        }
    }
    return $files
}

function Collect-PluginExtensionImportBoundaryInventory {
    if ($cachedInventory) {
        return $cachedInventory
    }
    
    try {
        $allFiles = Collect-TypeScriptFilesFromRoots $scanRoots
        $filteredFiles = $allFiles | Where-Object { !(Should-SkipFile $_) }
        $sortedFiles = $filteredFiles | Sort-Object { Normalize-RepoPath $repoRoot $_ }
        
        $entries = @()
        
        foreach ($filePath in $sortedFiles) {
            if (Test-Path $filePath) {
                $content = Get-Content -Path $filePath -Raw
                
                # Scan for import boundary violations
                $violationEntries = Scan-ImportBoundaryViolations $filePath $content
                $entries += $violationEntries
                
                # Scan for web search registry smells
                $smellEntries = Scan-WebSearchRegistrySmells $filePath $content
                $entries += $smellEntries
            }
        }
        
        # Sort entries
        $sortedEntries = $entries | Sort-Object { 
            $_.file, 
            $_.line, 
            $_.kind, 
            $_.specifier, 
            $_.reason | ForEach-Object { 
                Compare-Entries $_ $_ 
            } 
        }
        
        $cachedInventory = $sortedEntries
        return $cachedInventory
    }
    catch {
        $cachedInventory = $null
        throw
    }
}

function Read-ExpectedInventory {
    if ($cachedExpectedInventory) {
        return $cachedExpectedInventory
    }
    
    try {
        if (Test-Path $baselinePath) {
            $content = Get-Content -Path $baselinePath -Raw
            $cachedExpectedInventory = $content | ConvertFrom-Json
            return $cachedExpectedInventory
        }
    }
    catch {
        $cachedExpectedInventory = $null
        throw
    }
}

function Diff-Inventory {
    param(
        [object]$expected,
        [object]$actual
    )
    
    # Simplified diff implementation
    $diff = [PSCustomObject]@{
        added = @()
        removed = @()
        unchanged = @()
    }
    
    # Convert to hashtable for easier comparison
    $expectedMap = @{}
    $actualMap = @{}
    
    if ($expected) {
        foreach ($item in $expected) {
            $key = "$($item.file):$($item.line):$($item.specifier)"
            $expectedMap[$key] = $item
        }
    }
    
    if ($actual) {
        foreach ($item in $actual) {
            $key = "$($item.file):$($item.line):$($item.specifier)"
            $actualMap[$key] = $item
        }
    }
    
    # Find added items
    foreach ($key in $actualMap.Keys) {
        if (-not $expectedMap.ContainsKey($key)) {
            $diff.added += $actualMap[$key]
        }
    }
    
    # Find removed items
    foreach ($key in $expectedMap.Keys) {
        if (-not $actualMap.ContainsKey($key)) {
            $diff.removed += $expectedMap[$key]
        }
    }
    
    # Find unchanged items
    foreach ($key in $expectedMap.Keys) {
        if ($actualMap.ContainsKey($key)) {
            $diff.unchanged += $expectedMap[$key]
        }
    }
    
    return $diff
}

function Format-InventoryHuman {
    param([object[]]$inventory)
    
    if ($inventory.Count -eq 0) {
        return "Rule: src/plugins/** must not import bundled plugin files`nNo plugin import boundary violations found."
    }
    
    $lines = @(
        "Rule: src/plugins/** must not import bundled plugin files"
        "Plugin extension import boundary inventory:"
    )
    
    $activeFile = ""
    foreach ($entry in $inventory) {
        if ($entry.file -ne $activeFile) {
            $activeFile = $entry.file
            $lines += $activeFile
        }
        $lines += "  - line $($entry.line) [$($entry.kind)] $($entry.reason)"
        $lines += "    specifier: $($entry.specifier)"
        $lines += "    resolved: $($entry.resolvedPath)"
    }
    
    return ($lines -join "`n")
}

function Format-Entry {
    param([object]$entry)
    
    return "$($entry.file):$($entry.line) [$($entry.kind)] $($entry.reason) ($($entry.specifier) -> $($entry.resolvedPath))"
}

function Run-BaselineInventoryCheck {
    param(
        [scriptblock]$collectActual,
        [scriptblock]$readExpected,
        [scriptblock]$diffInventory,
        [scriptblock]$formatInventoryHuman,
        [scriptblock]$formatEntry
    )
    
    try {
        # Get actual inventory
        $actual = & $collectActual
        
        # Try to get expected inventory
        try {
            $expected = & $readExpected
        }
        catch {
            Write-Host "No baseline found. Creating initial baseline at $baselinePath"
            $actual | ConvertTo-Json -Depth 10 | Out-File -FilePath $baselinePath -Encoding UTF8
            return 0
        }
        
        # Compare inventories
        $diff = & $diffInventory $expected $actual
        
        if ($diff.added.Count -gt 0 -or $diff.removed.Count -gt 0) {
            if ($diff.added.Count -gt 0) {
                Write-Host "NEW VIOLATIONS DETECTED:"
                foreach ($entry in $diff.added) {
                    Write-Host ("  " + (& $formatEntry $entry))
                }
            }
            
            if ($diff.removed.Count -gt 0) {
                Write-Host "VIOLATIONS REMOVED:"
                foreach ($entry in $diff.removed) {
                    Write-Host ("  " + (& $formatEntry $entry))
                }
            }
            
            Write-Host ""
            Write-Host "To update baseline after fixing violations:"
            Write-Host "  cp test/fixtures/plugin-extension-import-boundary-inventory.json test/fixtures/plugin-extension-import-boundary-inventory.json.bak"
            Write-Host "  node check-plugin-extension-import-boundary.mjs --update-baseline"
            return 1
        }
        else {
            Write-Host (& $formatInventoryHuman $actual)
            return 0
        }
    }
    catch {
        Write-Error "Error running baseline inventory check: $_"
        return 1
    }
}

function Main {
    param([string[]]$argv = $Arguments)
    
    # Parse arguments
    $updateBaseline = $false
    if ($argv -contains "--update-baseline") {
        $updateBaseline = $true
    }
    
    if ($updateBaseline) {
        try {
            $inventory = Collect-PluginExtensionImportBoundaryInventory
            $inventory | ConvertTo-Json -Depth 10 | Out-File -FilePath $baselinePath -Encoding UTF8
            Write-Host "Updated baseline at $baselinePath"
            return 0
        }
        catch {
            Write-Error "Failed to update baseline: $_"
            return 1
        }
    }
    else {
        $exitCode = Run-BaselineInventoryCheck `
            -collectActual { Collect-PluginExtensionImportBoundaryInventory } `
            -readExpected { Read-ExpectedInventory } `
            -diffInventory { param($expected, $actual) Diff-Inventory $expected $actual } `
            -formatInventoryHuman { param($inventory) Format-InventoryHuman $inventory } `
            -formatEntry { param($entry) Format-Entry $entry }
        
        return $exitCode
    }
}

# Run main function if script is executed directly
if ($MyInvocation.InvocationName -eq $MyInvocation.MyCommand.Name) {
    $exitCode = Main $Arguments
    exit $exitCode
}
