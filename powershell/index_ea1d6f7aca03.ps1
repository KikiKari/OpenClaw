#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "5ef5940b657d6fb150c3cc6667be8f44d9c4580376feb652e78cafba9f900744", "source_sha256": "daf22c296c801d3d533083361cc59fbdc22e5bfe528aa4bad1973b54cc5448a4", "target_language": "powershell"}
# index.css — portiert nach powershell
# Quelle: css, OpenClaw@main:src/index.css
# Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true, Position = 0)]
    [string]$Path
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$script:NewLine = "`n"

function New-CssDeclaration {
    param(
        [Parameter(Mandatory = $true)][string]$Property,
        [Parameter(Mandatory = $true)][string[]]$Value
    )

    [pscustomobject]@{
        Property = $Property
        Value    = $Value
    }
}

function New-CssRule {
    param(
        [Parameter(Mandatory = $true)][string]$Selector,
        [Parameter(Mandatory = $true)][object[]]$Declarations
    )

    [pscustomobject]@{
        Selector     = $Selector
        Declarations = $Declarations
    }
}

function Format-CssDeclaration {
    param(
        [Parameter(Mandatory = $true)][object]$Declaration
    )

    $lines = @($Declaration.Value)
    $builder = [System.Text.StringBuilder]::new()
    [void]$builder.Append('  ').Append($Declaration.Property).Append(': ').Append($lines[0])

    for ($i = 1; $i -lt $lines.Count; $i++) {
        [void]$builder.Append($script:NewLine)
        [void]$builder.Append('    ').Append($lines[$i])
    }

    [void]$builder.Append(';')
    $builder.ToString()
}

function Format-CssRule {
    param(
        [Parameter(Mandatory = $true)][object]$Rule
    )

    $builder = [System.Text.StringBuilder]::new()
    [void]$builder.Append($Rule.Selector).Append(' {').Append($script:NewLine)

    foreach ($declaration in $Rule.Declarations) {
        [void]$builder.Append((Format-CssDeclaration -Declaration $declaration)).Append($script:NewLine)
    }

    [void]$builder.Append('}')
    $builder.ToString()
}

function Format-CssDocument {
    param(
        [Parameter(Mandatory = $true)][object[]]$Rules
    )

    $blocks = foreach ($rule in $Rules) {
        Format-CssRule -Rule $rule
    }

    ($blocks -join ($script:NewLine + $script:NewLine)) + $script:NewLine
}

# Aufbau des Stylesheets: Regeln mit ihren Deklarationen
$rules = @(
    (New-CssRule -Selector 'body' -Declarations @(
        (New-CssDeclaration -Property 'margin' -Value '0'),
        (New-CssDeclaration -Property 'font-family' -Value @(
            "-apple-system, BlinkMacSystemFont, 'Segoe UI', 'Roboto', 'Oxygen',",
            "'Ubuntu', 'Cantarell', 'Fira Sans', 'Droid Sans', 'Helvetica Neue',",
            'sans-serif'
        )),
        (New-CssDeclaration -Property '-webkit-font-smoothing' -Value 'antialiased'),
        (New-CssDeclaration -Property '-moz-osx-font-smoothing' -Value 'grayscale')
    )),
    (New-CssRule -Selector 'code' -Declarations @(
        (New-CssDeclaration -Property 'font-family' -Value @(
            "source-code-pro, Menlo, Monaco, Consolas, 'Courier New',",
            'monospace'
        ))
    ))
)

$css = Format-CssDocument -Rules $rules

$resolvedPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
$directory = Split-Path -Parent -Path $resolvedPath

if ($directory -and -not (Test-Path -LiteralPath $directory)) {
    New-Item -ItemType Directory -Path $directory -Force | Out-Null
}

Set-Content -LiteralPath $resolvedPath -Value $css -NoNewline -Encoding utf8
