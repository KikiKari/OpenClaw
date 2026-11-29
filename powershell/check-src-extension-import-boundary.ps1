#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "6f531d14940b644144e76c64cfccfc7a67fcb89316fc0907770b69d9c8fd6c1f", "source_sha256": "43893da7a369d263cc790a04340e3ed1d70cb88ee6d81cdd172ddcdedb8ac1d2", "target_language": "powershell"}
# check-src-extension-import-boundary.mjs — portiert nach powershell
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-src-extension-import-boundary.mjs
# Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

$ErrorActionPreference = "Stop"

# Define constants
$BUNDLED_PLUGIN_PATH_PREFIX = "bundled-plugins://"

# Helper functions
function Get-NormalizedRepoPath {
    param (
        [string]$repoRoot,
        [string]$filePath
    )
    $relativePath = Resolve-Path -Path $filePath -RelativeBasePath $repoRoot
    return $relativePath.Replace("\", "/").TrimStart(".")
}

function Resolve-RepoSpecifier {
    param (
        [string]$repoRoot,
        [string]$specifier,
        [string]$filePath
    )
    # Simplified resolution logic based on the original implementation
    if ($specifier.StartsWith($BUNDLED_PLUGIN_PATH_PREFIX)) {
        return $specifier
    }
    return $null
}

function Test-ShouldSkipFile {
    param ([string]$filePath)
    $relativeFile = Get-NormalizedRepoPath -repoRoot $repoRoot -filePath $filePath
    return $relativeFile.EndsWith(".test.ts") -or
           $relativeFile.EndsWith(".test.tsx") -or
           $relativeFile.EndsWith(".e2e.test.ts") -or
           $relativeFile.EndsWith(".e2e.test.tsx")
}

function Test-ShouldParseSource {
    param ([string]$source)
    return $source.Contains($BUNDLED_PLUGIN_PATH_PREFIX)
}

function Format-Line {
    param ([int]$lineNumber)
    return $lineNumber
}

function Compare-Entries {
    param ($left, $right)
    $fileComparison = [System.String]::Compare($left.file, $right.file)
    if ($fileComparison -ne 0) { return $fileComparison }
    
    $lineComparison = $left.line - $right.line
    if ($lineComparison -ne 0) { return $lineComparison }
    
    $kindComparison = [System.String]::Compare($left.kind, $right.kind)
    if ($kindComparison -ne 0) { return $kindComparison }
    
    return [System.String]::Compare($left.specifier, $right.specifier)
}

function Classify-ResolvedExtensionReason {
    param ([string]$kind)
    switch ($kind) {
        "export" { return "re-exports bundled plugin file from src boundary" }
        "dynamic-import" { return "dynamically imports bundled plugin file from src boundary" }
        default { return "imports bundled plugin file from src boundary" }
    }
}

function Scan-ImportBoundaryViolations {
    param (
        [string]$sourceContent,
        [string]$filePath
    )
    $entries = @()
    $relativeFile = Get-NormalizedRepoPath -repoRoot $repoRoot -filePath $filePath
    
    # Simple regex-based parsing for demonstration purposes
    $lines = $sourceContent.Split("`n")
    for ($i = 0; $i -lt $lines.Count; $i++) {
        $line = $lines[$i]
        if ($line -match '(import|from)\s+["'']([^"'']+)' -and $matches[2].StartsWith($BUNDLED_PLUGIN_PATH_PREFIX)) {
            $specifier = $matches[2]
            $kind = if ($line -match 'export') { "export" } elseif ($line -match 'import\(') { "dynamic-import" } else { "import" }
            $reason = Classify-ResolvedExtensionReason -kind $kind
            
            $entries += @{
                file = $relativeFile
                line = $i + 1
                kind = $kind
                specifier = $specifier
                resolvedPath = $specifier
                reason = $reason
            }
        }
    }
    
    return $entries
}

function Collect-TypeScriptFilesFromRoots {
    param ([array]$roots)
    $files = @()
    foreach ($root in $roots) {
        Get-ChildItem -Path $root -Recurse -Include "*.ts", "*.tsx" | ForEach-Object {
            $files += $_.FullName
        }
    }
    return $files
}

function Collect-TypeScriptInventory {
    param (
        [array]$files,
        [scriptblock]$collectEntries
    )
    $allEntries = @()
    foreach ($file in $files) {
        if (Test-ShouldSkipFile -filePath $file) {
            continue
        }
        
        $content = Get-Content -Path $file -Raw
        if (-not (Test-ShouldParseSource -source $content)) {
            continue
        }
        
        $entries = & $collectEntries -sourceContent $content -filePath $file
        $allEntries += $entries
    }
    
    return $allEntries | Sort-Object { Compare-Entries $_ $null }
}

function Format-InventoryHuman {
    param ([array]$inventory)
    if ($inventory.Count -eq 0) {
        return "Rule: production src/** must not import bundled plugin files`nNo src import boundary violations found."
    }
    
    $lines = @(
        "Rule: production src/** must not import bundled plugin files"
        "Src extension import boundary inventory:"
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

# Main execution logic
$repoRoot = Split-Path -Parent $PSScriptRoot
$scanRoots = @("$repoRoot/src")

$cachedInventory = $null

function Collect-SrcExtensionImportBoundaryInventory {
    if ($cachedInventory) {
        return $cachedInventory
    }
    
    try {
        $files = Collect-TypeScriptFilesFromRoots -roots $scanRoots
        $inventory = Collect-TypeScriptInventory -files $files -collectEntries {
            param ($sourceContent, $filePath)
            return Scan-ImportBoundaryViolations -sourceContent $sourceContent -filePath $filePath
        }
        $cachedInventory = $inventory
        return $inventory
    } catch {
        $cachedInventory = $null
        throw
    }
}

function Main {
    param (
        [array]$argv = @(),
        [hashtable]$io = @{ stdout = [Console]::Out; stderr = [Console]::Error }
    )
    
    $json = $argv -contains "--json"
    $inventory = Collect-SrcExtensionImportBoundaryInventory
    
    if ($json) {
        $io.stdout.WriteLine(($inventory | ConvertTo-Json -Depth 10))
    } else {
        $io.stdout.WriteLine((Format-InventoryHuman -inventory $inventory))
        $message = if ($inventory.Count -eq 0) { "Boundary is clean." } else { "Boundary has violations." }
        $io.stdout.WriteLine($message)
    }
    
    return if ($inventory.Count -eq 0) { 0 } else { 1 }
}

# Run as script
if ($MyInvocation.InvocationName -ne '.') {
    exit (Main -argv $args)
}
