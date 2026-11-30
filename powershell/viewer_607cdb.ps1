#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "320fc57bbc8070f9111a8964f5ef10231782b60dfe2c10d1a9475eef019e4c04", "source_sha256": "607cdbdcbfce529b9b5521717b1d53c64435592f99b51a89a84a23011a8372f2", "target_language": "powershell"}
# viewer.css — portiert nach powershell
# Quelle: css, Projects@abstractions:css/viewer.css
# Erzeugt: 2026-11-30 durch ABSTRACTIONS_MANAGER.py

param(
    [Parameter(Mandatory=$true, Position=0)]
    [string]$CssPath,

    [Parameter(Mandatory=$true, Position=1)]
    [string]$OutPath
)

$content = Get-Content -Raw -Path $CssPath
$content | Out-File -Encoding UTF8 -Path $OutPath
