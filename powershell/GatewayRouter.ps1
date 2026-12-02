#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "1c8a173c559dc19171eb66e53bc612f430949497d32aca7183670f5876c4dca1", "source_sha256": "892119212006951803be1acaf07f1b8a5e812a5dea30f1b780f9d1d935ea8b4f", "target_language": "powershell"}
# GatewayRouter.fs — portiert nach powershell
# Quelle: fsharp, OpenClaw@main:examples/GatewayRouter.fs
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# OpenClaw gateway router — upstream node selection (port of nginx-gateway)
$nodes = @("gateway1.openclaw.internal", "gateway2.openclaw.internal")

function Get-Node {
    $random = New-Object Random
    return $nodes[$random.Next($nodes.Length)]
}

Write-Host "OpenClaw routing to: $(Get-Node)"
