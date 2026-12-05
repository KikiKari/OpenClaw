#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "868366742172d79ab2b8590c18c0e44cd55214c12c3e17a8184f1e4299bd4cbf", "source_sha256": "735fe4b2c74b10f265f715cd4e85d574f46a7132d2e592703b5e712888470105", "target_language": "powershell"}
# index.html — portiert nach powershell
# Quelle: html, OpenClaw@main:index.html
# Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

<#
.SYNOPSIS
    Erzeugt die index.html der OpenClaw-Startseite.

.DESCRIPTION
    Baut das HTML-Dokument strukturell aus Elementen, Attributen und
    Kommentaren auf und schreibt das Ergebnis in eine Datei.

.PARAMETER Path
    Zieldatei fuer das erzeugte Dokument. Standard: index.html
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [string]$Path = 'index.html'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$NewLine = [Environment]::NewLine

# Baut den Attributtext einer Elementzeile, z. B. ' rel="icon" href="/favicon.ico"'.
function ConvertTo-HtmlAttributeText {
    param(
        [System.Collections.Specialized.OrderedDictionary]$Attributes
    )

    if ($null -eq $Attributes -or $Attributes.Count -eq 0) {
        return ''
    }

    $builder = [System.Text.StringBuilder]::new()
    foreach ($key in $Attributes.Keys) {
        $value = [string]$Attributes[$key]
        $value = $value.Replace('&', '&amp;').Replace('"', '&quot;')
        [void]$builder.Append(' ').Append($key).Append('="').Append($value).Append('"')
    }
    return $builder.ToString()
}

# Erzeugt ein Element. Entweder leer (<x />), mit Inline-Text (<x>t</x>)
# oder mit Kindzeilen auf eigenen Zeilen.
function New-HtmlElement {
    param(
        [Parameter(Mandatory)][string]$Name,
        [System.Collections.Specialized.OrderedDictionary]$Attributes,
        [string[]]$Children = @(),
        [string]$Text,
        [switch]$Void,
        [int]$Depth = 0
    )

    $pad = ' ' * (2 * $Depth)
    $attrText = ConvertTo-HtmlAttributeText -Attributes $Attributes

    if ($Void) {
        return ('{0}<{1}{2} />' -f $pad, $Name, $attrText)
    }

    if ($PSBoundParameters.ContainsKey('Text')) {
        return ('{0}<{1}{2}>{3}</{1}>' -f $pad, $Name, $attrText, $Text)
    }

    $childLines = @($Children)
    if ($childLines.Count -eq 0) {
        return ('{0}<{1}{2}></{1}>' -f $pad, $Name, $attrText)
    }

    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add(('{0}<{1}{2}>' -f $pad, $Name, $attrText))
    foreach ($child in $childLines) {
        $lines.Add($child)
    }
    $lines.Add(('{0}</{1}>' -f $pad, $Name))
    return ($lines -join $NewLine)
}

# Erzeugt einen mehrzeiligen HTML-Kommentar mit eingeruecktem Inhalt.
function New-HtmlComment {
    param(
        [Parameter(Mandatory)][string]$Text,
        [int]$Depth = 0
    )

    $pad = ' ' * (2 * $Depth)
    $rawLines = $Text -split "\r?\n"

    # Abschliessende Leerzeilen (z. B. aus Here-Strings) entfernen.
    $last = $rawLines.Count - 1
    while ($last -ge 0 -and $rawLines[$last].Trim().Length -eq 0) {
        $last--
    }

    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add("$pad<!--")
    for ($i = 0; $i -le $last; $i++) {
        $line = $rawLines[$i].TrimEnd()
        if ($line.Length -eq 0) {
            $lines.Add('')
        }
        else {
            $lines.Add("$pad  $line")
        }
    }
    $lines.Add("$pad-->")
    return ($lines -join $NewLine)
}

# --- Kopfbereich -----------------------------------------------------------

$headChildren = @(
    New-HtmlElement -Name 'meta' -Depth 2 -Void -Attributes ([ordered]@{
            charset = 'utf-8'
        })
    New-HtmlElement -Name 'link' -Depth 2 -Void -Attributes ([ordered]@{
            rel  = 'icon'
            href = '/favicon.ico'
        })
    New-HtmlElement -Name 'meta' -Depth 2 -Void -Attributes ([ordered]@{
            name    = 'viewport'
            content = 'width=device-width, initial-scale=1'
        })
    New-HtmlElement -Name 'meta' -Depth 2 -Void -Attributes ([ordered]@{
            name    = 'theme-color'
            content = '#0b1020'
        })
    New-HtmlElement -Name 'meta' -Depth 2 -Void -Attributes ([ordered]@{
            name    = 'description'
            content = 'OpenClaw Startseite für Repository, Dokumentation und Frontend-Branch.'
        })
    New-HtmlElement -Name 'link' -Depth 2 -Void -Attributes ([ordered]@{
            rel  = 'apple-touch-icon'
            href = '/logo192.png'
        })
    New-HtmlComment -Depth 2 -Text @'
manifest.json provides metadata used when your web app is installed on a
user's mobile device or desktop. See https://developers.google.com/web/fundamentals/web-app-manifest/
'@
    New-HtmlElement -Name 'link' -Depth 2 -Void -Attributes ([ordered]@{
            rel  = 'manifest'
            href = '/manifest.json'
        })
    New-HtmlElement -Name 'title' -Depth 2 -Text 'OpenClaw'
)

# --- Koerperbereich --------------------------------------------------------

$bodyChildren = @(
    New-HtmlElement -Name 'noscript' -Depth 2 -Text 'You need to enable JavaScript to run this app.'
    New-HtmlElement -Name 'div' -Depth 2 -Attributes ([ordered]@{
            id = 'root'
        })
    New-HtmlComment -Depth 2 -Text @'
This HTML file is a template.
If you open it directly in the browser, you will see an empty page.

You can add webfonts, meta tags, or analytics to this file.
The build step will place the bundled scripts into the <body> tag.

To begin the development, run `npm start` or `yarn start`.
To create a production bundle, use `npm run build` or `yarn build`.
'@
)

# --- Dokument --------------------------------------------------------------

$htmlChildren = @(
    New-HtmlElement -Name 'head' -Depth 1 -Children $headChildren
    New-HtmlElement -Name 'body' -Depth 1 -Children $bodyChildren
    New-HtmlElement -Name 'script' -Depth 1 -Attributes ([ordered]@{
            type = 'module'
            src  = '/src/index.jsx'
        })
)

$document = @(
    '<!DOCTYPE html>'
    New-HtmlElement -Name 'html' -Depth 0 -Attributes ([ordered]@{
            lang = 'de'
        }) -Children $htmlChildren
) -join $NewLine

# --- Ausgabe ---------------------------------------------------------------

$targetPath = $PSCmdlet.GetUnresolvedProviderPathFromPSPath($Path)
$targetDirectory = [System.IO.Path]::GetDirectoryName($targetPath)
if ($targetDirectory -and -not [System.IO.Directory]::Exists($targetDirectory)) {
    [void][System.IO.Directory]::CreateDirectory($targetDirectory)
}

$encoding = [System.Text.UTF8Encoding]::new($false)
[System.IO.File]::WriteAllText($targetPath, $document + $NewLine, $encoding)

Write-Verbose "Dokument geschrieben nach: $targetPath"
