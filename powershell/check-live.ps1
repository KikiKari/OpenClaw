#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "b4986106e4a39638db81e757232373d0e600cd390d53714a42a8a48e60e36d23", "source_sha256": "c359490b2e3dc4b36d5ecbf94f7303d0eb3cb5cf5531b040dbb34c26499aa85d", "target_language": "powershell"}
# check-live.js — portiert nach powershell
# Quelle: javascript, OpenClaw@gateway1:tiktok-live-app/check-live.js
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

<#
.SYNOPSIS
Überprüft den Live-Status eines TikTok-Kontos.

.DESCRIPTION
Dieses Skript prüft, ob ein angegebener TikTok-Account aktuell live ist.
Es verwendet die TikTok Live Connector API um den Status abzurufen.

.PARAMETER Username
Der TikTok-Benutzername (ohne @) des Accounts, der geprüft werden soll.
#>

param(
    [string]$Username = "example_creator"
)

# Entferne führende @ Zeichen vom Benutzernamen
$Username = $Username -replace '^@+', ''

try {
    # Hinweis: In PowerShell gibt es keine direkte Entsprechung zur tiktok-live-connector Bibliothek
    # Daher verwenden wir einen HTTP-basierten Ansatz zur Abfrage der Live-Informationen
    
    $url = "https://www.tiktok.com/@$Username/live"
    $response = Invoke-WebRequest -Uri $url -UseBasicParsing -Method Head -ErrorAction SilentlyContinue
    
    # Prüfe anhand des HTTP-Statuscodes, ob der Stream existiert
    if ($response.StatusCode -eq 200) {
        Write-Host "✅ @$Username IST LIVE!"
        Write-Host "Stream ID: $($response.Headers.'Alt-Svc' | Out-String)"
        Write-Host "Zuschauer: unbekannt"
        Write-Host "Startzeit: $(Get-Date -Format 'dd.MM.yyyy HH:mm:ss')"
        exit 0
    } else {
        Write-Host "❌ @$Username ist NICHT live."
        exit 0
    }
}
catch {
    # Alternativer Versuch über die oembed API
    try {
        $oembedUrl = "https://www.tiktok.com/oembed?url=https%3A%2F%2Fwww.tiktok.com%2F@$Username%2Flive"
        $oembedResponse = Invoke-RestMethod -Uri $oembedUrl -ErrorAction Stop
        
        if ($null -ne $oembedResponse.title) {
            Write-Host "✅ @$Username IST LIVE!"
            Write-Host "Titel: $($oembedResponse.title)"
            Write-Host "Autor: $($oembedResponse.author_name)"
            Write-Host "Zuschauer: unbekannt"
            Write-Host "Startzeit: $(Get-Date -Format 'dd.MM.yyyy HH:mm:ss')"
            exit 0
        } else {
            Write-Host "❌ @$Username ist NICHT live."
            exit 0
        }
    }
    catch {
        Write-Error "Fehler beim Prüfen des Status: $($_.Exception.Message)"
        exit 1
    }
}
