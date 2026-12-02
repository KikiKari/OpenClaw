#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "47d9e26416aa07e1f9d26b18fa128353e90316013bd2b6cac3d9b921f8c75a23", "source_sha256": "e45ad3f76644881e552858a435e133f2d7b303ae118b2ff872c4de7845436b6c", "target_language": "powershell"}
# ABSTRACTIONS_MANAGER.py — portiert nach powershell
# Quelle: python, OpenClaw@gateway2:ABSTRACTIONS_MANAGER.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

<#
.KOMMENTAR
Kompatibilitaetseinstieg fuer den kanonischen Abstractions Manager.
#>

$KANONISCHER_MANAGER = [System.IO.Path]::Combine($env:HOME, ".openclaw", "workspace", "abstractions", "ABSTRACTIONS_MANAGER.py")

if (-not (Test-Path -Path $KANONISCHER_MANAGER -PathType Leaf)) {
    Write-Error "Kanonischer Abstractions Manager fehlt: $KANONISCHER_MANAGER"
    exit 1
}

& python3 $KANONISCHER_MANAGER $($args)
