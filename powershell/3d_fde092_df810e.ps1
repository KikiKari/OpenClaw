#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "73ea70229ff72327e1b04600f845a480a9ddc10fa0234c566054a0cd861374b3", "source_sha256": "df810e57a80d8d0b364a91ae1da52d5056f614643a835d9891462fe38c86895f", "target_language": "powershell"}
# 3d_fde092.css — portiert nach powershell
# Quelle: css, Projects@abstractions:css/3d_fde092.css
# Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

<#
.SYNOPSIS
    Erzeugt das Stylesheet 3d_fde092.css (Portierung von 3d.html nach CSS).

.DESCRIPTION
    Baut das Dokument strukturell aus Kommentarknoten, Regeln und Media-Blöcken
    auf und schreibt das Ergebnis über den Parameter -Path in eine Datei.

.PARAMETER Path
    Zieldatei für das erzeugte Stylesheet.
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [string]$Path = '3d_fde092.css'
)

# --- Bausteine der Dokumentstruktur -----------------------------------------

function New-Declaration {
    param(
        [string]$Name,
        [string]$Value
    )
    [pscustomobject]@{
        Name  = $Name
        Value = $Value
    }
}

function New-Rule {
    param(
        [string]$Selector,
        [object[]]$Declarations
    )
    [pscustomobject]@{
        Kind         = 'Rule'
        Selector     = $Selector
        Declarations = $Declarations
    }
}

function New-Media {
    param(
        [string]$Query,
        [object[]]$Children
    )
    [pscustomobject]@{
        Kind     = 'Media'
        Query    = $Query
        Children = $Children
    }
}

function New-Comment {
    param([string]$Text)
    [pscustomobject]@{
        Kind = 'Comment'
        Text = $Text
    }
}

# Kurzschreibweise für eine einzelne Deklaration
function Decl {
    param(
        [string]$Name,
        [string]$Value
    )
    New-Declaration -Name $Name -Value $Value
}

# --- Serialisierung ---------------------------------------------------------

function Add-CssNode {
    param(
        [object]$Node,
        [int]$Depth,
        [System.Text.StringBuilder]$Builder
    )

    $pad = ' ' * ($Depth * 2)

    switch ($Node.Kind) {
        'Comment' {
            [void]$Builder.Append($pad).Append('/* ').Append($Node.Text).Append(' */').Append("`n")
        }
        'Rule' {
            [void]$Builder.Append($pad).Append($Node.Selector).Append('{').Append("`n")
            foreach ($decl in $Node.Declarations) {
                [void]$Builder.Append($pad).Append('  ').
                    Append($decl.Name).Append(': ').Append($decl.Value).Append(';').Append("`n")
            }
            [void]$Builder.Append($pad).Append('}').Append("`n")
        }
        'Media' {
            [void]$Builder.Append($pad).Append('@media ').Append($Node.Query).Append('{').Append("`n")
            foreach ($child in $Node.Children) {
                Add-CssNode -Node $child -Depth ($Depth + 1) -Builder $Builder
            }
            [void]$Builder.Append($pad).Append('}').Append("`n")
        }
        default {
            throw "Unbekannter Knoten: $($Node.Kind)"
        }
    }
}

# --- Dokument aufbauen ------------------------------------------------------

$document = [System.Collections.Generic.List[object]]::new()

# Herkunftsnachweise
$document.Add((New-Comment 'abstraction-provenance: {"artifact_sha256": "2c65337235b341844036f2debc842aa8b88c77586f8dc3af5acb3a852f0e9057", "source_sha256": "fde0925c6da9f2674781482e5d06631c48818efbac6d63d45e764a139fc3bdf4", "target_language": "css"}'))
$document.Add((New-Comment '3d.html — portiert nach css'))
$document.Add((New-Comment 'Quelle: html, Projects@secret-vault-public:public/3d.html'))
$document.Add((New-Comment 'Erzeugt: 2026-11-26 durch ABSTRACTIONS_MANAGER.py'))

# Farbvariablen (hell)
$document.Add((New-Rule ':root' @(
    (Decl '--bg' '#fbfaf7')
    (Decl '--panel' '#fff')
    (Decl '--line' '#e6e3dc')
    (Decl '--text' '#16191d')
    (Decl '--muted' '#5f6773')
    (Decl '--ac' '#5b5bd6')
    (Decl '--buehne' '#0e1420')
    (Decl '--buehne-line' '#1d2739')
    (Decl 'color-scheme' 'light')
)))

# Farbvariablen (dunkel)
$document.Add((New-Media '(prefers-color-scheme: dark)' @(
    (New-Rule ':root' @(
        (Decl '--bg' '#0f1115')
        (Decl '--panel' '#171a21')
        (Decl '--line' '#262b36')
        (Decl '--text' '#f2f4f8')
        (Decl '--muted' '#9aa3b2')
        (Decl 'color-scheme' 'dark')
    ))
)))

# Grundlayout
$document.Add((New-Rule '*' @(
    (Decl 'box-sizing' 'border-box')
)))

$document.Add((New-Rule 'body' @(
    (Decl 'margin' '0')
    (Decl 'background' 'var(--bg)')
    (Decl 'color' 'var(--text)')
    (Decl 'font' '15px/1.55 -apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,sans-serif')
)))

$document.Add((New-Rule '.wrap' @(
    (Decl 'max-width' '1240px')
    (Decl 'margin' '0 auto')
    (Decl 'padding' '34px 22px 60px')
)))

$document.Add((New-Rule '.technik' @(
    (Decl 'font-size' '12px')
    (Decl 'font-weight' '700')
    (Decl 'letter-spacing' '.1em')
    (Decl 'text-transform' 'uppercase')
    (Decl 'color' 'var(--ac)')
    (Decl 'margin' '0 0 10px')
)))

$document.Add((New-Rule 'h1' @(
    (Decl 'font-size' 'clamp(30px,5vw,52px)')
    (Decl 'line-height' '1.05')
    (Decl 'margin' '0 0 14px')
    (Decl 'letter-spacing' '-.03em')
)))

$document.Add((New-Rule '.lede' @(
    (Decl 'font-size' '16.5px')
    (Decl 'color' 'var(--muted)')
    (Decl 'max-width' '62ch')
    (Decl 'margin' '0 0 26px')
)))

$document.Add((New-Rule '.raster' @(
    (Decl 'display' 'grid')
    (Decl 'grid-template-columns' 'minmax(0,1fr) 288px')
    (Decl 'gap' '18px')
    (Decl 'align-items' 'start')
)))

$document.Add((New-Media '(max-width:880px)' @(
    (New-Rule '.raster' @(
        (Decl 'grid-template-columns' '1fr')
    ))
)))

# Bühne
$document.Add((New-Rule '.buehne' @(
    (Decl 'position' 'relative')
    (Decl 'background' 'var(--buehne)')
    (Decl 'border-radius' '14px')
    (Decl 'overflow' 'hidden')
    (Decl 'min-height' '520px')
    (Decl 'aspect-ratio' '16/11')
)))

$document.Add((New-Rule '.buehne canvas' @(
    (Decl 'display' 'block')
    (Decl 'width' '100%')
    (Decl 'height' '100%')
)))

$document.Add((New-Rule '.knoepfe' @(
    (Decl 'position' 'absolute')
    (Decl 'top' '14px')
    (Decl 'right' '14px')
    (Decl 'display' 'flex')
    (Decl 'gap' '8px')
    (Decl 'z-index' '2')
)))

# Schaltflächen
$document.Add((New-Rule 'button' @(
    (Decl 'font' 'inherit')
    (Decl 'font-size' '14px')
    (Decl 'font-weight' '650')
    (Decl 'padding' '9px 14px')
    (Decl 'border-radius' '9px')
    (Decl 'border' '1px solid var(--line)')
    (Decl 'background' 'var(--panel)')
    (Decl 'color' 'var(--text)')
    (Decl 'cursor' 'pointer')
)))

$document.Add((New-Rule 'button:hover' @(
    (Decl 'border-color' 'var(--ac)')
)))

$document.Add((New-Rule 'button[aria-pressed="true"]' @(
    (Decl 'background' 'var(--ac)')
    (Decl 'border-color' 'var(--ac)')
    (Decl 'color' '#fff')
)))

# Karte
$document.Add((New-Rule '.karte' @(
    (Decl 'background' 'var(--panel)')
    (Decl 'border' '1px solid var(--line)')
    (Decl 'border-radius' '14px')
    (Decl 'padding' '20px')
)))

$document.Add((New-Rule '.karte h2' @(
    (Decl 'font-size' '11px')
    (Decl 'font-weight' '700')
    (Decl 'letter-spacing' '.09em')
    (Decl 'text-transform' 'uppercase')
    (Decl 'color' 'var(--muted)')
    (Decl 'margin' '0 0 12px')
)))

$document.Add((New-Rule '.karte h3' @(
    (Decl 'font-size' '23px')
    (Decl 'margin' '0 0 4px')
    (Decl 'letter-spacing' '-.02em')
)))

$document.Add((New-Rule '.karte .sub' @(
    (Decl 'color' 'var(--muted)')
    (Decl 'margin' '0 0 18px')
    (Decl 'font-size' '14.5px')
)))

# Datenfelder
$document.Add((New-Rule '.feld' @(
    (Decl 'border-top' '1px solid var(--line)')
    (Decl 'padding' '12px 0 0')
    (Decl 'margin' '0 0 12px')
)))

$document.Add((New-Rule '.feld dt' @(
    (Decl 'font-size' '11px')
    (Decl 'font-weight' '700')
    (Decl 'letter-spacing' '.08em')
    (Decl 'text-transform' 'uppercase')
    (Decl 'color' 'var(--muted)')
    (Decl 'margin' '0 0 3px')
)))

$document.Add((New-Rule '.feld dd' @(
    (Decl 'margin' '0')
    (Decl 'font-weight' '650')
)))

# Blättern
$document.Add((New-Rule '.blaettern' @(
    (Decl 'display' 'flex')
    (Decl 'gap' '8px')
    (Decl 'margin-top' '16px')
)))

$document.Add((New-Rule '.blaettern button' @(
    (Decl 'flex' '1')
    (Decl 'text-align' 'center')
    (Decl 'line-height' '1.25')
    (Decl 'padding' '11px 8px')
)))

# Legende
$document.Add((New-Rule '.legende' @(
    (Decl 'display' 'flex')
    (Decl 'gap' '22px')
    (Decl 'flex-wrap' 'wrap')
    (Decl 'margin' '16px 0 0')
    (Decl 'font-size' '13.5px')
    (Decl 'color' 'var(--muted)')
)))

$document.Add((New-Rule '.legende span' @(
    (Decl 'display' 'inline-flex')
    (Decl 'align-items' 'center')
    (Decl 'gap' '9px')
)))

$document.Add((New-Rule '.strich' @(
    (Decl 'width' '30px')
    (Decl 'height' '0')
    (Decl 'border-top-width' '3px')
    (Decl 'border-top-style' 'solid')
    (Decl 'display' 'inline-block')
)))

# Fußzeile und Fehlerzustand
$document.Add((New-Rule '.fuss' @(
    (Decl 'margin' '14px 0 0')
    (Decl 'font-size' '13px')
    (Decl 'color' 'var(--muted)')
    (Decl 'max-width' '80ch')
)))

$document.Add((New-Rule '.fehler' @(
    (Decl 'padding' '40px')
    (Decl 'text-align' 'center')
    (Decl 'color' 'var(--muted)')
)))

$document.Add((New-Rule 'a' @(
    (Decl 'color' 'var(--ac)')
)))

# --- Rendern und schreiben --------------------------------------------------

$builder = [System.Text.StringBuilder]::new()
foreach ($node in $document) {
    Add-CssNode -Node $node -Depth 0 -Builder $builder
}

$fullPath = $PSCmdlet.GetUnresolvedProviderPathFromPSPath($Path)
$directory = [System.IO.Path]::GetDirectoryName($fullPath)
if ($directory -and -not [System.IO.Directory]::Exists($directory)) {
    [void][System.IO.Directory]::CreateDirectory($directory)
}

[System.IO.File]::WriteAllText($fullPath, $builder.ToString(), [System.Text.UTF8Encoding]::new($false))

Write-Verbose "Stylesheet geschrieben: $fullPath"
