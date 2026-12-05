#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "4a78ae9bda370c11d3237f94c3a50dfc80ce0f946bceed3da69fa962483f2f30", "source_sha256": "47d390b58fc734629c213c66e58cb7f0c68bbd896bac294215d12289e5e21c07", "target_language": "powershell"}
# gateway-styles.css — portiert nach powershell
# Quelle: css, OpenClaw@main:examples/gateway-styles.css
# Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

#
# Erzeugt das Stylesheet des OpenClaw Gateway Dashboards.
#
[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [string]$Path = 'gateway-styles.css'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# --- Bausteine des Stylesheets --------------------------------------------

function New-Declaration {
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][AllowEmptyString()][string]$Value
    )
    [pscustomobject]@{ Name = $Name; Value = $Value }
}

function New-Rule {
    param(
        [Parameter(Mandatory)][string]$Selector,
        [Parameter(Mandatory)][object[]]$Declarations,
        [switch]$Compact,
        [switch]$Align
    )
    [pscustomobject]@{
        Kind         = 'Rule'
        Selector     = $Selector
        Declarations = $Declarations
        Compact      = [bool]$Compact
        Align        = [bool]$Align
    }
}

function New-Comment {
    param([Parameter(Mandatory)][string]$Text)
    [pscustomobject]@{ Kind = 'Comment'; Text = $Text }
}

# --- Stylesheet aufbauen ---------------------------------------------------

$stylesheet = [System.Collections.Generic.List[object]]::new()

$stylesheet.Add((New-Comment 'OpenClaw Gateway Dashboard'))

$stylesheet.Add((New-Rule '*, *::before, *::after' -Compact @(
    (New-Declaration 'box-sizing' 'border-box')
    (New-Declaration 'margin'     '0')
    (New-Declaration 'padding'    '0')
)))

$stylesheet.Add((New-Rule ':root' -Align @(
    (New-Declaration '--bg'      '#0d1117')
    (New-Declaration '--surface' '#161b22')
    (New-Declaration '--border'  '#30363d')
    (New-Declaration '--text'    '#e6edf3')
    (New-Declaration '--muted'   '#8b949e')
    (New-Declaration '--green'   '#3fb950')
    (New-Declaration '--yellow'  '#d29922')
    (New-Declaration '--red'     '#f85149')
    (New-Declaration '--accent'  '#58a6ff')
)))

$stylesheet.Add((New-Rule 'body' @(
    (New-Declaration 'background'  'var(--bg)')
    (New-Declaration 'color'       'var(--text)')
    (New-Declaration 'font-family' '-apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif')
    (New-Declaration 'min-height'  '100vh')
)))

$stylesheet.Add((New-Rule 'header' @(
    (New-Declaration 'display'       'flex')
    (New-Declaration 'align-items'   'center')
    (New-Declaration 'gap'           '1rem')
    (New-Declaration 'padding'       '1.25rem 2rem')
    (New-Declaration 'border-bottom' '1px solid var(--border)')
    (New-Declaration 'background'    'var(--surface)')
)))

$stylesheet.Add((New-Rule 'header h1' -Compact @(
    (New-Declaration 'font-size' '1.25rem')
    (New-Declaration 'color'     'var(--accent)')
)))

$stylesheet.Add((New-Rule '.badge' @(
    (New-Declaration 'padding'       '.25rem .75rem')
    (New-Declaration 'border-radius' '999px')
    (New-Declaration 'font-size'     '.75rem')
    (New-Declaration 'font-weight'   '600')
    (New-Declaration 'background'    'var(--border)')
    (New-Declaration 'color'         'var(--muted)')
)))

$stylesheet.Add((New-Rule '.badge.ok' -Compact @(
    (New-Declaration 'background' '#1a3a2a')
    (New-Declaration 'color'      'var(--green)')
)))

$stylesheet.Add((New-Rule '.badge.warn' -Compact @(
    (New-Declaration 'background' '#3a2e0a')
    (New-Declaration 'color'      'var(--yellow)')
)))

$stylesheet.Add((New-Rule '.badge.error' -Compact @(
    (New-Declaration 'background' '#3a1010')
    (New-Declaration 'color'      'var(--red)')
)))

$stylesheet.Add((New-Rule 'main' -Compact @(
    (New-Declaration 'padding'    '2rem')
    (New-Declaration 'max-width'  '960px')
    (New-Declaration 'margin'     '0 auto')
)))

$stylesheet.Add((New-Rule '.grid' @(
    (New-Declaration 'display'               'grid')
    (New-Declaration 'grid-template-columns' 'repeat(auto-fit, minmax(260px, 1fr))')
    (New-Declaration 'gap'                   '1rem')
    (New-Declaration 'margin-bottom'         '2rem')
)))

$stylesheet.Add((New-Rule '.card' @(
    (New-Declaration 'background'    'var(--surface)')
    (New-Declaration 'border'        '1px solid var(--border)')
    (New-Declaration 'border-radius' '8px')
    (New-Declaration 'padding'       '1.25rem')
    (New-Declaration 'position'      'relative')
)))

$stylesheet.Add((New-Rule '.card h2' -Compact @(
    (New-Declaration 'font-size'     '1rem')
    (New-Declaration 'margin-bottom' '.25rem')
)))

$stylesheet.Add((New-Rule '.card .endpoint' -Compact @(
    (New-Declaration 'font-size' '.8rem')
    (New-Declaration 'color'     'var(--muted)')
)))

$stylesheet.Add((New-Rule '.status-dot' @(
    (New-Declaration 'position'      'absolute')
    (New-Declaration 'top'           '1.25rem')
    (New-Declaration 'right'         '1.25rem')
    (New-Declaration 'width'         '10px')
    (New-Declaration 'height'        '10px')
    (New-Declaration 'border-radius' '50%')
    (New-Declaration 'background'    'var(--border)')
)))

$stylesheet.Add((New-Rule '.status-dot.green' -Compact @(
    (New-Declaration 'background' 'var(--green)')
    (New-Declaration 'box-shadow' '0 0 6px var(--green)')
)))

$stylesheet.Add((New-Rule '.status-dot.red' -Compact @(
    (New-Declaration 'background' 'var(--red)')
    (New-Declaration 'box-shadow' '0 0 6px var(--red)')
)))

$stylesheet.Add((New-Rule '.metrics h2' -Compact @(
    (New-Declaration 'font-size'     '1rem')
    (New-Declaration 'margin-bottom' '1rem')
)))

$stylesheet.Add((New-Rule 'table' @(
    (New-Declaration 'width'           '100%')
    (New-Declaration 'border-collapse' 'collapse')
    (New-Declaration 'font-size'       '.875rem')
)))

$stylesheet.Add((New-Rule 'th, td' @(
    (New-Declaration 'padding'       '.625rem 1rem')
    (New-Declaration 'text-align'    'left')
    (New-Declaration 'border-bottom' '1px solid var(--border)')
)))

$stylesheet.Add((New-Rule 'th' -Compact @(
    (New-Declaration 'color'       'var(--muted)')
    (New-Declaration 'font-weight' '500')
)))

$stylesheet.Add((New-Rule 'tr:last-child td' -Compact @(
    (New-Declaration 'border-bottom' 'none')
)))

# --- Stylesheet als Text rendern -------------------------------------------

function ConvertTo-CssText {
    param([Parameter(Mandatory)][object[]]$Blocks)

    $sb = [System.Text.StringBuilder]::new()
    $first = $true

    foreach ($block in $Blocks) {
        if (-not $first) { [void]$sb.AppendLine() }
        $first = $false

        switch ($block.Kind) {
            'Comment' {
                [void]$sb.AppendLine("/* $($block.Text) */")
            }
            'Rule' {
                $declarations = $block.Declarations

                if ($block.Compact) {
                    $parts = foreach ($d in $declarations) { "$($d.Name): $($d.Value);" }
                    [void]$sb.AppendLine("$($block.Selector) { $($parts -join ' ') }")
                    break
                }

                [void]$sb.AppendLine("$($block.Selector) {")

                $width = 0
                if ($block.Align -and $declarations.Count -gt 0) {
                    $width = ($declarations |
                        ForEach-Object { $_.Name.Length + 1 } |
                        Measure-Object -Maximum).Maximum
                }

                foreach ($d in $declarations) {
                    $name = "$($d.Name):"
                    if ($block.Align) { $name = $name.PadRight($width) }
                    [void]$sb.AppendLine("  $name $($d.Value);")
                }

                [void]$sb.AppendLine('}')
            }
        }
    }

    $sb.ToString()
}

$css = ConvertTo-CssText -Blocks $stylesheet

# --- In Datei schreiben ----------------------------------------------------

$target = $PSCmdlet.GetUnresolvedProviderPathFromPSPath($Path)
$directory = Split-Path -Parent $target

if ($directory -and -not (Test-Path -LiteralPath $directory)) {
    New-Item -ItemType Directory -Path $directory -Force | Out-Null
}

Set-Content -LiteralPath $target -Value $css -Encoding utf8NoBOM -NoNewline
