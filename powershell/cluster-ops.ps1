#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "451f5582e422d025483fa7d05ef8fd4cbdb0f500de8ca8558aef824dd8491e50", "source_sha256": "0ddf6eb5c981851b5be274e42b67906239d67dd8aa2d938e70eea7372f07c614", "target_language": "powershell"}
# cluster-ops.sh — portiert nach powershell
# Quelle: shell, OpenClaw@main:examples/cluster-ops.sh
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# OpenClaw cluster operations — health check, restart, log tail

$ErrorActionPreference = "Stop"

$NODES = if ($env:OPENCLAW_NODES) { $env:OPENCLAW_NODES -split ' ' } else { @("localhost:8080", "localhost:8081") }
$TIMEOUT = 5

function Show-Usage {
    Write-Host "Usage: $($MyInvocation.MyCommand.Name) [health|restart|logs]"
    exit 1
}

function Test-Health {
    $ok = 0
    $fail = 0
    foreach ($node in $NODES) {
        try {
            Invoke-WebRequest -Uri "http://$node/health" -Method GET -TimeoutSec $TIMEOUT -UseBasicParsing | Out-Null
            Write-Host "  OK    $node"
            $ok++
        } catch {
            Write-Host "  FAIL  $node"
            $fail++
        }
    }
    Write-Host "--- $ok OK / $fail FAIL"
    return ($fail -eq 0)
}

function Restart-Nodes {
    foreach ($node in $NODES) {
        Write-Host "Restarting $node..."
        try {
            Invoke-WebRequest -Uri "http://$node/admin/restart" -Method POST -UseBasicParsing | Out-Null
        } catch {
            Write-Host "  WARNING: $node did not respond"
        }
    }
}

function Get-Logs {
    param(
        [string]$Node = $NODES[0]
    )
    Write-Host "Streaming logs from $Node (Ctrl+C to stop)..."
    try {
        Invoke-WebRequest -Uri "http://$Node/logs/stream" -Method GET -UseBasicParsing -StreamOutput
    } catch {
        Write-Error "Failed to stream logs from $Node"
    }
}

$command = if ($args.Count -gt 0) { $args[0] } else { "health" }

switch ($command) {
    "health"  { $result = Test-Health; if (-not $result) { exit 1 } }
    "restart" { Restart-Nodes }
    "logs"    { 
        $logNode = if ($args.Count -gt 1) { $args[1] } else { $null }
        Get-Logs -Node $logNode
    }
    default   { Show-Usage }
}
