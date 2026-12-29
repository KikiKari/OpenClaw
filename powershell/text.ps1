#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "c6785d95b42649e80da1437042cbebdf7d0a7c8399c0b46f247141c14ca3646c", "source_sha256": "1a6f547024d44aa1c6ef7cfac921644043b72e7b828735a3abcdb0a2832faa79", "target_language": "powershell"}
# text.css — portiert nach powershell
# Quelle: css, workspace@local:skills/github-clones/openclaw/ui/src/styles/chat/text.css
# Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true, Position = 0)]
    [string]$Path
)

function New-Declaration {
    param(
        [Parameter(Mandatory = $true)][string]$Property,
        [Parameter(Mandatory = $true)][string]$Value
    )

    [pscustomobject]@{
        Property = $Property
        Value    = $Value
    }
}

function New-Rule {
    param(
        [Parameter(Mandatory = $true)][string]$Selector,
        [Parameter(Mandatory = $true)][object[]]$Declarations
    )

    [pscustomobject]@{
        Type         = 'Rule'
        Selector     = $Selector
        Declarations = $Declarations
    }
}

function New-Comment {
    param(
        [Parameter(Mandatory = $true)][string[]]$Lines
    )

    [pscustomobject]@{
        Type  = 'Comment'
        Lines = $Lines
    }
}

function New-Media {
    param(
        [Parameter(Mandatory = $true)][string]$Query,
        [Parameter(Mandatory = $true)][object[]]$Children
    )

    [pscustomobject]@{
        Type     = 'Media'
        Query    = $Query
        Children = $Children
    }
}

function Add-CssNode {
    param(
        [Parameter(Mandatory = $true)][System.Text.StringBuilder]$Builder,
        [Parameter(Mandatory = $true)][object]$Node,
        [int]$Level = 0
    )

    $indent = '  ' * $Level

    switch ($Node.Type) {
        'Comment' {
            for ($i = 0; $i -lt $Node.Lines.Count; $i++) {
                if ($i -eq 0) {
                    [void]$Builder.AppendLine("$indent/* $($Node.Lines[$i])")
                }
                elseif ($i -eq $Node.Lines.Count - 1) {
                    [void]$Builder.AppendLine("$indent   $($Node.Lines[$i]) */")
                }
                else {
                    [void]$Builder.AppendLine("$indent   $($Node.Lines[$i])")
                }
            }
        }
        'Rule' {
            [void]$Builder.AppendLine("$indent$($Node.Selector) {")
            foreach ($declaration in $Node.Declarations) {
                [void]$Builder.AppendLine("$indent  $($declaration.Property): $($declaration.Value);")
            }
            [void]$Builder.AppendLine("$indent}")
        }
        'Media' {
            [void]$Builder.AppendLine("$indent@media $($Node.Query) {")
            foreach ($child in $Node.Children) {
                Add-CssNode -Builder $Builder -Node $child -Level ($Level + 1)
            }
            [void]$Builder.AppendLine("$indent}")
        }
        default {
            throw "Unbekannter CSS-Knotentyp: $($Node.Type)"
        }
    }
}

$document = @(
    (New-Comment -Lines @(
        '============================================='
        'CHAT TEXT STYLING'
        '============================================='
    ))
    (New-Rule '.chat-thinking' @(
        (New-Declaration 'margin-bottom' '10px')
        (New-Declaration 'padding' '10px 12px')
        (New-Declaration 'border-radius' 'var(--radius-md)')
        (New-Declaration 'border' '1px dashed rgba(255, 255, 255, 0.18)')
        (New-Declaration 'background' 'rgba(255, 255, 255, 0.04)')
        (New-Declaration 'color' 'var(--muted)')
        (New-Declaration 'font-size' '12px')
        (New-Declaration 'line-height' '1.4')
    ))
    (New-Rule ':root[data-theme-mode="light"] .chat-thinking' @(
        (New-Declaration 'border-color' 'rgba(16, 24, 40, 0.25)')
        (New-Declaration 'background' 'rgba(16, 24, 40, 0.04)')
    ))
    (New-Rule '.chat-text' @(
        (New-Declaration 'font-size' '14px')
        (New-Declaration 'line-height' '1.5')
        (New-Declaration 'word-wrap' 'break-word')
        (New-Declaration 'overflow-wrap' 'break-word')
    ))
    (New-Rule '.chat-text :where(p, ul, ol, pre, blockquote, table)' @(
        (New-Declaration 'margin' '0')
    ))
    (New-Rule '.chat-text :where(p + p, p + ul, p + ol, p + pre, p + blockquote)' @(
        (New-Declaration 'margin-top' '0.75em')
    ))
    (New-Rule '.chat-text :where(ul, ol)' @(
        (New-Declaration 'padding-left' '1.5em')
    ))
    (New-Rule '.chat-text :where(li + li)' @(
        (New-Declaration 'margin-top' '0.25em')
    ))
    (New-Rule '.chat-text :where(a)' @(
        (New-Declaration 'color' 'var(--accent)')
        (New-Declaration 'text-decoration' 'underline')
        (New-Declaration 'text-underline-offset' '2px')
    ))
    (New-Rule '.chat-text :where(a:hover)' @(
        (New-Declaration 'opacity' '0.8')
    ))
    (New-Rule '.chat-text :where(code)' @(
        (New-Declaration 'font-family' 'var(--mono)')
        (New-Declaration 'font-size' '0.9em')
    ))
    (New-Rule '.chat-text :where(.markdown-inline-image)' @(
        (New-Declaration 'display' 'block')
        (New-Declaration 'max-width' 'min(100%, 420px)')
        (New-Declaration 'max-height' '320px')
        (New-Declaration 'width' 'auto')
        (New-Declaration 'height' 'auto')
        (New-Declaration 'margin-top' '0.75em')
        (New-Declaration 'border' '1px solid var(--border)')
        (New-Declaration 'border-radius' 'var(--radius-md)')
        (New-Declaration 'background' 'color-mix(in srgb, var(--secondary) 70%, transparent)')
        (New-Declaration 'object-fit' 'contain')
    ))
    (New-Rule '.chat-text :where(:not(pre) > code)' @(
        (New-Declaration 'background' 'rgba(0, 0, 0, 0.15)')
        (New-Declaration 'padding' '0.15em 0.4em')
        (New-Declaration 'border-radius' 'var(--radius-sm)')
        (New-Declaration 'overflow-wrap' 'normal')
        (New-Declaration 'word-break' 'keep-all')
    ))
    (New-Rule '.chat-text :where(pre)' @(
        (New-Declaration 'background' 'rgba(0, 0, 0, 0.15)')
        (New-Declaration 'border-radius' 'var(--radius-sm)')
        (New-Declaration 'padding' '10px 12px')
        (New-Declaration 'overflow-x' 'auto')
    ))
    (New-Rule '.chat-text :where(pre code)' @(
        (New-Declaration 'background' 'none')
        (New-Declaration 'padding' '0')
    ))
    (New-Rule '.chat-text :where(blockquote)' @(
        (New-Declaration 'border-left' '3px solid var(--border-strong)')
        (New-Declaration 'padding-left' '12px')
        (New-Declaration 'margin-left' '0')
        (New-Declaration 'color' 'var(--muted)')
        (New-Declaration 'background' 'rgba(255, 255, 255, 0.02)')
        (New-Declaration 'padding' '8px 12px')
        (New-Declaration 'border-radius' '0 var(--radius-sm) var(--radius-sm) 0')
    ))
    (New-Rule '.chat-text :where(blockquote blockquote)' @(
        (New-Declaration 'margin-top' '8px')
        (New-Declaration 'border-left-color' 'var(--border-hover)')
        (New-Declaration 'background' 'rgba(255, 255, 255, 0.03)')
    ))
    (New-Rule '.chat-text :where(blockquote blockquote blockquote)' @(
        (New-Declaration 'border-left-color' 'var(--muted-strong)')
        (New-Declaration 'background' 'rgba(255, 255, 255, 0.04)')
    ))
    (New-Rule ':root[data-theme-mode="light"] .chat-text :where(blockquote)' @(
        (New-Declaration 'background' 'rgba(0, 0, 0, 0.03)')
    ))
    (New-Rule ':root[data-theme-mode="light"] .chat-text :where(blockquote blockquote)' @(
        (New-Declaration 'background' 'rgba(0, 0, 0, 0.05)')
    ))
    (New-Rule ':root[data-theme-mode="light"] .chat-text :where(blockquote blockquote blockquote)' @(
        (New-Declaration 'background' 'rgba(0, 0, 0, 0.04)')
    ))
    (New-Rule ':root[data-theme-mode="light"] .chat-text :where(:not(pre) > code)' @(
        (New-Declaration 'background' 'rgba(0, 0, 0, 0.08)')
        (New-Declaration 'border' '1px solid rgba(0, 0, 0, 0.1)')
    ))
    (New-Rule ':root[data-theme-mode="light"] .chat-text :where(pre)' @(
        (New-Declaration 'background' 'rgba(0, 0, 0, 0.05)')
        (New-Declaration 'border' '1px solid rgba(0, 0, 0, 0.1)')
    ))
    (New-Rule '.chat-text :where(hr)' @(
        (New-Declaration 'border' 'none')
        (New-Declaration 'border-top' '1px solid var(--border)')
        (New-Declaration 'margin' '1em 0')
    ))
    (New-Comment -Lines @(
        '============================================='
        'RTL (Right-to-Left) SUPPORT'
        '============================================='
    ))
    (New-Rule '.chat-text[dir="rtl"]' @(
        (New-Declaration 'text-align' 'right')
    ))
    (New-Rule '.chat-text[dir="rtl"] :where(ul, ol)' @(
        (New-Declaration 'padding-left' '0')
        (New-Declaration 'padding-right' '1.5em')
    ))
    (New-Rule '.chat-text[dir="rtl"] :where(blockquote)' @(
        (New-Declaration 'border-left' 'none')
        (New-Declaration 'border-right' '3px solid var(--border)')
        (New-Declaration 'padding-left' '0')
        (New-Declaration 'padding-right' '1em')
    ))
)

$mobileRules = @(
    (New-Rule '.chat-text :where(pre)' @(
        (New-Declaration 'padding' '8px 10px')
        (New-Declaration 'font-size' '12px')
        (New-Declaration 'border-radius' 'var(--radius-sm)')
    ))
    (New-Rule '.chat-text :where(.markdown-inline-image)' @(
        (New-Declaration 'max-width' '100%')
        (New-Declaration 'max-height' '240px')
    ))
    (New-Rule '.chat-text :where(blockquote)' @(
        (New-Declaration 'padding' '6px 10px')
    ))
)

$document += New-Media -Query '(max-width: 640px)' -Children $mobileRules

$builder = [System.Text.StringBuilder]::new()
foreach ($node in $document) {
    Add-CssNode -Builder $builder -Node $node
}

[System.IO.File]::WriteAllText(
    $Path,
    $builder.ToString(),
    [System.Text.UTF8Encoding]::new($false)
)
