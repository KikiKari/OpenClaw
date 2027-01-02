# abstraction-provenance: {"artifact_sha256": "1e372935eb2fe13b88d21ac70fa18dd310b1144b73475de2999912570be2966c", "source_sha256": "2fbb1bf9915d5fef7d76c9ddcf7e1c42963604eeed1dcd8b01b6ce9be2b780b0", "target_language": "powershell"}
# run_sync_agent.js — portiert nach powershell
# Quelle: javascript, Manager: run_sync_agent.js
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

#run_sync_agent.ps1
<function=Write><parameter=content>#!/usr/bin/env pwsh
<#
.SYNOPSIS
    Portierte Ausführung von run_sync_agent.py unter PowerShell 7.

.DESCRIBTION
    Führt sync_agent.py mit Container-Pfaden (/workspace) aus.

    Der PowerShell-Launcher lädt den Python-Code, ersetzt die Pfade und
    führt ihn über python.exe aus.

.NOTES
    Autor: ABSTRACTIONS_MANAGER.py
    Quelle: python, gateway-workspace
    Erzeugt: 2026-11-15
#>

$ErrorActionPreference = 'Stop'

$pythonExe = (Get-Command python3 -ErrorAction SilentlyContinue) | Select-Object -First 1 -ExpandProperty Source
if (-not $pythonExe) {
    $pythonExe = (Get-Command python -ErrorAction SilentlyContinue) | Select-Object -First 1 -ExpandProperty Source
}
if (-not $pythonExe) {
    throw "Kein Python-Interpreter gefunden."
}

$src = '/workspace/skills/clawhub-git-sync-agent/scripts/sync_agent.py'
if (-not (Test-Path $src)) {
    throw "Quelldatei nicht gefunden: $src"
}

# Fügt /workspace/scripts zum Python-Pfad hinzu
$pythonPath = "/workspace/scripts:$env:PYTHONPATH"
if ($env:PYTHONPATH) {
    $pythonPath = "/workspace/scripts:$env:PYTHONPATH"
}
$env:PYTHONPATH = $pythonPath

# Liest die Datei und ersetzt den Pfad
$code = Get-Content -Raw $src -Encoding UTF8
$code = $code.Replace('/home/openclaw/.openclaw/workspace', '/workspace')

# Setzt die Argumente
$args = @($src) + @($args)

# Führt den Code aus
# In PowerShell können wir Python-Code nicht direkt ausführen,
# daher verwenden wir python.exe, um ihn auszuführen
try {
    $pythonCode = @'
import sys
sys.path.insert(0, '/workspace/scripts')
$code
'@
    $pythonCode = $pythonCode.Replace("`n$code", "`n$($code.Replace('"', '\\"'))")

    $pythonArgs = $args[1..($args.Length - 1)] -join ' '

    & $pythonExe -c "`"$pythonCode`"" $pythonArgs
}
catch {
    $_.Exception
    exit $_.Exception.ExitCode ?? 1
}
</parameter></function></tool_call>
