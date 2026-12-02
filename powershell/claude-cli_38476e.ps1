#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "f4d9ab4c433ac74d564b4d8ba99cd19e3a551471b8161df3726296445a670300", "source_sha256": "38476e9a299fa7e2f81820028a4b70ddb0e2fc16410a97cd30c4d688dca56843", "target_language": "powershell"}
# claude-cli.js — portiert nach powershell
# Quelle: javascript, OpenClaw@gateway2:tools/claude-cli.js
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

<#
.SYNOPSIS
PowerShell CLI for Claude AI agent

.DESCRIPTION
This script provides a command-line interface to interact with the Claude AI API.
It supports reading prompts from command line arguments, stdin, or files.

.PARAMETER Prompt
The prompt to send to Claude AI. Can be passed as a string argument.

.PARAMETER File
Path to a file containing the prompt.

.EXAMPLE
.\claude-cli.ps1 "What is the capital of France?"

.EXAMPLE
Get-Content prompt.txt | .\claude-cli.ps1

.EXAMPLE
.\claude-cli.ps1 -File prompt.txt

.NOTES
Requires:
- PowerShell 7+
- ANTHROPIC_API_KEY environment variable set
#>

param(
    [Parameter(ValueFromPipeline = $true)]
    [string]$Prompt,

    [Alias("f")]
    [string]$File,

    [switch]$Help
)

# Show help if requested
if ($Help) {
    Get-Help $MyInvocation.MyCommand.Path -Detailed
    exit 0
}

# Check for API key
$apiKey = $env:ANTHROPIC_API_KEY
if (-not $apiKey) {
    Write-Error "Error: ANTHROPIC_API_KEY environment variable is required"
    exit 1
}

# Determine model
$model = if ($env:CLAUDE_MODEL) { $env:CLAUDE_MODEL } else { "claude-haiku-4-5" }

# Handle file input
if ($File) {
    if (-not (Test-Path $File)) {
        Write-Error "Error: File '$File' not found"
        exit 1
    }
    $Prompt = Get-Content -Path $File -Raw
}
# Handle piped input
elseif (-not $Prompt -and (-not $input)) {
    # If no prompt was given and nothing on stdin, show usage
    if ([Environment]::UserInteractive) {
        Write-Host "Usage: claude-cli `"your question`""
        exit 1
    }
    # Otherwise we'll read from stdin later
}

# Read from stdin if available and no prompt yet
if (-not $Prompt) {
    if ($input) {
        $Prompt = ($input | Out-String).Trim()
    } else {
        # Try to read from stdin directly
        $stdin = [System.Console]::OpenStandardInput()
        $buffer = New-Object System.Byte[] 1024
        $data = @()
        do {
            $count = $stdin.Read($buffer, 0, $buffer.Length)
            if ($count -gt 0) {
                $data += $buffer[0..($count-1)]
            }
        } while ($count -gt 0)
        
        if ($data.Count -gt 0) {
            $Prompt = [System.Text.Encoding]::UTF8.GetString($data)
        }
    }
}

# Validate prompt
if (-not $Prompt -or $Prompt.Trim().Length -eq 0) {
    Write-Error "Error: No prompt provided"
    Write-Host "Usage: claude-cli `"your question`""
    exit 1
}

try {
    # Prepare headers
    $headers = @{
        "x-api-key" = $apiKey
        "anthropic-version" = "2023-06-01"
        "content-type" = "application/json"
    }

    # Prepare body
    $body = @{
        model = $model
        max_tokens = 4096
        messages = @(@{
            role = "user"
            content = $Prompt.Trim()
        })
    } | ConvertTo-Json -Depth 10

    # Make API call
    $response = Invoke-RestMethod -Uri "https://api.anthropic.com/v1/messages" `
                                  -Method Post `
                                  -Headers $headers `
                                  -Body $body

    # Output response
    foreach ($content in $response.content) {
        if ($content.type -eq "text") {
            Write-Output $content.text
        }
    }
} catch {
    $errorMsg = if ($_.Exception.Response) {
        try {
            $reader = New-Object System.IO.StreamReader($_.Exception.Response.GetResponseStream())
            $reader.ReadToEnd()
        } catch {
            $_.Exception.Message
        }
    } else {
        $_.Exception.Message
    }
    Write-Error "Error: $errorMsg"
    exit 1
}
