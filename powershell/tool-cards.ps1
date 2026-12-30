#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "ba100f95b96dd5c8b905478c9963d14ae15502b013524cc8d1ddbdc6b648c5e4", "source_sha256": "aa01e8327992827e83740a4c05a53f0f110f8e92d07c9e798c59faf79474d45a", "target_language": "powershell"}
# tool-cards.css — portiert nach powershell
# Quelle: css, Manager: tool-cards.css
# Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true, Position = 0)]
    [string]$OutputPath
)

$rules = [System.Collections.Generic.List[object]]::new()

function Add-CssRule {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Selector,

        [Parameter(Mandatory = $true)]
        [System.Collections.IDictionary]$Declarations,

        [string]$Scope
    )

    $rules.Add([pscustomobject]@{
        Kind         = 'Rule'
        Selector     = $Selector
        Declarations = $Declarations
        Scope        = $Scope
    })
}

function Add-CssComment {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Text
    )

    $rules.Add([pscustomobject]@{
        Kind = 'Comment'
        Text = $Text
    })
}

Add-CssComment 'Tool Card Styles'

Add-CssRule '.chat-tool-card' ([ordered]@{
    border         = '1px solid color-mix(in srgb, var(--border) 85%, transparent)'
    'border-radius' = 'var(--radius-md)'
    padding        = '12px 14px'
    'margin-top'   = '6px'
    background     = 'color-mix(in srgb, var(--card) 88%, var(--secondary) 12%)'
    'box-shadow'   = 'inset 0 1px 0 color-mix(in srgb, var(--bg) 75%, transparent)'
    transition     = "border-color var(--duration-fast) ease-out,`n    background var(--duration-fast) ease-out,`n    box-shadow var(--duration-fast) ease-out"
    'max-height'   = '120px'
    overflow       = 'hidden'
})

Add-CssRule '.chat-tool-card--expanded' ([ordered]@{
    'max-height' = 'none'
    overflow     = 'visible'
})

Add-CssRule '.chat-tool-card:hover' ([ordered]@{
    'border-color' = 'color-mix(in srgb, var(--border-strong) 80%, transparent)'
    background     = 'color-mix(in srgb, var(--card) 70%, var(--bg-hover) 30%)'
    'box-shadow'   = 'inset 0 1px 0 color-mix(in srgb, var(--bg) 85%, transparent)'
})

Add-CssComment 'First tool card in a group - no top margin'
Add-CssRule '.chat-tool-card:first-child' ([ordered]@{
    'margin-top' = '0'
})

Add-CssRule '.chat-tool-card--clickable' ([ordered]@{
    cursor = 'pointer'
})

Add-CssRule '.chat-tool-card--clickable:focus' ([ordered]@{
    outline         = '2px solid var(--accent)'
    'outline-offset' = '2px'
})

Add-CssComment 'Header with title and chevron'
Add-CssRule '.chat-tool-card__header' ([ordered]@{
    display           = 'flex'
    'justify-content' = 'space-between'
    'align-items'     = 'flex-start'
    gap               = '10px'
})

Add-CssRule '.chat-tool-card__actions' ([ordered]@{
    display           = 'inline-flex'
    'align-items'     = 'center'
    gap               = '6px'
    'flex-wrap'       = 'wrap'
    'justify-content' = 'flex-end'
})

Add-CssRule '.chat-tool-card__title' ([ordered]@{
    display       = 'inline-flex'
    'align-items' = 'center'
    gap           = '6px'
    'font-weight' = '600'
    'font-size'   = '14px'
    'line-height' = '1.2'
})

Add-CssRule '.chat-tool-card__icon' ([ordered]@{
    display           = 'inline-flex'
    'align-items'     = 'center'
    'justify-content' = 'center'
    width             = '16px'
    height            = '16px'
    'flex-shrink'     = '0'
})

Add-CssRule '.chat-tool-card__icon svg' ([ordered]@{
    width            = '14px'
    height           = '14px'
    stroke           = 'currentColor'
    fill             = 'none'
    'stroke-width'   = '1.5px'
    'stroke-linecap' = 'round'
    'stroke-linejoin' = 'round'
})

Add-CssComment '"View >" action link'
Add-CssRule '.chat-tool-card__action, .chat-tool-card__action-btn' ([ordered]@{
    display       = 'inline-flex'
    'align-items' = 'center'
    'justify-content' = 'center'
    gap           = '4px'
    'font-size'   = '11px'
    color         = 'var(--muted)'
    opacity       = '1'
    transition    = "color 150ms ease-out,`n    background 150ms ease-out,`n    border-color 150ms ease-out"
})

Add-CssRule '.chat-tool-card__action-btn' ([ordered]@{
    width          = '28px'
    height         = '28px'
    padding        = '0'
    border         = '1px solid color-mix(in srgb, var(--border) 80%, transparent)'
    'border-radius' = '999px'
    background     = 'color-mix(in srgb, var(--secondary) 55%, transparent)'
    cursor         = 'pointer'
    font           = 'inherit'
})

Add-CssRule '.chat-tool-card__action-icon' ([ordered]@{
    display           = 'inline-flex'
    'align-items'     = 'center'
    'justify-content' = 'center'
})

Add-CssRule '.chat-tool-card__action-icon svg' ([ordered]@{
    width            = '11px'
    height           = '11px'
    stroke           = 'currentColor'
    fill             = 'none'
    'stroke-width'   = '1.5px'
    'stroke-linecap' = 'round'
    'stroke-linejoin' = 'round'
})

Add-CssRule '.chat-tool-card--clickable:hover .chat-tool-card__action, .chat-tool-card__action-btn:hover, .chat-tool-card__action-btn:focus-visible' ([ordered]@{
    color         = 'var(--text)'
    background    = 'color-mix(in srgb, var(--bg-hover) 70%, transparent)'
    'border-color' = 'color-mix(in srgb, var(--border-strong) 70%, transparent)'
})

Add-CssComment 'Status indicator for completed/empty results'
Add-CssRule '.chat-tool-card__status' ([ordered]@{
    display       = 'inline-flex'
    'align-items' = 'center'
    color         = 'var(--ok)'
})

Add-CssRule '.chat-tool-card__status svg' ([ordered]@{
    width            = '14px'
    height           = '14px'
    stroke           = 'currentColor'
    fill             = 'none'
    'stroke-width'   = '2px'
    'stroke-linecap' = 'round'
    'stroke-linejoin' = 'round'
})

Add-CssRule '.chat-tool-card__status-text' ([ordered]@{
    'font-size' = '11px'
    'margin-top' = '10px'
})

Add-CssRule '.chat-tool-card__detail' ([ordered]@{
    'font-size' = '12px'
    color       = 'var(--muted)'
    'margin-top' = '6px'
})

Add-CssComment 'Collapsed preview - fixed height with truncation'
Add-CssRule '.chat-tools-inline' ([ordered]@{
    display = 'grid'
    gap     = '6px'
})

Add-CssRule '.chat-tool-card__block' ([ordered]@{
    'margin-top' = '12px'
})

Add-CssRule '.chat-tool-card__preview, .chat-tool-card__raw' ([ordered]@{
    'margin-top' = '12px'
})

Add-CssRule '.chat-tool-card__preview' ([ordered]@{
    border         = '1px solid color-mix(in srgb, var(--border) 78%, transparent)'
    'border-radius' = 'var(--radius-md)'
    background     = 'color-mix(in srgb, var(--secondary) 78%, transparent)'
    overflow       = 'hidden'
})

Add-CssRule '.chat-tool-card__preview-header' ([ordered]@{
    display           = 'flex'
    'align-items'     = 'center'
    'justify-content' = 'space-between'
    gap               = '10px'
    padding           = '10px 12px'
    'border-bottom'   = '1px solid color-mix(in srgb, var(--border) 72%, transparent)'
    background        = 'color-mix(in srgb, var(--card) 82%, transparent)'
})

Add-CssRule '.chat-tool-card__preview-label' ([ordered]@{
    'font-size'      = '11px'
    'font-weight'    = '600'
    'letter-spacing' = '0.04em'
    'text-transform' = 'uppercase'
    color            = 'var(--muted)'
})

Add-CssRule '.chat-tool-card__preview-tabs' ([ordered]@{
    display       = 'inline-flex'
    'align-items' = 'center'
    gap           = '4px'
})

Add-CssRule '.chat-tool-card__preview-tab' ([ordered]@{
    border         = '1px solid color-mix(in srgb, var(--border) 76%, transparent)'
    background     = 'color-mix(in srgb, var(--bg) 72%, transparent)'
    color          = 'var(--muted)'
    'border-radius' = '999px'
    padding        = '4px 10px'
    font           = 'inherit'
    'font-size'    = '12px'
    cursor         = 'pointer'
    transition     = "color 150ms ease-out,`n    border-color 150ms ease-out,`n    background 150ms ease-out"
})

Add-CssRule '.chat-tool-card__preview-tab.is-active, .chat-tool-card__preview-tab:hover, .chat-tool-card__preview-tab:focus-visible' ([ordered]@{
    color         = 'var(--text)'
    'border-color' = 'color-mix(in srgb, var(--border-strong) 80%, transparent)'
    background    = 'color-mix(in srgb, var(--card) 92%, transparent)'
})

Add-CssRule '.chat-tool-card__preview-panel' ([ordered]@{
    padding = '12px'
})

Add-CssRule '.chat-tool-card__preview-frame' ([ordered]@{
    display        = 'block'
    width          = '100%'
    'min-height'   = '420px'
    border         = '1px solid color-mix(in srgb, var(--border) 68%, transparent)'
    'border-radius' = 'var(--radius-md)'
    background     = '#fff'
})

Add-CssRule '.chat-tool-card__raw-toggle' ([ordered]@{
    width             = '100%'
    display           = 'inline-flex'
    'align-items'     = 'center'
    'justify-content' = 'space-between'
    gap               = '8px'
    padding           = '10px 12px'
    border            = '1px solid color-mix(in srgb, var(--border) 75%, transparent)'
    'border-radius'   = 'var(--radius-md)'
    background        = 'color-mix(in srgb, var(--secondary) 68%, transparent)'
    color             = 'var(--muted)'
    font              = 'inherit'
    'font-size'       = '12px'
    cursor            = 'pointer'
    transition        = "color 150ms ease-out,`n    border-color 150ms ease-out,`n    background 150ms ease-out"
})

Add-CssRule '.chat-tool-card__raw-toggle:hover, .chat-tool-card__raw-toggle:focus-visible' ([ordered]@{
    color         = 'var(--text)'
    'border-color' = 'color-mix(in srgb, var(--border-strong) 80%, transparent)'
    background    = 'color-mix(in srgb, var(--card) 92%, transparent)'
})

Add-CssRule '.chat-tool-card__raw-toggle[aria-expanded="true"] .chat-tool-card__raw-toggle-icon' ([ordered]@{
    transform = 'rotate(180deg)'
})

Add-CssRule '.chat-tool-card__raw-toggle-icon' ([ordered]@{
    display           = 'inline-flex'
    'align-items'     = 'center'
    'justify-content' = 'center'
    transition        = 'transform 150ms ease-out'
})

Add-CssRule '.chat-tool-card__raw-toggle-icon svg' ([ordered]@{
    width            = '14px'
    height           = '14px'
    stroke           = 'currentColor'
    fill             = 'none'
    'stroke-width'   = '1.6px'
    'stroke-linecap' = 'round'
    'stroke-linejoin' = 'round'
})

Add-CssRule '.chat-tool-card__raw-body' ([ordered]@{
    'margin-top' = '8px'
})

Add-CssRule '.chat-tool-card__block-header' ([ordered]@{
    display       = 'inline-flex'
    'align-items' = 'center'
    gap           = '6px'
    'margin-bottom' = '6px'
    color         = 'var(--muted)'
})

Add-CssRule '.chat-tool-card__block-icon' ([ordered]@{
    display           = 'inline-flex'
    'align-items'     = 'center'
    'justify-content' = 'center'
    width             = '14px'
    height            = '14px'
})

Add-CssRule '.chat-tool-card__block-icon svg' ([ordered]@{
    width            = '14px'
    height           = '14px'
    stroke           = 'currentColor'
    fill             = 'none'
    'stroke-width'   = '1.5px'
    'stroke-linecap' = 'round'
    'stroke-linejoin' = 'round'
})

Add-CssRule '.chat-tool-card__block-label' ([ordered]@{
    'font-size'      = '11px'
    'font-weight'    = '600'
    'letter-spacing' = '0.04em'
    'text-transform' = 'uppercase'
    color            = 'inherit'
})

Add-CssRule '.chat-tool-card__block-preview, .chat-tool-card__block-content, .chat-tool-card__block-empty' ([ordered]@{
    margin          = '0'
    padding         = '11px 12px'
    'border-radius' = 'var(--radius-md)'
    border          = '1px solid color-mix(in srgb, var(--border) 75%, transparent)'
    background      = 'color-mix(in srgb, var(--secondary) 82%, transparent)'
    'font-size'     = '11px'
    'line-height'   = '1.45'
    'white-space'   = 'pre-wrap'
    'word-break'    = 'break-word'
})

Add-CssRule '.chat-tool-card__block-preview, .chat-tool-card__block-empty' ([ordered]@{
    color = 'var(--muted)'
})

Add-CssRule '.chat-tool-card__block-content' ([ordered]@{
    color      = 'var(--text)'
    'overflow-x' = 'auto'
})

Add-CssRule '.chat-tool-card__block-preview' ([ordered]@{
    overflow     = 'hidden'
    'max-height' = '52px'
})

Add-CssRule '.chat-tools-summary' ([ordered]@{
    display          = 'flex'
    'align-items'    = 'center'
    gap              = '6px'
    padding          = '8px 12px'
    cursor           = 'pointer'
    'font-size'      = '12px'
    'font-weight'    = '500'
    color            = 'var(--muted)'
    'user-select'    = 'none'
    'list-style'     = 'none'
    transition       = "color 150ms ease,`n    background 150ms ease"
})

Add-CssRule '.chat-tools-summary::-webkit-details-marker' ([ordered]@{
    display = 'none'
})

Add-CssRule '.chat-tools-summary::before' ([ordered]@{
    content       = '"▸"'
    'font-size'   = '10px'
    'flex-shrink' = '0'
    transition    = 'transform 150ms ease'
})

Add-CssRule '.chat-tools-collapse[open] > .chat-tools-summary::before' ([ordered]@{
    transform = 'rotate(90deg)'
})

Add-CssRule '.chat-tools-summary:hover' ([ordered]@{
    color      = 'var(--text)'
    background = 'color-mix(in srgb, var(--bg-hover) 50%, transparent)'
})

Add-CssRule '.chat-tools-summary__icon' ([ordered]@{
    display       = 'inline-flex'
    'align-items' = 'center'
    width         = '14px'
    height        = '14px'
    color         = 'var(--accent)'
    opacity       = '0.7'
    'flex-shrink' = '0'
})

Add-CssRule '.chat-tools-summary__icon svg' ([ordered]@{
    width            = '14px'
    height           = '14px'
    stroke           = 'currentColor'
    fill             = 'none'
    'stroke-width'   = '1.5px'
    'stroke-linecap' = 'round'
    'stroke-linejoin' = 'round'
})

Add-CssRule '.chat-tools-summary__count' ([ordered]@{
    'font-weight' = '600'
    color         = 'var(--text)'
})

Add-CssRule '.chat-tools-summary__names' ([ordered]@{
    color            = 'var(--muted)'
    'font-weight'    = '400'
    overflow         = 'hidden'
    'text-overflow'  = 'ellipsis'
    'white-space'    = 'nowrap'
})

Add-CssRule '.chat-tools-collapse__body' ([ordered]@{
    padding       = '4px 12px 12px'
    'border-top'  = '1px solid color-mix(in srgb, var(--border) 60%, transparent)'
})

Add-CssRule '.chat-tools-collapse__body .chat-tool-card:first-child' ([ordered]@{
    'margin-top' = '8px'
})

Add-CssRule '.chat-json-collapse' ([ordered]@{
    'margin-top'   = '4px'
    border         = '1px solid color-mix(in srgb, var(--border) 80%, transparent)'
    'border-radius' = 'var(--radius-md)'
    background     = 'color-mix(in srgb, var(--secondary) 60%, transparent)'
    overflow       = 'hidden'
})

Add-CssRule '.chat-json-summary' ([ordered]@{
    display       = 'flex'
    'align-items' = 'center'
    gap           = '6px'
    padding       = '6px 10px'
    cursor        = 'pointer'
    'font-size'   = '12px'
    color         = 'var(--muted)'
    'user-select' = 'none'
    'list-style'  = 'none'
    transition    = "color 150ms ease,`n    background 150ms ease"
})

Add-CssRule '.chat-json-summary::-webkit-details-marker' ([ordered]@{
    display = 'none'
})

Add-CssRule '.chat-json-summary::before' ([ordered]@{
    content       = '"▸"'
    'font-size'   = '10px'
    'flex-shrink' = '0'
    transition    = 'transform 150ms ease'
})

Add-CssRule '.chat-json-collapse[open] > .chat-json-summary::before' ([ordered]@{
    transform = 'rotate(90deg)'
})

Add-CssRule '.chat-json-summary:hover' ([ordered]@{
    color      = 'var(--text)'
    background = 'color-mix(in srgb, var(--bg-hover) 50%, transparent)'
})

Add-CssRule '.chat-json-badge' ([ordered]@{
    display          = 'inline-flex'
    'align-items'    = 'center'
    padding          = '1px 5px'
    'border-radius'  = 'var(--radius-sm)'
    background       = 'color-mix(in srgb, var(--accent) 15%, transparent)'
    color            = 'var(--accent)'
    'font-size'      = '10px'
    'font-weight'    = '600'
    'text-transform' = 'uppercase'
    'letter-spacing' = '0.04em'
    'line-height'    = '1.4'
    'flex-shrink'    = '0'
})

Add-CssRule '.chat-json-label' ([ordered]@{
    'font-family'   = 'var(--mono)'
    'font-size'     = '11px'
    overflow        = 'hidden'
    'text-overflow' = 'ellipsis'
    'white-space'   = 'nowrap'
})

Add-CssRule '.chat-json-content' ([ordered]@{
    margin          = '0'
    padding         = '10px 12px'
    'border-top'    = '1px solid color-mix(in srgb, var(--border) 60%, transparent)'
    'font-family'   = 'var(--mono)'
    'font-size'     = '12px'
    'line-height'   = '1.5'
    color           = 'var(--text)'
    'overflow-x'    = 'auto'
    'max-height'    = '400px'
    'overflow-y'    = 'auto'
})

Add-CssRule '.chat-json-content code' ([ordered]@{
    'font-family' = 'inherit'
    'font-size'   = 'inherit'
})

Add-CssRule '.chat-tool-msg-collapse' ([ordered]@{
    'margin-top' = '2px'
})

Add-CssRule '.chat-tool-msg-summary' ([ordered]@{
    display          = 'flex'
    'align-items'    = 'center'
    gap              = '6px'
    padding          = '6px 10px'
    cursor           = 'pointer'
    'font-size'      = '12px'
    color            = 'var(--muted)'
    'user-select'    = 'none'
    'list-style'     = 'none'
    border           = '1px solid color-mix(in srgb, var(--border) 75%, transparent)'
    'border-radius'  = 'var(--radius-md)'
    background       = 'color-mix(in srgb, var(--bg-hover) 35%, transparent)'
    width            = '100%'
    'text-align'     = 'left'
    appearance       = 'none'
    '-webkit-appearance' = 'none'
    font             = 'inherit'
    transition       = "color 150ms ease,`n    background 150ms ease,`n    border-color 150ms ease"
})

Add-CssRule '.chat-tool-msg-summary[type="button"]' ([ordered]@{
    background = 'color-mix(in srgb, var(--bg-hover) 35%, transparent)'
})

Add-CssRule '.chat-tool-msg-summary::-webkit-details-marker' ([ordered]@{
    display = 'none'
})

Add-CssRule '.chat-tool-msg-summary::before' ([ordered]@{
    content       = '"▸"'
    'font-size'   = '10px'
    'flex-shrink' = '0'
    transition    = 'transform 150ms ease'
})

Add-CssRule '.chat-tool-msg-collapse--static > .chat-tool-msg-summary::before' ([ordered]@{
    display = 'none'
})

Add-CssRule '.chat-tool-msg-collapse--manual.is-open > .chat-tool-msg-summary::before, .chat-tool-msg-summary[aria-expanded="true"]::before' ([ordered]@{
    transform = 'rotate(90deg)'
})

Add-CssRule '.chat-tool-msg-collapse[open] > .chat-tool-msg-summary::before' ([ordered]@{
    transform = 'rotate(90deg)'
})

Add-CssRule '.chat-tool-msg-summary:hover' ([ordered]@{
    color         = 'var(--text)'
    background    = 'color-mix(in srgb, var(--bg-hover) 60%, transparent)'
    'border-color' = 'color-mix(in srgb, var(--border-strong) 70%, transparent)'
})

Add-CssRule '.chat-tool-msg-summary__icon' ([ordered]@{
    display       = 'inline-flex'
    'align-items' = 'center'
    'justify-content' = 'center'
    width         = '14px'
    height        = '14px'
    color         = 'var(--accent)'
    opacity       = '0.75'
    'flex-shrink' = '0'
})

Add-CssRule '.chat-tool-msg-summary__icon svg' ([ordered]@{
    width            = '14px'
    height           = '14px'
    stroke           = 'currentColor'
    fill             = 'none'
    'stroke-width'   = '1.5px'
    'stroke-linecap' = 'round'
    'stroke-linejoin' = 'round'
})

Add-CssRule '.chat-tool-msg-summary__label' ([ordered]@{
    'font-weight' = '600'
    color         = 'var(--text)'
    'flex-shrink' = '0'
})

Add-CssRule '.chat-tool-msg-summary__names' ([ordered]@{
    'font-family'   = 'var(--mono)'
    'font-size'     = '11px'
    opacity         = '0.85'
    flex            = '1 1 0'
    overflow        = 'hidden'
    'text-overflow' = 'ellipsis'
    'white-space'   = 'nowrap'
    'min-width'     = '0'
})

Add-CssRule '.chat-tool-msg-summary__preview' ([ordered]@{
    'font-family'   = 'var(--mono)'
    'font-size'     = '11px'
    opacity         = '0.85'
    flex            = '1 1 0'
    overflow        = 'hidden'
    'text-overflow' = 'ellipsis'
    'white-space'   = 'nowrap'
    'min-width'     = '0'
})

Add-CssRule '.chat-tool-msg-summary__spacer' ([ordered]@{
    flex = '1 1 auto'
})

Add-CssRule '.chat-tool-msg-summary__btn' ([ordered]@{
    width          = '24px'
    height         = '24px'
    padding        = '0'
    border         = '1px solid color-mix(in srgb, var(--border) 70%, transparent)'
    'border-radius' = '999px'
    background     = 'color-mix(in srgb, var(--secondary) 55%, transparent)'
    color          = 'var(--muted)'
    display        = 'inline-flex'
    'align-items'  = 'center'
    'justify-content' = 'center'
    cursor         = 'pointer'
    'flex-shrink'  = '0'
})

Add-CssRule '.chat-tool-msg-summary__btn:hover, .chat-tool-msg-summary__btn:focus-visible' ([ordered]@{
    color         = 'var(--text)'
    background    = 'color-mix(in srgb, var(--bg-hover) 70%, transparent)'
    'border-color' = 'color-mix(in srgb, var(--border-strong) 70%, transparent)'
})

Add-CssRule '.chat-tool-msg-summary__btn svg' ([ordered]@{
    width            = '11px'
    height           = '11px'
    stroke           = 'currentColor'
    fill             = 'none'
    'stroke-width'   = '1.5px'
    'stroke-linecap' = 'round'
    'stroke-linejoin' = 'round'
})

Add-CssRule '.chat-tool-msg-body' ([ordered]@{
    'padding-top' = '8px'
})

Add-CssComment 'Reading Indicator'
Add-CssRule '.chat-reading-indicator' ([ordered]@{
    background = 'transparent'
    border     = '1px solid var(--border)'
    padding    = '12px'
    display    = 'inline-flex'
})

Add-CssRule '.chat-reading-indicator__dots' ([ordered]@{
    display       = 'flex'
    gap           = '6px'
    'align-items' = 'center'
})

Add-CssRule '.chat-reading-indicator__dots span' ([ordered]@{
    width          = '6px'
    height         = '6px'
    'border-radius' = '50%'
    background     = 'var(--muted)'
    animation      = 'reading-pulse 1.4s ease-in-out infinite'
})

Add-CssRule '.chat-reading-indicator__dots span:nth-child(1)' ([ordered]@{
    'animation-delay' = '0s'
})

Add-CssRule '.chat-reading-indicator__dots span:nth-child(2)' ([ordered]@{
    'animation-delay' = '0.2s'
})

Add-CssRule '.chat-reading-indicator__dots span:nth-child(3)' ([ordered]@{
    'animation-delay' = '0.4s'
})

Add-CssRule '0%, 60%, 100%' ([ordered]@{
    opacity   = '0.3'
    transform = 'scale(0.8)'
}) -Scope '@keyframes reading-pulse'

Add-CssRule '30%' ([ordered]@{
    opacity   = '1'
    transform = 'scale(1)'
}) -Scope '@keyframes reading-pulse'

Add-CssComment 'Responsive styles for viewport widths up to 768px'
Add-CssRule '.chat-tool-card' ([ordered]@{
    padding      = '8px 10px'
    'max-height' = '100px'
}) -Scope '@media (max-width: 768px)'

Add-CssRule '.chat-tool-card__title' ([ordered]@{
    'font-size' = '12px'
}) -Scope '@media (max-width: 768px)'

Add-CssRule '.chat-tool-card__preview' ([ordered]@{
    padding      = '6px 8px'
    'margin-top' = '6px'
    'font-size'  = '10px'
    'max-height' = '36px'
}) -Scope '@media (max-width: 768px)'

Add-CssRule '.chat-tool-card__detail' ([ordered]@{
    'font-size' = '11px'
}) -Scope '@media (max-width: 768px)'

Add-CssRule '.chat-tools-summary' ([ordered]@{
    padding = '6px 10px'
}) -Scope '@media (max-width: 768px)'

Add-CssRule '.chat-tools-collapse__body' ([ordered]@{
    padding = '4px 10px 10px'
}) -Scope '@media (max-width: 768px)'

Add-CssRule '.chat-json-content' ([ordered]@{
    padding      = '8px 10px'
    'font-size'  = '11px'
    'max-height' = '300px'
}) -Scope '@media (max-width: 768px)'

Add-CssComment 'Responsive styles for viewport widths up to 480px'
Add-CssRule '.chat-tool-card' ([ordered]@{
    padding      = '6px 8px'
    'max-height' = '80px'
}) -Scope '@media (max-width: 480px)'

Add-CssRule '.chat-tool-card__preview' ([ordered]@{
    padding      = '4px 6px'
    'max-height' = '28px'
}) -Scope '@media (max-width: 480px)'

Add-CssRule '.chat-json-content' ([ordered]@{
    'max-height' = '200px'
}) -Scope '@media (max-width: 480px)'

$builder = [System.Text.StringBuilder]::new()
$currentScope = $null

foreach ($item in $rules) {
    if ($item.Kind -eq 'Comment') {
        [void]$builder.AppendLine("/* $($item.Text) */")
        continue
    }

    if ($item.Scope -ne $currentScope) {
        if ($null -ne $currentScope) {
            [void]$builder.AppendLine('}')
            [void]$builder.AppendLine()
        }

        $currentScope = $item.Scope
        if ($null -ne $currentScope) {
            [void]$builder.AppendLine("$currentScope {")
        }
    }

    $indent = if ($null -ne $currentScope) { '  ' } else { '' }
    $ruleIndent = if ($null -ne $currentScope) { '  ' } else { '' }
    [void]$builder.AppendLine("$ruleIndent$($item.Selector) {")

    foreach ($declaration in $item.Declarations.GetEnumerator()) {
        [void]$builder.AppendLine("$indent  $($declaration.Key): $($declaration.Value);")
    }

    [void]$builder.AppendLine("$ruleIndent}")
    [void]$builder.AppendLine()
}

if ($null -ne $currentScope) {
    [void]$builder.AppendLine('}')
}

$fullPath = [System.IO.Path]::GetFullPath($OutputPath)
$directory = [System.IO.Path]::GetDirectoryName($fullPath)

if (-not [string]::IsNullOrEmpty($directory) -and -not [System.IO.Directory]::Exists($directory)) {
    [void][System.IO.Directory]::CreateDirectory($directory)
}

[System.IO.File]::WriteAllText(
    $fullPath,
    $builder.ToString(),
    [System.Text.UTF8Encoding]::new($false)
)
