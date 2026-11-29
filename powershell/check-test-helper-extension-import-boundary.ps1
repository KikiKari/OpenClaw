#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "f56825c4baa1bee4da3f38ef7fb63b0510e5dd8b9ec6ad53fb28273027d2b8b0", "source_sha256": "a2bb6cadad0221dc458ec39d8757c24436eae2b030a5fe4dab46372ffa53b9fb", "target_language": "powershell"}
# check-test-helper-extension-import-boundary.mjs — portiert nach powershell
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-test-helper-extension-import-boundary.mjs
# Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

$repoRoot = Resolve-Path (Join-Path $PSScriptRoot "..")
$scanRoots = @()
foreach ($root in @("test/helpers")) {
    $scanRoots += Join-Path $repoRoot $root
}
$cachedInventoryPromise = $null

function Compare-Entries($left, $right) {
    $fileComparison = $left.file.CompareTo($right.file)
    if ($fileComparison -ne 0) {
        return $fileComparison
    }
    $lineComparison = $left.line - $right.line
    if ($lineComparison -ne 0) {
        return $lineComparison
    }
    $kindComparison = $left.kind.CompareTo($right.kind)
    if ($kindComparison -ne 0) {
        return $kindComparison
    }
    return $left.specifier.CompareTo($right.specifier)
}

function Classify-ResolvedExtensionReason($kind) {
    switch ($kind) {
        "export" { return "re-exports bundled plugin file from test helper boundary" }
        "dynamic-import" { return "dynamically imports bundled plugin file from test helper boundary" }
        default { return "imports bundled plugin file from test helper boundary" }
    }
}

function Scan-ImportBoundaryViolations($sourceFile, $filePath) {
    $entries = @()
    $relativeFile = $filePath.Replace($repoRoot, "").TrimStart("\")
    
    # In PowerShell we simulate visiting module specifiers by parsing the file content
    $content = Get-Content $filePath -Raw
    $lines = Get-Content $filePath
    
    for ($i = 0; $i -lt $lines.Count; $i++) {
        $line = $lines[$i]
        
        # Match import statements
        if ($line -match 'import\s+(?:.*from\s+)?["''](\.[^"''\s]+)["'']' -or 
            $line -match 'import\s*\(\s*["''](\.[^"''\s]+)["'']\s*\)' -or
            $line -match 'from\s+["''](\.[^"''\s]+)["'']') {
            
            $specifier = $matches[1]
            if ($specifier.StartsWith("./") -or $specifier.StartsWith("../")) {
                # Resolve relative path
                $specifierDir = Split-Path $filePath -Parent
                $resolvedPath = Resolve-Path (Join-Path $specifierDir $specifier) -ErrorAction SilentlyContinue
                
                if ($resolvedPath -and $resolvedPath.Path.Contains("bundled-plugins")) {
                    $kind = if ($line -match 'import\s*\(') { "dynamic-import" } elseif ($line -match 'export') { "export" } else { "import" }
                    
                    $entries += @{
                        file = $relativeFile
                        line = $i + 1
                        kind = $kind
                        specifier = $specifier
                        resolvedPath = $resolvedPath.Path
                        reason = Classify-ResolvedExtensionReason $kind
                    }
                }
            }
        }
    }
    
    return $entries
}

function Collect-TypeScriptFilesFromRoots($roots) {
    $files = @()
    foreach ($root in $roots) {
        if (Test-Path $root) {
            $files += Get-ChildItem -Path $root -Recurse -Filter "*.ts" | Where-Object { !$_.Name.EndsWith(".d.ts") }
        }
    }
    return $files
}

function Normalize-RepoPath($repoRoot, $path) {
    if ($path.PSPath) {
        $path = $path.FullName
    }
    return $path.Replace($repoRoot, "").TrimStart("\")
}

function Collect-TypeScriptInventory($params) {
    $entries = @()
    $files = $params.files
    
    foreach ($file in $files) {
        $filePath = $file.FullName
        $sourceFile = @{ Content = Get-Content $filePath -Raw }
        $violations = Scan-ImportBoundaryViolations $sourceFile $filePath
        $entries += $violations
    }
    
    $sortedEntries = $entries | Sort-Object @{Expression={Compare-Entries $_ $_}; Ascending=$true}
    return $sortedEntries
}

function Collect-TestHelperExtensionImportBoundaryInventory() {
    if ($cachedInventoryPromise) {
        return $cachedInventoryPromise
    }
    
    $scriptBlock = {
        $files = Collect-TypeScriptFilesFromRoots $using:scanRoots
        $normalizedFiles = @()
        foreach ($file in $files) {
            $normalizedFiles += @{ File = $file; Normalized = Normalize-RepoPath $using:repoRoot $file.FullName }
        }
        $sortedFiles = $normalizedFiles | Sort-Object Normalized
        
        $inventoryParams = @{
            files = $sortedFiles | ForEach-Object { $_.File }
        }
        
        return Collect-TypeScriptInventory $inventoryParams
    }
    
    $cachedInventoryPromise = & $scriptBlock
    return $cachedInventoryPromise
}

function Format-InventoryHuman($inventory) {
    if ($inventory.Count -eq 0) {
        return "Rule: test/helpers/** must not import bundled plugin files directly`nNo test-helper import boundary violations found."
    }
    
    $lines = @(
        "Rule: test/helpers/** must not import bundled plugin files directly"
        "Test-helper extension import boundary inventory:"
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

function Write-Line($stream, $text) {
    if ($stream -eq $stdout) {
        Write-Output $text
    } else {
        Write-Error $text
    }
}

function Main($argv = $args, $io = $null) {
    $stdout = if ($io -and $io.stdout) { $io.stdout } else { [System.Console]::Out }
    $stderr = if ($io -and $io.stderr) { $io.stderr } else { [System.Console]::Error }
    
    $json = $argv -contains "--json"
    $inventory = Collect-TestHelperExtensionImportBoundaryInventory
    
    if ($json) {
        $jsonOutput = $inventory | ConvertTo-Json -Depth 10
        Write-Line $stdout $jsonOutput
    } else {
        $output = Format-InventoryHuman $inventory
        Write-Line $stdout $output
        $status = if ($inventory.Count -eq 0) { "Boundary is clean." } else { "Boundary has violations." }
        Write-Line $stdout $status
    }
    
    return if ($inventory.Count -eq 0) { 0 } else { 1 }
}

# Run as script
if ($MyInvocation.InvocationName -eq '-' -or $MyInvocation.ScriptName -eq $PSCommandPath) {
    exit (Main)
}
