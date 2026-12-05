#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "3a58566b2f77b868dbc4acdc96aa8cabe29ef9ddcbfc4c70f06916a30211bb7e", "source_sha256": "08fdd65a33a6ec90261b4ce48be82ca8338400da1b321dfc70a57bedabfa45aa", "target_language": "powershell"}
# App.css — portiert nach powershell
# Quelle: css, OpenClaw@main:src/App.css
# Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

<#
.SYNOPSIS
    Erzeugt das Stylesheet App.css aus einer strukturierten Regelbeschreibung.

.DESCRIPTION
    Die CSS-Regeln werden zunaechst als Daten modelliert (Selektoren plus
    geordnete Deklarationen) und anschliessend in das CSS-Textformat
    serialisiert. Mehrzeilige Werte (z. B. geschichtete Hintergruende)
    werden dabei als Zeilenlisten abgebildet.

.PARAMETER Path
    Zieldatei, in die das erzeugte Stylesheet geschrieben wird.
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [ValidateNotNullOrEmpty()]
    [string]$Path = 'App.css'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function New-CssRule {
    param(
        [Parameter(Mandatory)][string[]]$Selector,
        [Parameter(Mandatory)][System.Collections.Specialized.OrderedDictionary]$Declaration
    )

    [pscustomobject]@{
        Selectors    = $Selector
        Declarations = $Declaration
    }
}

function Format-CssDeclaration {
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)]$Value
    )

    # Mehrzeilige Werte: Eigenschaftsname in eigener Zeile, danach die
    # einzelnen Werte eingerueckt und mit Komma bzw. Semikolon abgeschlossen.
    if ($Value -is [System.Array]) {
        $lines = [System.Collections.Generic.List[string]]::new()
        $lines.Add("  ${Name}:")
        for ($i = 0; $i -lt $Value.Count; $i++) {
            $terminator = if ($i -lt $Value.Count - 1) { ',' } else { ';' }
            $lines.Add('    ' + $Value[$i] + $terminator)
        }
        return ($lines -join "`n")
    }

    return "  ${Name}: $Value;"
}

function Format-CssRule {
    param([Parameter(Mandatory)]$Rule)

    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add(($Rule.Selectors -join ",`n") + ' {')

    foreach ($entry in $Rule.Declarations.GetEnumerator()) {
        $lines.Add((Format-CssDeclaration -Name $entry.Key -Value $entry.Value))
    }

    $lines.Add('}')
    return ($lines -join "`n")
}

function ConvertTo-CssDocument {
    param([Parameter(Mandatory)][object[]]$Rule)

    $blocks = foreach ($r in $Rule) { Format-CssRule -Rule $r }
    return (($blocks -join "`n`n") + "`n")
}

$rules = @(
    New-CssRule -Selector ':root' -Declaration ([ordered]@{
            'color-scheme' = 'dark'
            'font-family'  = 'Inter, ui-sans-serif, system-ui, -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif'
            'background'   = '#0b1020'
            'color'        = '#eef2ff'
        })

    New-CssRule -Selector '*' -Declaration ([ordered]@{
            'box-sizing' = 'border-box'
        })

    New-CssRule -Selector 'body' -Declaration ([ordered]@{
            'margin'     = '0'
            'min-width'  = '320px'
            'min-height' = '100vh'
            'background' = @(
                'radial-gradient(circle at 20% 20%, rgba(56, 189, 248, 0.22), transparent 30rem)'
                'radial-gradient(circle at 80% 10%, rgba(168, 85, 247, 0.2), transparent 28rem)'
                'linear-gradient(135deg, #050816 0%, #111827 55%, #172033 100%)'
            )
        })

    New-CssRule -Selector '.page-shell' -Declaration ([ordered]@{
            'min-height'  = '100vh'
            'display'     = 'grid'
            'place-items' = 'center'
            'padding'     = '2rem'
        })

    New-CssRule -Selector '.hero-card' -Declaration ([ordered]@{
            'width'            = 'min(100%, 56rem)'
            'padding'          = 'clamp(2rem, 6vw, 4.5rem)'
            'border'           = '1px solid rgba(148, 163, 184, 0.28)'
            'border-radius'    = '2rem'
            'background'       = 'rgba(15, 23, 42, 0.72)'
            'box-shadow'       = '0 2rem 6rem rgba(0, 0, 0, 0.35)'
            'backdrop-filter'  = 'blur(18px)'
        })

    New-CssRule -Selector '.eyebrow' -Declaration ([ordered]@{
            'margin'          = '0 0 1rem'
            'color'           = '#67e8f9'
            'font-size'       = '0.8rem'
            'font-weight'     = '700'
            'letter-spacing'  = '0.18em'
            'text-transform'  = 'uppercase'
        })

    New-CssRule -Selector 'h1' -Declaration ([ordered]@{
            'margin'          = '0'
            'max-width'       = '12ch'
            'font-size'       = 'clamp(2.75rem, 8vw, 6rem)'
            'line-height'     = '0.95'
            'letter-spacing'  = '-0.06em'
        })

    New-CssRule -Selector '.lead' -Declaration ([ordered]@{
            'margin'      = '1.5rem 0 0'
            'max-width'   = '42rem'
            'color'       = '#cbd5e1'
            'font-size'   = 'clamp(1.05rem, 2vw, 1.35rem)'
            'line-height' = '1.65'
        })

    New-CssRule -Selector '.link-grid' -Declaration ([ordered]@{
            'display'    = 'grid'
            'gap'        = '0.85rem'
            'margin-top' = '2rem'
        })

    New-CssRule -Selector '.link-grid a' -Declaration ([ordered]@{
            'display'         = 'flex'
            'align-items'     = 'center'
            'justify-content' = 'space-between'
            'gap'             = '1rem'
            'padding'         = '1rem 1.15rem'
            'border'          = '1px solid rgba(148, 163, 184, 0.25)'
            'border-radius'   = '1rem'
            'color'           = '#f8fafc'
            'text-decoration' = 'none'
            'background'      = 'rgba(255, 255, 255, 0.06)'
        })

    New-CssRule -Selector '.link-grid a:hover', '.link-grid a:focus-visible' -Declaration ([ordered]@{
            'border-color' = 'rgba(103, 232, 249, 0.75)'
            'outline'      = 'none'
            'background'   = 'rgba(103, 232, 249, 0.12)'
        })
)

$css = ConvertTo-CssDocument -Rule $rules

$target = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
$directory = Split-Path -Path $target -Parent
if ($directory -and -not (Test-Path -LiteralPath $directory)) {
    New-Item -ItemType Directory -Path $directory -Force | Out-Null
}

Set-Content -LiteralPath $target -Value $css -Encoding utf8NoBOM -NoNewline

Write-Verbose "Stylesheet geschrieben nach $target"
