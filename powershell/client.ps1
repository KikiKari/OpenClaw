#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "161e24788cb63240b3cdbec191192c8d862863309cb642d01078df73c6ae2bd5", "source_sha256": "f7457ec6452a4969ad6708091f75664b03dee50579a9e0760734e91cbf81285d", "target_language": "powershell"}
# client.py — portiert nach powershell
# Quelle: python, OpenClaw@main:openclaw/client.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

class GatewayClient {
    <#
    .SYNOPSIS
    HTTP client for a single OpenClaw gateway node.
    #>

    [string]$Url
    [int]$Timeout

    GatewayClient([string]$url, [int]$timeout = 5) {
        $this.Url = $url.TrimEnd("/")
        $this.Timeout = $timeout
    }

    [hashtable] Health() {
        $uri = "$($this.Url)/health"
        $response = Invoke-WebRequest -Uri $uri -TimeoutSec $this.Timeout
        return $response.Content | ConvertFrom-Json -AsHashtable
    }

    [hashtable] Send([hashtable]$payload, [string]$endpoint = "/api/agent") {
        $uri = "$($this.Url)$endpoint"
        $body = $payload | ConvertTo-Json -Compress
        $headers = @{
            "Content-Type" = "application/json"
        }
        $response = Invoke-WebRequest -Uri $uri -Method Post -Body $body -Headers $headers -TimeoutSec $this.Timeout
        return $response.Content | ConvertFrom-Json -AsHashtable
    }
}
