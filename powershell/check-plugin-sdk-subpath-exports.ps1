#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "c4a99143e8ebcd46642cac4bb8390238d29c8e43b54cb618f5627aa3c21029a2", "source_sha256": "85597ef1ef098f52d77d29971a1d5a46413acf4626a4082cb0d9737d56a44733", "target_language": "powershell"}
# check-plugin-sdk-subpath-exports.mjs — portiert nach powershell
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-plugin-sdk-subpath-exports.mjs
# Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

$repoRoot = Resolve-Path (Join-Path $PSScriptRoot "..")
$scanRoots = @()
foreach ($root in @("src", "extensions", "scripts", "test")) {
    $fullPath = Join-Path $repoRoot $root
    if (Test-Path $fullPath) {
        $scanRoots += $fullPath
    }
}

function Read-PackageExports {
    $packageJsonPath = Join-Path $repoRoot "package.json"
    $packageJson = Get-Content $packageJsonPath | ConvertFrom-Json
    $exports = @()
    if ($null -ne $packageJson.exports) {
        foreach ($key in $packageJson.exports.PSObject.Properties.Name) {
            if ($key.StartsWith("./plugin-sdk/")) {
                $subpath = $key.Substring("./plugin-sdk/".Length)
                if ($subpath -ne "") {
                    $exports += $subpath
                }
            }
        }
    }
    return [System.Collections.Generic.HashSet[string]]::new($exports)
}

function Read-Entrypoints {
    $entrypointsPath = Join-Path $repoRoot "scripts/lib/plugin-sdk-entrypoints.json"
    $entrypoints = Get-Content $entrypointsPath | ConvertFrom-Json
    $filtered = $entrypoints | Where-Object { $_ -ne "index" }
    return [System.Collections.Generic.HashSet[string]]::new($filtered)
}

function Parse-PluginSdkSubpath($specifier) {
    if (-not $specifier.StartsWith("openclaw/plugin-sdk/")) {
        return $null
    }
    $subpath = $specifier.Substring("openclaw/plugin-sdk/".Length)
    if ([string]::IsNullOrWhiteSpace($subpath)) {
        return $null
    }
    return $subpath
}

function Compare-Entries($left, $right) {
    $fileComparison = $left.file.CompareTo($right.file)
    if ($fileComparison -ne 0) { return $fileComparison }
    $lineComparison = $left.line - $right.line
    if ($lineComparison -ne 0) { return $lineComparison }
    $kindComparison = $left.kind.CompareTo($right.kind)
    if ($kindComparison -ne 0) { return $kindComparison }
    $specifierComparison = $left.specifier.CompareTo($right.specifier)
    if ($specifierComparison -ne 0) { return $specifierComparison }
    return $left.subpath.CompareTo($right.subpath)
}

function Visit-ModuleSpecifiers($ast, $callback) {
    # This is a simplified visitor for module specifiers
    # In real TypeScript AST traversal, this would be more complex
    # For PowerShell, we'll use regex-based parsing as a workaround
    
    # Find import/export statements
    $content = $ast.Content
    $lines = $content -split "`r?`n"
    
    for ($i = 0; $i -lt $lines.Count; $i++) {
        $line = $lines[$i]
        # Match import statements: import ... from "..."
        if ($line -match 'import\s+.*from\s+["'']([^"'']*)["'']') {
            $specifier = $matches[1]
            $callback.Invoke(@{
                kind = "import"
                specifier = $specifier
                specifierNode = @{
                    LineNumber = $i + 1
                }
            })
        }
        # Match export statements: export ... from "..."
        elseif ($line -match 'export\s+.*from\s+["'']([^"'']*)["'']') {
            $specifier = $matches[1]
            $callback.Invoke(@{
                kind = "export"
                specifier = $specifier
                specifierNode = @{
                    LineNumber = $i + 1
                }
            })
        }
        # Match dynamic imports: import("...")
        elseif ($line -match 'import\s*\(\s*["'']([^"'']*)["'']\s*\)') {
            $specifier = $matches[1]
            $callback.Invoke(@{
                kind = "dynamic-import"
                specifier = $specifier
                specifierNode = @{
                    LineNumber = $i + 1
                }
            })
        }
    }
}

function Normalize-RepoPath($repoRoot, $filePath) {
    $relativePath = Resolve-Path -Relative -Path $filePath -RelativeBasePath $repoRoot
    if ($relativePath.StartsWith(".\")) {
        $relativePath = $relativePath.Substring(2)
    }
    return $relativePath.Replace("\", "/")
}

function To-Line($content, $nodeInfo) {
    return $nodeInfo.LineNumber
}

function Collect-TypeScriptFilesFromRoots($roots, $options) {
    $files = @()
    foreach ($root in $roots) {
        if (Test-Path $root) {
            $files += Get-ChildItem -Path $root -Include "*.ts","*.tsx" -Recurse | Select-Object -ExpandProperty FullName
        }
    }
    return $files | Sort-Object
}

function Collect-Violations {
    $entrypoints = Read-Entrypoints
    $exports = Read-PackageExports
    $files = Collect-TypeScriptFilesFromRoots $scanRoots @{ includeTests = $true }
    $normalizedFiles = @()
    foreach ($file in $files) {
        $normalizedFiles += @{ 
            Path = $file
            Normalized = Normalize-RepoPath $repoRoot $file
        }
    }
    $sortedFiles = $normalizedFiles | Sort-Object @{Expression = { $_.Normalized }}
    $violations = @()

    foreach ($fileInfo in $sortedFiles) {
        $filePath = $fileInfo.Path
        $sourceText = Get-Content $filePath -Raw
        if ([string]::IsNullOrEmpty($sourceText)) {
            continue
        }

        # Create a simple AST-like object for our visitor
        $ast = @{
            Content = $sourceText
            FileName = $filePath
        }

        $push = {
            param($kind, $specifierNode, $specifier)
            
            $subpath = Parse-PluginSdkSubpath $specifier
            if ([string]::IsNullOrWhiteSpace($subpath)) {
                return
            }

            $missingFrom = @()
            if (-not $entrypoints.Contains($subpath)) {
                $missingFrom += "scripts/lib/plugin-sdk-entrypoints.json"
            }
            if (-not $exports.Contains($subpath)) {
                $missingFrom += "package.json exports"
            }
            if ($missingFrom.Count -eq 0) {
                return
            }

            $violations += @{
                file = Normalize-RepoPath $repoRoot $filePath
                line = To-Line $sourceText $specifierNode
                kind = $kind
                specifier = $specifier
                subpath = $subpath
                missingFrom = $missingFrom
            }
        }

        Visit-ModuleSpecifiers $ast {
            param($moduleInfo)
            &$push $moduleInfo.kind $moduleInfo.specifierNode $moduleInfo.specifier
        }
    }

    # Sort violations
    $sortedViolations = @()
    foreach ($v in $violations) {
        $sortedViolations += $v
    }
    
    # Simple bubble sort for comparison
    for ($i = 0; $i -lt $sortedViolations.Count - 1; $i++) {
        for ($j = 0; $j -lt $sortedViolations.Count - $i - 1; $j++) {
            if ((Compare-Entries $sortedViolations[$j] $sortedViolations[$j+1]) -gt 0) {
                $temp = $sortedViolations[$j]
                $sortedViolations[$j] = $sortedViolations[$j+1]
                $sortedViolations[$j+1] = $temp
            }
        }
    }
    
    return $sortedViolations
}

function Main {
    try {
        $violations = Collect-Violations
        
        if ($violations.Count -eq 0) {
            Write-Host "OK: all referenced openclaw/plugin-sdk/<subpath> imports are exported."
            return
        }

        Write-Error "Rule: every referenced openclaw/plugin-sdk/<subpath> must exist in the public package exports."
        foreach ($violation in $violations) {
            Write-Error "- $($violation.file):$($violation.line) [$($violation.kind)] $($violation.specifier) missing from $(($violation.missingFrom -join " and "))"
        }
        exit 1
    }
    catch {
        Write-Error $_.Exception.Message
        exit 1
    }
}

Main
