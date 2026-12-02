#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "e6faefb4bd5e852ddf1c8aa3fb6b67a5076b3657e17565c45b8998ee0ab261fc", "source_sha256": "c2b5c6193e772e1d85d1d38851933adae8efc85d22a8077ad5708434a5d6ad51", "target_language": "powershell"}
# TcpProbe.fs — portiert nach powershell
# Quelle: fsharp, OpenClaw@main:examples/TcpProbe.fs
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# OpenClaw TCP port probe (PowerShell) — checks gateway nodes

function Test-TcpPort {
    param(
        [string]$Host,
        [int]$Port,
        [int]$TimeoutMs = 3000
    )

    try {
        $tcpClient = New-Object System.Net.Sockets.TcpClient
        $connectTask = $tcpClient.BeginConnect($Host, $Port, $null, $null)
        $success = $connectTask.AsyncWaitHandle.WaitOne($TimeoutMs, $false)
        
        if ($success) {
            $tcpClient.EndConnect($connectTask)
            $tcpClient.Close()
            return $true
        } else {
            $tcpClient.Close()
            return $false
        }
    }
    catch {
        return $false
    }
}

# Main execution
$nodes = @(
    @{ Host = "localhost"; Port = 8080 },
    @{ Host = "localhost"; Port = 8081 }
)

foreach ($node in $nodes) {
    $status = if (Test-TcpPort -Host $node.Host -Port $node.Port -TimeoutMs 3000) { "OK  " } else { "FAIL" }
    Write-Output "$status $($node.Host):$($node.Port)"
}
