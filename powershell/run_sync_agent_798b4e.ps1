# abstraction-provenance: {"artifact_sha256": "45b3e3d0c75527b577e45e81f6c76a6ccc0dfc5271d491f1c6b0a8f6fcf4373e", "source_sha256": "798b4e7a5cac0730fd574c00315844603ba1567a831b167368d86c9ceeba4b49", "target_language": "powershell"}
# run_sync_agent.go — portiert nach powershell
# Quelle: go, Manager: run_sync_agent.go
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

#powershell/7
#encoding UTF-8
<function=Write><parameter=file_path>/workspace/run_sync_agent.ps1</parameter><parameter=content>#!/usr/bin/env pwsh
<#
.SYNOPSIS
    run_sync_agent.ps1 — portiert nach PowerShell 7
    Quelle: python, gateway-workspace
    Erzeugt: 2026-11-15 durch ABSTRACTIONS_MANAGER.py

    Liest das Python-Skript, ersetzt die Pfade und führt das
    modifizierte Skript mit den Originalargumenten aus.
#>

$ErrorActionPreference = 'Stop'

$ProgressPreference = 'Continue'

$ErrorActionPreference = 'Continue'

$SRC = '/workspace/skills/clawhub-git-sync-agent/scripts/sync_agent.py'

function Read-File {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    $content = Get-Content -Path $Path -Raw
    return $content
}

function Write-File {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [string]$Path,

        [Parameter(Mandatory = $true)]
        [string]$Content
    )

    Set-Content -Path $Path -Value $Content -Encoding UTF8 -NoNewline
}

function Invoke-Script {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [string]$ScriptPath,

        [Parameter(Mandatory = $true, Position = 0)]
        [string[]]$Arguments
    )

    $python = 'python3'
    $arguments = @($python, $ScriptPath) + $Arguments

    $process = Start-Process -FilePath $python -ArgumentList $arguments -NoNewWindow -PassThru

    $process.WaitForExit()

    if ($LASTEXITCODE -ne 0) {
        throw "Fehler beim Ausführen des Skripts: Exit-Code $LASTEXITCODE"
    }
}

try {
    $content = Read-File -Path $SRC

    # Pfad ersetzen
    $code = $content.Replace('/home/openclaw/.openclaw/workspace', '/workspace')

    # Temporäre Datei für das modifizierte Skript erstellen
    $tmpFile = [System.IO.File]::TempFile('sync_agent_*.py')

    try {
        $tmpFile = $tmpFile.FullName
        Write-File -Path $tmpFile -Content $code
    }
    finally {
        $tmpFile.Dispose()
    }

    # Python-Skript mit Argumenten ausführen
    Invoke-Script -ScriptPath $tmpFile -Arguments @($args[1..($args.Length - 1)])
}
catch {
    Write-Error -Message $_.Exception.Message
    exit $_.Exception.ExitCode
}
</parameter></function></tool_call>
