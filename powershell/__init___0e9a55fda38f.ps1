#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "4d1336fd929ea85f9acf12ef314b73da4d226793f3f486d05ce555e3c277fcd1", "source_sha256": "88fbcda88e25b0a38b674d52fb246c3b91c66a08da5e4322085901c6ac8c9a99", "target_language": "powershell"}
# __init__.py — portiert nach powershell
# Quelle: python, OpenClaw@main:openclaw/__init__.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# In PowerShell gibt es kein direktes Äquivalent zu Python-Paketen,
# aber wir können die Funktionalität durch Dot-Sourcing simulieren.

# Version des Moduls
$script:__version__ = "0.1.0a1"

# Definiere die öffentliche API des Moduls
$script:__all__ = @("GatewayClient", "ClusterManager")

# Lade die abhängigen Skripte (entspricht dem Import in Python)
try {
    # Pfad zum aktuellen Skriptverzeichnis
    $scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
    
    # Lade client.ps1 und cluster.ps1 (entsprechende PowerShell-Dateien)
    . (Join-Path $scriptDir "client.ps1")
    . (Join-Path $scriptDir "cluster.ps1")
} catch {
    Write-Error "Fehler beim Laden der abhängigen Module: $_"
    exit 1
}

# Exportiere nur die benötigten Funktionen/Klassen
# In PowerShell verwenden wir Export-ModuleMember für diesen Zweck
# Da PowerShell-Funktionen und Klassen global sind, müssen wir explizit exportieren
Export-ModuleMember -Function $script:__all__ | Out-Null
