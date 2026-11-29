#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "73840365d85ef625f98fe6d489a239b15b49a1d3aee22b424b9b2ff306e13e8a", "source_sha256": "0c549653d85cf2b19a726227a8686244710c20aeda9967f5647915667bbe0712", "target_language": "powershell"}
# check-plugin-sdk-exports.mjs — portiert nach powershell
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-plugin-sdk-exports.mjs
# Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

<#
.SYNOPSIS
Verifies that the root plugin-sdk runtime surface is present in the compiled
dist output.

.DESCRIPTION
Run after `pnpm build` to catch missing root exports or leaked repo-only type
aliases before release.
#>

# Import required modules
using namespace System.IO
using namespace System.Collections.Generic

# Get script directory
$scriptDir = Split-Path $MyInvocation.MyCommand.Path -Parent
$distDir = Join-Path $scriptDir ".." "dist" "plugin-sdk"
$distFile = Join-Path $distDir "index.js"

# Check if dist file exists
if (-not (Test-Path $distFile)) {
    Write-Error "ERROR: dist/plugin-sdk/index.js not found. Run `pnpm build` first."
    exit 1
}

# Read file content
$content = Get-Content $distFile -Raw

# Extract the final export statement from the compiled output.
# tsdown/rolldown emits a single `export { ... }` at the end of the file.
$exportMatch = [regex]::Match($content, "export\s*\{([^}]+)\}\s*;?\s*$")
if (-not $exportMatch.Success) {
    Write-Error "ERROR: Could not find export statement in dist/plugin-sdk/index.js"
    exit 1
}

# Process exported names
$exportedNames = @()
$exportMatch.Groups[1].Value -split "," | ForEach-Object {
    $trimmed = $_.Trim()
    if ($trimmed) {
        # Handle `foo as bar` aliases — the exported name is the `bar` part
        $parts = $trimmed -split '\s+as\s+'
        $exportedNames += $parts[-1].Trim()
    }
}

$exportSet = [HashSet[string]]::new($exportedNames)

# Required exports
$requiredRuntimeShimEntries = @("compat.js", "root-alias.cjs")

# The root plugin-sdk entry intentionally stays tiny. Keep this list aligned
# with src/plugin-sdk/index.ts runtime exports.
$requiredExports = @(
    "emptyPluginConfigSchema"
    "onDiagnosticEvent"
    "registerContextEngine"
    "delegateCompactionToRuntime"
)

# Check for missing exports
$missing = 0
foreach ($name in $requiredExports) {
    if (-not $exportSet.Contains($name)) {
        Write-Error "MISSING EXPORT: $name"
        $missing++
    }
}

# Import plugin-sdk subpaths from JSON file
$subpathsFile = Join-Path $scriptDir ".." "lib" "plugin-sdk-subpaths.json"
if (Test-Path $subpathsFile) {
    $pluginSdkSubpaths = Get-Content $subpathsFile | ConvertFrom-Json
} else {
    $pluginSdkSubpaths = @()
}

# Check subpath files
foreach ($entry in $pluginSdkSubpaths) {
    $jsPath = Join-Path $distDir "$entry.js"
    $dtsPath = Join-Path $distDir "$entry.d.ts"
    
    if (-not (Test-Path $jsPath)) {
        Write-Error "MISSING SUBPATH JS: dist/plugin-sdk/$entry.js"
        $missing++
    }
    if (-not (Test-Path $dtsPath)) {
        Write-Error "MISSING SUBPATH DTS: dist/plugin-sdk/$entry.d.ts"
        $missing++
    }
}

# Check runtime shim files
foreach ($entry in $requiredRuntimeShimEntries) {
    $shimPath = Join-Path $distDir $entry
    if (-not (Test-Path $shimPath)) {
        Write-Error "MISSING RUNTIME SHIM: dist/plugin-sdk/$entry"
        $missing++
    }
}

# Report errors if any missing
if ($missing -gt 0) {
    Write-Error "`nERROR: $missing required plugin-sdk artifact(s) missing (named exports or subpath files)."
    Write-Error "This will break published plugin-sdk artifacts."
    Write-Error "Check src/plugin-sdk/index.ts, generated d.ts rewrites, subpath entries, and rebuild."
    exit 1
}

Write-Host "OK: All $($requiredExports.Length) required plugin-sdk exports verified."
