#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "8864d982d34f97be247c20c636867a49d77f161a7a3ca7686b9f29f3286ac77b", "source_sha256": "b77d7ac77e305afea60b0aa9579426471649732bc9d7cb3bce3f14575d0d0bb6", "target_language": "powershell"}
# check-no-raw-window-open.mjs — portiert nach powershell
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-no-raw-window-open.mjs
# Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

$repoRoot = Resolve-Path "$PSScriptRoot/../.."
$uiSourceDir = Join-Path $repoRoot "ui/src/ui"
$allowedCallsites = @(
    Join-Path $uiSourceDir "open-external-url.ts"
)

function Find-RawWindowOpenLines {
    param(
        [string]$Content,
        [string]$FilePath = "source.ts"
    )

    # This is a simplified approach since PowerShell doesn't have TypeScript AST parsing
    # We'll use regex pattern matching similar to the original logic
    
    $lines = @()
    $contentLines = $Content -split "`r?`n"
    
    for ($i = 0; $i -lt $contentLines.Count; $i++) {
        $line = $contentLines[$i]
        # Match patterns like window.open or globalThis.open
        if ($line -match '\b(window|globalThis)\.open\s*\(') {
            # Skip if this is in an allowed callsite file
            $isAllowed = $false
            foreach ($allowed in $allowedCallsites) {
                if ($FilePath -eq $allowed) {
                    $isAllowed = $true
                    break
                }
            }
            
            if (-not $isAllowed) {
                $lines += ($i + 1)
            }
        }
    }
    
    return $lines
}

function Get-TypeScriptFiles {
    param([string]$Directory)
    
    $files = Get-ChildItem -Path $Directory -Recurse -Include "*.ts" -Exclude "*.d.ts"
    $testFiles = Get-ChildItem -Path $Directory -Recurse -Include "*.browser.test.ts", "*.node.test.ts"
    
    return $files + $testFiles
}

function Main {
    $files = Get-TypeScriptFiles -Directory $uiSourceDir
    $violations = @()
    
    foreach ($file in $files) {
        $filePath = $file.FullName
        
        # Skip allowed callsites
        $isAllowed = $false
        foreach ($allowed in $allowedCallsites) {
            if ($filePath -eq $allowed) {
                $isAllowed = $true
                break
            }
        }
        
        if ($isAllowed) {
            continue
        }
        
        try {
            $content = Get-Content -Path $filePath -Raw
            $lines = Find-RawWindowOpenLines -Content $content -FilePath $filePath
            
            foreach ($line in $lines) {
                $relPath = Resolve-Path -Relative -Path $filePath -RelativeTo $repoRoot
                # Remove the leading .\
                if ($relPath.StartsWith(".\")) {
                    $relPath = $relPath.Substring(2)
                }
                $violations += "${relPath}:${line}"
            }
        }
        catch {
            Write-Warning "Could not read file: $filePath"
        }
    }
    
    if ($violations.Count -eq 0) {
        return
    }
    
    Write-Error "Found raw window.open usage outside safe helper:"
    foreach ($violation in $violations) {
        Write-Error "- $violation"
    }
    Write-Error "Use openExternalUrlSafe(...) from ui/src/ui/open-external-url.ts instead."
    exit 1
}

# Run the script
Main
