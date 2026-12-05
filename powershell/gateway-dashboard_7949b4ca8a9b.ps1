#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "21f45d9e33f80c85fd7c55ab9b677d72e4ef78a3775228f3f475d0bfc9a5e6c0", "source_sha256": "ea0eb33b2baa2fe609d171d70b4b6f712df52229f647c3ac02833fc01d629d35", "target_language": "powershell"}
# gateway-dashboard.html — portiert nach powershell
# Quelle: html, OpenClaw@main:examples/gateway-dashboard.html
# Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

<#
.SYNOPSIS
    Erzeugt das OpenClaw-Gateway-Dashboard als HTML-Dokument.

.DESCRIPTION
    Baut die Struktur des Dashboards Knoten fuer Knoten auf und schreibt
    das Ergebnis in die angegebene Datei.

.PARAMETER Path
    Zieldatei fuer das erzeugte HTML-Dokument.

.PARAMETER Force
    Ueberschreibt eine bereits vorhandene Zieldatei.
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [string]$Path = 'gateway-dashboard.html',

    [switch]$Force
)

# --- Hilfsfunktionen zum Aufbau und Rendern des DOM-Baums -------------------

function New-Node {
    param(
        [Parameter(Mandatory)][string]$Tag,
        [System.Collections.IDictionary]$Attributes = @{},
        $Children = @()
    )

    [pscustomobject]@{
        Tag        = $Tag
        Attributes = $Attributes
        Children   = @($Children)
    }
}

function New-Text {
    param([Parameter(Mandatory)][string]$Text)

    [pscustomobject]@{ Text = $Text }
}

function New-Raw {
    param([Parameter(Mandatory)][string]$Content)

    [pscustomobject]@{ Raw = $Content }
}

function ConvertTo-HtmlText {
    param(
        [Parameter(Mandatory)] $Node,
        [int]$Depth = 0
    )

    $indent = '  ' * $Depth
    $properties = $Node.PSObject.Properties.Name

    # Reiner Textknoten
    if ($properties -contains 'Text') {
        return $indent + $Node.Text
    }

    # Unveraenderter Inhalt (z. B. Skriptblock)
    if ($properties -contains 'Raw') {
        $lines = $Node.Raw -split "`r?`n"
        $rendered = foreach ($line in $lines) {
            if ($line -eq '') { '' } else { $indent + $line }
        }
        return ($rendered -join "`n")
    }

    $tag = $Node.Tag

    $attributeText = ''
    if ($Node.Attributes -and $Node.Attributes.Count -gt 0) {
        foreach ($key in $Node.Attributes.Keys) {
            $value = [System.Net.WebUtility]::HtmlEncode([string]$Node.Attributes[$key])
            $attributeText += ' ' + $key + '="' + $value + '"'
        }
    }

    $voidTags = @('meta', 'link', 'br', 'hr', 'img', 'input', 'source')
    if ($voidTags -contains $tag) {
        return $indent + '<' + $tag + $attributeText + '>'
    }

    $children = @($Node.Children)
    if ($children.Count -eq 0) {
        return $indent + '<' + $tag + $attributeText + '></' + $tag + '>'
    }

    $innerLines = foreach ($child in $children) {
        ConvertTo-HtmlText -Node $child -Depth ($Depth + 1)
    }

    return $indent + '<' + $tag + $attributeText + '>' + "`n" +
        ($innerLines -join "`n") + "`n" +
        $indent + '</' + $tag + '>'
}

# --- Inhalt des Client-Skripts ---------------------------------------------

$scriptBody = @'
const GATEWAY_URL = window.OPENCLAW_URL || "http://localhost:8080";

async function pollStatus() {
  try {
    const res = await fetch(`${GATEWAY_URL}/health`);
    const ok = res.ok;
    document.getElementById("cluster-status").textContent = ok ? "Online" : "Degraded";
    document.getElementById("cluster-status").className = `badge ${ok ? "ok" : "warn"}`;
    document.querySelectorAll(".status-dot").forEach(d => d.className = `status-dot ${ok ? "green" : "red"}`);
  } catch {
    document.getElementById("cluster-status").textContent = "Offline";
    document.getElementById("cluster-status").className = "badge error";
  }
}

pollStatus();
setInterval(pollStatus, 5000);
'@

# --- Kopfdaten --------------------------------------------------------------

$headNode = New-Node -Tag 'head' -Children @(
    New-Node -Tag 'meta' -Attributes ([ordered]@{ charset = 'UTF-8' })
    New-Node -Tag 'meta' -Attributes ([ordered]@{ name = 'viewport'; content = 'width=device-width, initial-scale=1.0' })
    New-Node -Tag 'title' -Children @(New-Text 'OpenClaw — Gateway Dashboard')
    New-Node -Tag 'link' -Attributes ([ordered]@{ rel = 'stylesheet'; href = 'gateway-styles.css' })
)

# --- Kopfbereich ------------------------------------------------------------

$headerNode = New-Node -Tag 'header' -Children @(
    New-Node -Tag 'h1' -Children @(New-Text 'OpenClaw Cluster')
    New-Node -Tag 'span' -Attributes ([ordered]@{ id = 'cluster-status'; class = 'badge' }) -Children @(New-Text 'Checking...')
)

# --- Gateway-Karten ---------------------------------------------------------

$gatewayDefinitions = @(
    [ordered]@{ Id = 'gw1'; Title = 'Gateway 1'; Endpoint = 'gateway1.openclaw.internal' }
    [ordered]@{ Id = 'gw2'; Title = 'Gateway 2'; Endpoint = 'gateway2.openclaw.internal' }
)

$cardNodes = foreach ($gateway in $gatewayDefinitions) {
    New-Node -Tag 'div' -Attributes ([ordered]@{ class = 'card'; id = $gateway.Id }) -Children @(
        New-Node -Tag 'h2' -Children @(New-Text $gateway.Title)
        New-Node -Tag 'p' -Attributes ([ordered]@{ class = 'endpoint' }) -Children @(New-Text $gateway.Endpoint)
        New-Node -Tag 'div' -Attributes ([ordered]@{ class = 'status-dot' })
    )
}

$gridSection = New-Node -Tag 'section' -Attributes ([ordered]@{ class = 'grid' }) -Children @($cardNodes)

# --- Metriken ---------------------------------------------------------------

$metricHeaders = @('Node', 'Latency', 'Requests', 'Status')
$headerCells = foreach ($label in $metricHeaders) {
    New-Node -Tag 'th' -Children @(New-Text $label)
}

$metricsSection = New-Node -Tag 'section' -Attributes ([ordered]@{ class = 'metrics' }) -Children @(
    New-Node -Tag 'h2' -Children @(New-Text 'Node Metrics')
    New-Node -Tag 'table' -Children @(
        New-Node -Tag 'thead' -Children @(
            New-Node -Tag 'tr' -Children @($headerCells)
        )
        New-Node -Tag 'tbody' -Attributes ([ordered]@{ id = 'metrics-body' }) -Children @(
            New-Node -Tag 'tr' -Children @(
                New-Node -Tag 'td' -Attributes ([ordered]@{ colspan = '4' }) -Children @(New-Text 'Loading...')
            )
        )
    )
)

# --- Hauptbereich und Skript ------------------------------------------------

$mainNode = New-Node -Tag 'main' -Children @($gridSection, $metricsSection)

$scriptNode = New-Node -Tag 'script' -Children @(New-Raw $scriptBody)

$bodyNode = New-Node -Tag 'body' -Children @($headerNode, $mainNode, $scriptNode)

# --- Wurzelelement ----------------------------------------------------------

$htmlDocument = New-Node -Tag 'html' -Attributes ([ordered]@{ lang = 'en' }) -Children @($headNode, $bodyNode)

$output = '<!DOCTYPE html>' + "`n" + (ConvertTo-HtmlText -Node $htmlDocument -Depth 0) + "`n"

# --- Ausgabe in Datei -------------------------------------------------------

$resolvedPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)

if ((Test-Path -LiteralPath $resolvedPath) -and -not $Force) {
    throw "Zieldatei existiert bereits: $resolvedPath (mit -Force ueberschreiben)"
}

$parentDirectory = [System.IO.Path]::GetDirectoryName($resolvedPath)
if ($parentDirectory -and -not (Test-Path -LiteralPath $parentDirectory)) {
    [void][System.IO.Directory]::CreateDirectory($parentDirectory)
}

$utf8NoBom = [System.Text.UTF8Encoding]::new($false)
[System.IO.File]::WriteAllText($resolvedPath, $output, $utf8NoBom)

Write-Output $resolvedPath
