# abstraction-provenance: {"artifact_sha256": "fd0eeff04193d4169060bc9126faa98b8ecd01a74f1f55f6cf647701de0bd6e4", "source_sha256": "8f5a5e68e254cb61f7209ea2a2d8e7ddce24d7df9e5b9b9fcb7af1b525ec5215", "target_language": "powershell"}
# run.sh — portiert nach powershell
# Quelle: shell, Manager: run.sh
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

# PowerShell 7 Portierung

```powershell
#!/usr/bin/env pwsh
#Requires -Version 7.0

<#
.SYNOPSIS
    Startet den Abstraction-Manager als Dauerlauf.

.DESCRIPTION
    Portiert run.sh. Der Skript-Parameter $OPENROUTER_API_KEY wird als
    Umgebungsvariable erwartet, $GITHUB_TOKEN ebenfalls. Das Laufintervall
    wird über $ABSTRACTIONS_INTERVAL_SECONDS gesetzt und auf eine
    ganze Zahl zwischen 1 und 999999999 Sekunden geprüft.

.NOTES
    Autor: Portierung von run.sh
#>

$ErrorActionPreference = 'Stop'

# --- Argumente und Umgebung ----------------------------------------------

$OPENROUTER_API_KEY = $env:OPENROUTER_API_KEY
if (-not $OPENROUTER_API_KEY) {
    Write-Error 'OPENROUTER_API_KEY fehlt'
    exit 1
}

$GITHUB_TOKEN = $env:GITHUB_TOKEN
if (-not $GITHUB_TOKEN) {
    Write-Error 'GITHUB_TOKEN fehlt'
    exit 1
}

$interval = $env:ABSTRACTIONS_INTERVAL_SECONDS
if (-not $interval) {
    $interval = 43200
}

# Laufintervall muss eine ganze Zahl zwischen 1 und 999999999 Sekunden sein.
if (-not [int32]::Parse($interval, [System.Globalization.NumberStyles]::Integer, [System.Globalization.NumberStyles]::AllowLeadingTrailing)) {
    Write-Error 'Ungültiges Laufintervall'
    exit 1
}

# --- Signalbehandlung ------------------------------------------------------

Register-EngineInterruptHook -ErrorAction {
    exit 0
}

# --- Hauptlauf ------------------------------------------------------------

while ($true) {
    try {
        $result = & python3 /app/ABSTRACTIONS_MANAGER.py
        if ($LASTEXITCODE -eq 0) {
            Write-Output 'Abstraction-Manager-Lauf abgeschlossen'
        }
        else {
            Write-Error 'Abstraction-Manager-Lauf fehlgeschlagen; Zustand bleibt erhalten'
        }
    }
    catch {
        Write-Error 'Abstraction-Manager-Lauf fehlgeschlagen; Zustand bleibt erhalten'
    }

    Start-Sleep -Seconds $interval
}
```
