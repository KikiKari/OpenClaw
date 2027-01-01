#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "b12e1782d35978a4835c9a63579d14bb3450f3e0de074e614d28139382d57c7b", "source_sha256": "8efc75d62670dadcb8e085c754c26b48d241d96c51ae4f1c6742a4e894282492", "target_language": "powershell"}
# notarize-mac-artifact.sh — portiert nach powershell
# Quelle: shell, Manager: notarize-mac-artifact.sh
# Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

# Notarize a macOS artifact (zip/dmg/pkg) and optionally staple the app bundle.
#
# Usage:
#   $env:STAPLE_APP_PATH="dist/OpenClaw.app"; .\notarize-mac-artifact.ps1 <artifact>
#
# Auth (pick one):
#   $env:NOTARYTOOL_PROFILE   keychain profile created via `xcrun notarytool store-credentials`
#   $env:NOTARYTOOL_KEY       path to App Store Connect API key (.p8)
#   $env:NOTARYTOOL_KEY_ID    API key ID
#   $env:NOTARYTOOL_ISSUER    API issuer ID

[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)]
    [string]$Artifact
)

$STAPLE_APP_PATH = $env:STAPLE_APP_PATH

if (-not (Test-Path $Artifact -PathType Leaf)) {
    Write-Error "Error: artifact not found: $Artifact"
    exit 1
}

if (-not (Get-Command xcrun -ErrorAction SilentlyContinue)) {
    Write-Error "Error: xcrun not found; install Xcode command line tools."
    exit 1
}

$authArgs = @()

if (-not [string]::IsNullOrWhiteSpace($env:NOTARYTOOL_PROFILE)) {
    $authArgs += "--keychain-profile", $env:NOTARYTOOL_PROFILE
} elseif (-not [string]::IsNullOrWhiteSpace($env:NOTARYTOOL_KEY) -and
    -not [string]::IsNullOrWhiteSpace($env:NOTARYTOOL_KEY_ID) -and
    -not [string]::IsNullOrWhiteSpace($env:NOTARYTOOL_ISSUER)) {
    $authArgs += "--key", $env:NOTARYTOOL_KEY
    $authArgs += "--key-id", $env:NOTARYTOOL_KEY_ID
    $authArgs += "--issuer", $env:NOTARYTOOL_ISSUER
} else {
    Write-Error "Error: Notary auth missing. Set NOTARYTOOL_PROFILE or NOTARYTOOL_KEY/NOTARYTOOL_KEY_ID/NOTARYTOOL_ISSUER."
    exit 1
}

Write-Host "🧾 Notarizing: $Artifact"
xcrun notarytool submit $Artifact $authArgs --wait

if ($Artifact -like "*.dmg" -or $Artifact -like "*.pkg") {
    Write-Host "📌 Stapling artifact: $Artifact"
    xcrun stapler staple $Artifact
    xcrun stapler validate $Artifact
}

if (-not [string]::IsNullOrWhiteSpace($STAPLE_APP_PATH)) {
    if (Test-Path $STAPLE_APP_PATH -PathType Container) {
        Write-Host "📌 Stapling app: $STAPLE_APP_PATH"
        xcrun stapler staple $STAPLE_APP_PATH
        xcrun stapler validate $STAPLE_APP_PATH
    } else {
        Write-Warning "Warn: STAPLE_APP_PATH not found: $STAPLE_APP_PATH"
    }
}

Write-Host "✅ Notarization complete"
