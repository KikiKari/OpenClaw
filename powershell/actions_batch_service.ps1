#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "227e0e43c93f203be47233db68f516681bd3de9e835800095b9c58fed6b30a90", "source_sha256": "8f8a6b0dbd6de6cd3061742d10bee7ff634605d694ceb987db9352d7c390268f", "target_language": "powershell"}
# actions_batch_service.py — portiert nach powershell
# Quelle: python, OpenClaw@gateway1:work/abstractions-observer/actions_batch_service.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

<#
.SYNOPSIS
Gateway-side handling of authenticated Projects Actions batches.
#>

# Requires -Version 7

$ErrorActionPreference = "Stop"

# Define paths as per original Python script
$SCRIPTS = "/home/openclaw/.openclaw/workspace/skills/script-abstractions-manager/scripts"
$SIGNING_KEY = "/home/openclaw/.ssh/id_ed25519_openclaw_admin"

function Request-Identity($manifest) {
    <#
    .SYNOPSIS
    Compute identity hash for the request manifest.
    #>
    $request = @{}
    foreach ($key in $manifest.Keys) {
        if ($key -ne "artifact_id") {
            $request[$key] = $manifest[$key]
        }
    }

    # Convert to JSON with sorted keys and no extra whitespace
    $jsonString = $request | ConvertTo-Json -Depth 10 -Compress
    $encodedBytes = [System.Text.Encoding]::UTF8.GetBytes($jsonString)
    $sha256Hash = (Get-FileHash -InputStream ([System.IO.MemoryStream]::new($encodedBytes)) -Algorithm SHA256).Hash.ToLower()

    return @{
        run_id = $manifest.run_id
        run_attempt = $manifest.run_attempt
        workflow_sha = $manifest.workflow_sha
        request_sha256 = $sha256Hash
    }
}

function Get-GatewayTransport() {
    <#
    .SYNOPSIS
    Initialize and return a gateway transport object.
    #>
    if (-not ($env:PSModulePath -split [System.IO.Path]::PathSeparator | Where-Object { $_ -eq $SCRIPTS })) {
        $env:PSModulePath = "$SCRIPTS$([System.IO.Path]::PathSeparator)$env:PSModulePath"
    }

    Import-Module gateway_transport.psm1 -Force
    $token = Get-GatewayToken
    $url = if ($env:ABSTRACTIONS_GATEWAY_URL) { $env:ABSTRACTIONS_GATEWAY_URL } else { "http://127.0.0.1:18789/plugins/abstractions-transport" }

    return New-GatewayTransport -State @{} -UpdateFunc $null -Url $url -Token $token
}

function Invoke-Tick {
    <#
    .SYNOPSIS
    Advance a verified v2 batch; retry an already persisted result first.
    #>
    param(
        [Parameter(Mandatory=$true)]
        [hashtable]$Manifest,

        [Parameter(Mandatory=$true)]
        [string]$Token,

        [object]$Transport = $null,

        [string]$SigningKey = $SIGNING_KEY,

        [scriptblock]$Deliver = ${function:Deliver-GithubResult}
    )

    if (-not $Manifest.ContainsKey("runner_public_key")) {
        throw "request lacks authenticated-result public key"
    }

    $runId = $Manifest.run_id
    $attempt = $Manifest.run_attempt

    if (Test-QueuedGithubResult -RunId $runId -Attempt $attempt) {
        if (& $Deliver -RunId $runId -Attempt $attempt -Token $Token) {
            return "delivered"
        } else {
            return "delivery_pending"
        }
    }

    if (-not (Test-Path $SigningKey)) {
        throw "gateway signing key unavailable"
    }

    $records = Start-BatchCoordinatorProcess -Manifest $Manifest -Token $Token -Transport $(if ($Transport) { $Transport } else { Get-GatewayTransport })

    foreach ($record in $records) {
        if ($record.status -notin @("completed", "failed")) {
            return "running"
        }
    }

    foreach ($record in $records) {
        if (-not $record.released) {
            return "cleanup_pending"
        }
    }

    $payload = New-BatchResults -Manifest $Manifest -Records $records
    $envelope = Seal-SecureResultChannel -Payload $payload -RunnerPublicKey $Manifest.runner_public_key -RequestIdentity (Request-Identity -Manifest $Manifest) -SigningKeyPath $SigningKey
    Add-GithubResultOutboxItem -RunId $runId -Attempt $attempt -WorkflowSha $Manifest.workflow_sha -Envelope $envelope

    if (& $Deliver -RunId $runId -Attempt $attempt -Token $Token) {
        return "delivered"
    } else {
        return "delivery_pending"
    }
}
