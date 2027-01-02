#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "554ecc4d7432c38f87c75e6bb1ebe82acc00bae2138b3e7304942549efa54bb1", "source_sha256": "5303d16be9ab19b5c3a401f4b0f13e29f996cffe171a921482cee70561984e6e", "target_language": "powershell"}
# stable-link.js — portiert nach powershell
# Quelle: javascript, Manager: stable-link.js
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

[CmdletBinding()]
param(
    [string]$Pathname = "/en/latest/api/index.html"
)

$HTML_BASE_URL = "https://docs.twisted.org/en/stable/api/"

function GetElementById {
    param(
        [Parameter(Mandatory=$true)]
        [hashtable]$Document,
        [Parameter(Mandatory=$true)]
        [string]$Id
    )
    return $Document[$Id]
}

function UpdateStableLink {
    param(
        [Parameter(Mandatory=$true)]
        [hashtable]$Document,
        [Parameter(Mandatory=$true)]
        [string]$Pathname
    )

    if (($Pathname.IndexOf('/stable/') -eq -1) -and ($Pathname.IndexOf('/latest/') -eq -1)) {
        $link = GetElementById -Document $Document -Id 'current-docs-link'
        $url = $Pathname
        $filename = $url.Substring($url.LastIndexOf('/') + 1)
        $container = GetElementById -Document $Document -Id 'current-docs-container'
        $container.style.display = "block"
        $link.href = $HTML_BASE_URL + $filename
        Remove-Variable link, container, url, filename
    }
}

# Simulate the DOM
$document = @{
    'current-docs-link' = @{ href = '' }
    'current-docs-container' = @{ style = @{ display = 'none' } }
}

UpdateStableLink -Document $document -Pathname $Pathname

# Output the resulting DOM state
$document
