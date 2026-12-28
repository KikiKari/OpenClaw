#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "84cf5027b14a165d36854d8b3d883ed0d8a052fb18427a6257beb2ee554b9ed7", "source_sha256": "dc92d263a4de2bfcfe000c77725080966bf593f19606aaea55eceb9a6e1286b5", "target_language": "powershell"}
# abstractions-manager-cron.sh — portiert nach powershell
# Quelle: shell, workspace@local:scripts/abstractions-manager-cron.sh
# Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

$ErrorActionPreference = 'Stop'

$env:PATH = "/home/openclaw/.local/bin:/usr/local/bin:/usr/bin:/bin"

function LoadEnvFile {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "Env-Datei nicht gefunden: $Path"
    }
    $lines = Get-Content -LiteralPath $Path
    foreach ($line in $lines) {
        $trimmed = $line.Trim()
        if ($trimmed -eq '' -or $trimmed.StartsWith('#')) { continue }
        if ($trimmed -match '^export\s+(.+)$') {
            $trimmed = $matches[1].Trim()
        }
        $eqIndex = $trimmed.IndexOf('=')
        if ($eqIndex -lt 1) { continue }
        $key = $trimmed.Substring(0, $eqIndex).Trim()
        $value = $trimmed.Substring($eqIndex + 1).Trim()
        $quote = $null
        if ($value.Length -ge 2) {
            if (($value[0] -eq '"' -and $value[-1] -eq '"') -or ($value[0] -eq "'" -and $value[-1] -eq "'")) {
                $quote = $value[0]
                $value = $value.Substring(1, $value.Length - 2)
            }
        }
        if ($quote -ne "'") {
            $value = [regex]::Replace($value, '\$\{([A-Za-z_][A-Za-z0-9_]*)\}|\$([A-Za-z_][A-Za-z0-9_]*)', {
                param($m)
                $name = if ($m.Groups[1].Success) { $m.Groups[1].Value } else { $m.Groups[2].Value }
                $val = [Environment]::GetEnvironmentVariable($name)
                if ($null -eq $val) { '' } else { $val }
            })
        }
        [Environment]::SetEnvironmentVariable($key, $value)
    }
}

LoadEnvFile '/home/openclaw/.openclaw/.env'

if ([string]::IsNullOrEmpty($env:OPENROUTER_API_KEY)) {
    [Console]::Error.WriteLine("OPENROUTER_API_KEY fehlt")
    exit 1
}

if (-not $env:GITHUB_TOKEN) {
    if ($env:GH_TOKEN) {
        $env:GITHUB_TOKEN = $env:GH_TOKEN
    } elseif ($env:GH_ACCESS_TOKEN) {
        $env:GITHUB_TOKEN = $env:GH_ACCESS_TOKEN
    } else {
        $env:GITHUB_TOKEN = ""
    }
}

$lockFile = '/home/openclaw/.openclaw/locks/abstractions-manager.lock'
$python = '/usr/bin/python3'
$script = '/home/openclaw/.openclaw/workspace/skills/script-abstractions-manager/scripts/ABSTRACTIONS_MANAGER.py'

& /usr/bin/flock --wait 900 $lockFile $python $script @args
exit $LASTEXITCODE
