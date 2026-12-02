#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "0c33701aa3d02ea7d5ab0a3296ce2e966aa51892be424d77174e588289d4846e", "source_sha256": "a14498ce13cd2173723c59f53c62b8fee2daa9a666a53d60c43897e117dd9cf8", "target_language": "powershell"}
# claude-cli.js — portiert nach powershell
# Quelle: javascript, OpenClaw@gateway1:network/claude-cli.js
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

<#
.SYNOPSIS
    claude-cli.ps1 - Command-line interface for Claude AI agent
    
.DESCRIPTION
    This script provides a command-line interface to interact with the Claude AI model.
    
.USAGE
    .\claude-cli.ps1 "Your question here"
    echo "Your question" | .\claude-cli.ps1
    .\claude-cli.ps1 -File prompt.txt
    
.PARAMETER Prompt
    The prompt/question to send to Claude AI
    
.PARAMETER File
    Path to a file containing the prompt
    
.EXAMPLE
    .\claude-cli.ps1 "What is the capital of France?"
    
.EXAMPLE
    .\claude-cli.ps1 -File prompt.txt
    
.NOTES
    Requires ANTHROPIC_API_KEY environment variable to be set
    Optionally uses CLAUDE_MODEL environment variable (default: claude-3-5-sonnet-20240620)
#>

param(
    [string]$Prompt = "",
    [string]$File = ""
)

# Set default model
$MODEL = if ($env:CLAUDE_MODEL) { $env:CLAUDE_MODEL } else { "claude-3-5-sonnet-20240620" }

function Main {
    # Check API key
    if (-not $env:ANTHROPIC_API_KEY) {
        Write-Error "Error: ANTHROPIC_API_KEY environment variable is required"
        exit 1
    }

    # Process input
    if ($File) {
        if (-not (Test-Path $File)) {
            Write-Error "Error: File '$File' not found"
            exit 1
        }
        $promptContent = Get-Content -Path $File -Raw
    } elseif ($Prompt) {
        $promptContent = $Prompt
    } else {
        # Read from stdin
        if ([System.Console]::IsInputRedirected) {
            $promptContent = @()
            while ($inputLine = [System.Console]::In.ReadLine()) {
                $promptContent += $inputLine
            }
            $promptContent = ($promptContent | Out-String).Trim()
        }
    }

    if (-not $promptContent -or $promptContent.Trim().Length -eq 0) {
        Write-Error "Error: No prompt provided"
        Write-Host "Usage: claude-cli `"your question`""
        exit 1
    }

    try {
        # Prepare request body
        $body = @{
            model = $MODEL
            max_tokens = 4096
            messages = @(
                @{
                    role = "user"
                    content = $promptContent
                }
            )
        } | ConvertTo-Json

        # Make API call
        $headers = @{
            "x-api-key" = $env:ANTHROPIC_API_KEY
            "anthropic-version" = "2023-06-01"
            "content-type" = "application/json"
        }

        $response = Invoke-RestMethod -Uri "https://api.anthropic.com/v1/messages" -Method POST -Headers $headers -Body $body

        # Extract and print response text
        $textBlocks = $response.content | Where-Object { $_.type -eq "text" } | ForEach-Object { $_.text }
        $outputText = $textBlocks -join "`n"
        Write-Output $outputText
        
    } catch {
        Write-Error "Error: $($_.Exception.Message)"
        exit 1
    }
}

Main
