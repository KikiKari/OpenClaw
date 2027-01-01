#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "86440d35adaccb43fde2f904e4b94a09c23b9dc7165178a79df75ed2e8fadc58", "source_sha256": "248a2b80960b11f07b45030cfd370ed9634f5f11932a90e6ca5aef7dd96c9a15", "target_language": "powershell"}
# test-live-build-docker.sh — portiert nach powershell
# Quelle: shell, Manager: test-live-build-docker.sh
# Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

[CmdletBinding()]
param(
    [string]$ScriptRoot = (Split-Path -Parent $MyInvocation.MyCommand.Path),
    [switch]$SkipDockerBuild
)

$RootDir = Join-Path $ScriptRoot '..'
$RootDir = Get-Location -Path $RootDir

try {
    . "$RootDir/scripts/lib/docker-e2e-logs.ps1"
} catch {
    Write-Error "Failed to source docker-e2e-logs.ps1: $_"
    exit 1
}

$ImageName = if ($env:OPENCLAW_IMAGE) { $env:OPENCLAW_IMAGE } else { 'openclaw:local' }
$LiveImageName = if ($env:OPENCLAW_LIVE_IMAGE) { $env:OPENCLAW_LIVE_IMAGE } else { "$ImageName-live" }

if ($SkipDockerBuild -or $env:OPENCLAW_SKIP_DOCKER_BUILD -eq '1') {
    Write-Host "==> Reuse live-test image: $LiveImageName"
    exit 0
}

Write-Host "==> Build live-test image: $LiveImageName (target=build)"
run-logged -Command { docker build --target build -t "$LiveImageName" -f "$RootDir/Dockerfile" "$RootDir" }
