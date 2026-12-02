#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "592e1c3b97bd24fbb149b8b20156dc818b761137ab1bf365147054b3f2e4e7f8", "source_sha256": "4014e0481a6bcdf0b187f24f14803d9cc8965cd80dd501cbf5b9be069c10712a", "target_language": "powershell"}
# cluster-status.rb — portiert nach powershell
# Quelle: ruby, OpenClaw@main:examples/cluster-status.rb
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

$nodes = if ($env:OPENCLAW_NODES) { $env:OPENCLAW_NODES -split ',' } else { 'localhost:8080,localhost:8081' -split ',' }

function Check-Node($host, $port) {
    try {
        $uri = "http://${host}:${port}/health"
        $response = Invoke-WebRequest -Uri $uri -TimeoutSec 3 -UseBasicParsing
        @{
            node = "${host}:${port}"
            status = $response.StatusCode
            ok = ($response.StatusCode -eq 200)
        }
    } catch {
        @{
            node = "${host}:${port}"
            status = 0
            ok = $false
            error = $_.Exception.Message
        }
    }
}

$results = foreach ($n in $nodes) {
    $parts = $n -split ':'
    $host = $parts[0]
    $port = if ($parts.Length -gt 1) { $parts[1] } else { '8080' }
    Check-Node $host $port
}

foreach ($r in $results) {
    $symbol = if ($r.ok) { '✓' } else { '✗' }
    Write-Output "${symbol} $($r.node) — $($r.status)"
}
