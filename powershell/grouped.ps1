#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "04d56438334365864c95f17e35e7336375720be638471ec42e7cd63fc699a6ae", "source_sha256": "be7071091b8a4e461f665879c436317756f6591f0bcf132f78e03c8b0bb8eb0d", "target_language": "powershell"}
# grouped.css — portiert nach powershell
# Quelle: css, Manager: grouped.css
# Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

param(
    [Parameter(Mandatory = $true, Position = 0)]
    [string]$OutputPath
)

$nodes = [System.Collections.ArrayList]::new()

function Add-CssComment {
    param(
        [System.Collections.IList]$Target,
        [string]$Text
    )

    [void]$Target.Add([pscustomobject]@{
        Kind = 'Comment'
        Text = $Text
    })
}

function Add-CssRule {
    param(
        [System.Collections.IList]$Target,
        [string]$Selector,
        [System.Collections.IDictionary]$Declarations
    )

    [void]$Target.Add([pscustomobject]@{
        Kind         = 'Rule'
        Selector     = $Selector
        Declarations = $Declarations
    })
}

function Add-CssAtRule {
    param(
        [System.Collections.IList]$Target,
        [string]$Header,
        [System.Collections.IList]$Children
    )

    [void]$Target.Add([pscustomobject]@{
        Kind     = 'AtRule'
        Header   = $Header
        Children = $Children
    })
}

function Write-CssNode {
    param(
        [System.Text.StringBuilder]$Builder,
        [object]$Node,
        [int]$Depth
    )

    $indent = '  ' * $Depth

    switch ($Node.Kind) {
        'Comment' {
            [void]$Builder.Append($indent)
            [void]$Builder.AppendLine($Node.Text)
        }
        'Rule' {
            [void]$Builder.Append($indent)
            [void]$Builder.Append($Node.Selector)
            [void]$Builder.AppendLine(' {')

            foreach ($declaration in $Node.Declarations.GetEnumerator()) {
                [void]$Builder.Append('  ' * ($Depth + 1))
                [void]$Builder.Append($declaration.Key)
                [void]$Builder.Append(': ')
                [void]$Builder.Append($declaration.Value)
                [void]$Builder.AppendLine(';')
            }

            [void]$Builder.Append($indent)
            [void]$Builder.AppendLine('}')
        }
        'AtRule' {
            [void]$Builder.Append($indent)
            [void]$Builder.Append($Node.Header)
            [void]$Builder.AppendLine(' {')

            foreach ($child in $Node.Children) {
                Write-CssNode -Builder $Builder -Node $child -Depth ($Depth + 1)
            }

            [void]$Builder.Append($indent)
            [void]$Builder.AppendLine('}')
        }
    }
}

Add-CssComment $nodes '/* ============================================='
Add-CssComment $nodes '   GROUPED CHAT LAYOUT (Slack-style)'
Add-CssComment $nodes '   ============================================= */'
Add-CssComment $nodes ''
Add-CssComment $nodes '/* Chat Group Layout - default (assistant/other on left) */'
Add-CssRule $nodes '.chat-group' ([ordered]@{
    display        = 'flex'
    gap            = '10px'
    'align-items'  = 'flex-start'
    'margin-bottom' = '14px'
    'margin-left'  = '4px'
    'margin-right' = '16px'
})
Add-CssComment $nodes ''
Add-CssComment $nodes '/* User messages on right */'
Add-CssRule $nodes '.chat-group.user' ([ordered]@{
    'flex-direction' = 'row-reverse'
    'justify-content' = 'flex-start'
})
Add-CssRule $nodes '.chat-group-messages' ([ordered]@{
    display         = 'flex'
    'flex-direction' = 'column'
    gap             = '2px'
    flex            = '1 1 auto'
    'max-width'     = 'min(900px, 68%)'
    'align-items'   = 'flex-start'
})
Add-CssComment $nodes ''
Add-CssComment $nodes '/* User messages align content right */'
Add-CssRule $nodes '.chat-group.user .chat-group-messages' ([ordered]@{
    'align-items' = 'flex-end'
})
Add-CssRule $nodes '.chat-group.user .chat-group-footer' ([ordered]@{
    'justify-content' = 'flex-end'
})
Add-CssComment $nodes ''
Add-CssComment $nodes '/* Footer at bottom of message group (role + time) */'
Add-CssRule $nodes '.chat-group-footer' ([ordered]@{
    display        = 'flex'
    gap            = '8px'
    'align-items'  = 'baseline'
    'margin-top'   = '6px'
})
Add-CssRule $nodes '.chat-sender-name' ([ordered]@{
    'font-weight' = '500'
    'font-size'   = '12px'
    color         = 'var(--muted)'
})
Add-CssRule $nodes '.chat-group-timestamp' ([ordered]@{
    'font-size' = '11px'
    color       = 'var(--muted)'
    opacity     = '0.7'
})
Add-CssComment $nodes ''
Add-CssComment $nodes '/* ── Group footer action buttons (TTS, delete) ── */'
Add-CssRule $nodes '.chat-group-footer button' ([ordered]@{
    background          = 'none'
    border              = 'none'
    cursor              = 'pointer'
    padding             = '4px'
    'min-width'         = '24px'
    'min-height'        = '24px'
    'border-radius'     = 'var(--radius-sm, 4px)'
    color               = 'var(--muted)'
    opacity             = '0'
    'pointer-events'    = 'none'
    transition          = 'opacity 120ms ease-out, color 120ms ease-out, background 120ms ease-out'
    display             = 'inline-flex'
    'align-items'       = 'center'
    'justify-content'   = 'center'
})
Add-CssRule $nodes '.chat-group:hover .chat-group-footer button' ([ordered]@{
    opacity          = '0.6'
    'pointer-events' = 'auto'
})
Add-CssRule $nodes '.chat-group-footer button:hover' ([ordered]@{
    opacity    = '1 !important'
    background = 'var(--bg-hover, rgba(255, 255, 255, 0.08))'
})
Add-CssRule $nodes '.chat-group-footer button svg' ([ordered]@{
    width             = '14px'
    height            = '14px'
    fill              = 'none'
    stroke            = 'currentColor'
    'stroke-width'    = '2'
    'stroke-linecap'  = 'round'
    'stroke-linejoin' = 'round'
})
Add-CssRule $nodes '.chat-tts-btn--active' ([ordered]@{
    opacity          = '1 !important'
    'pointer-events' = 'auto !important'
    color            = 'var(--accent)'
})
Add-CssRule $nodes '.chat-group-delete:hover' ([ordered]@{
    color = 'var(--danger) !important'
})
Add-CssComment $nodes ''
Add-CssComment $nodes '/* Chat divider (e.g., compaction marker) */'
Add-CssRule $nodes '.chat-divider' ([ordered]@{
    display            = 'flex'
    'align-items'      = 'center'
    gap                = '10px'
    margin             = '18px 8px'
    color              = 'var(--muted)'
    'font-size'        = '11px'
    'letter-spacing'   = '0.08em'
    'text-transform'   = 'uppercase'
    'user-select'      = 'none'
})
Add-CssRule $nodes '.chat-divider__line' ([ordered]@{
    flex       = '1 1 0'
    height     = '1px'
    background = 'var(--border)'
    opacity    = '0.9'
})
Add-CssRule $nodes '.chat-divider__label' ([ordered]@{
    padding         = '2px 10px'
    border          = '1px solid var(--border)'
    'border-radius' = 'var(--radius-full)'
    background      = 'rgba(255, 255, 255, 0.02)'
})
Add-CssComment $nodes ''
Add-CssComment $nodes '/* Avatar Styles */'
Add-CssRule $nodes '.chat-avatar' ([ordered]@{
    width             = '36px'
    height            = '36px'
    'border-radius'   = 'var(--radius-md)'
    background        = 'var(--panel-strong)'
    display           = 'grid'
    'place-items'     = 'center'
    'font-weight'     = '600'
    'font-size'       = '13px'
    'flex-shrink'     = '0'
    'align-self'      = 'flex-end'
    'margin-bottom'   = '4px'
    border            = '1px solid var(--border)'
})
Add-CssRule $nodes '.chat-avatar.user' ([ordered]@{
    background     = 'var(--accent-subtle)'
    color          = 'var(--accent)'
    'border-color' = 'color-mix(in srgb, var(--accent) 20%, transparent)'
})
Add-CssRule $nodes '.chat-avatar.assistant' ([ordered]@{
    background = 'var(--secondary)'
    color      = 'var(--muted)'
})
Add-CssRule $nodes '.chat-avatar.other' ([ordered]@{
    background = 'var(--secondary)'
    color      = 'var(--muted)'
})
Add-CssRule $nodes '.chat-avatar.tool' ([ordered]@{
    background = 'var(--secondary)'
    color      = 'var(--muted)'
})
Add-CssComment $nodes ''
Add-CssComment $nodes '/* Image avatar support */'
Add-CssRule $nodes 'img.chat-avatar' ([ordered]@{
    display           = 'block'
    'object-fit'      = 'cover'
    'object-position' = 'center'
})
Add-CssComment $nodes ''
Add-CssComment $nodes '/* Minimal Bubble Design - dynamic width based on content */'
Add-CssRule $nodes '.chat-bubble' ([ordered]@{
    position          = 'relative'
    display           = 'block'
    border            = '1px solid var(--border)'
    background        = 'var(--card)'
    'border-radius'   = 'var(--radius-lg)'
    padding            = '10px 14px'
    'box-shadow'      = 'none'
    transition        = 'background var(--duration-fast) ease-out, border-color var(--duration-fast) ease-out'
    width             = 'auto'
    'max-width'       = '100%'
    'box-sizing'      = 'border-box'
    'word-wrap'       = 'break-word'
})
Add-CssRule $nodes '.chat-bubble.has-copy' ([ordered]@{
    'padding-right' = '70px'
})
Add-CssRule $nodes '.chat-bubble-actions' ([ordered]@{
    position          = 'absolute'
    top               = '6px'
    right             = '8px'
    display           = 'flex'
    gap               = '4px'
    opacity           = '0'
    'pointer-events'  = 'none'
    transition        = 'opacity 120ms ease-out'
})
Add-CssRule $nodes '.chat-bubble:hover .chat-bubble-actions' ([ordered]@{
    opacity          = '1'
    'pointer-events' = 'auto'
})
Add-CssComment $nodes ''
$hoverChildren = [System.Collections.ArrayList]::new()
Add-CssRule $hoverChildren '.chat-bubble-actions' ([ordered]@{
    opacity          = '1'
    'pointer-events' = 'auto'
})
Add-CssAtRule $nodes '@media (hover: none)' $hoverChildren
Add-CssComment $nodes ''
Add-CssRule $nodes '.chat-copy-btn, .chat-expand-btn' ([ordered]@{
    background = 'var(--bg)'
    color      = 'var(--muted)'
})
Add-CssRule $nodes '.chat-copy-btn__icon' ([ordered]@{
    display  = 'inline-flex'
    width    = '14px'
    height   = '14px'
    position = 'relative'
})
Add-CssRule $nodes '.chat-copy-btn__icon svg, .chat-expand-btn__icon svg' ([ordered]@{
    width  = '14px'
    height = '14px'
})
Add-CssRule $nodes '.chat-copy-btn__icon-copy, .chat-copy-btn__icon-check' ([ordered]@{
    position   = 'absolute'
    top        = '0'
    left       = '0'
    transition = 'opacity 150ms ease'
})
Add-CssRule $nodes '.chat-copy-btn__icon-check' ([ordered]@{
    opacity = '0'
})
Add-CssRule $nodes '.chat-copy-btn[data-copied="1"] .chat-copy-btn__icon-copy' ([ordered]@{
    opacity = '0'
})
Add-CssRule $nodes '.chat-copy-btn[data-copied="1"] .chat-copy-btn__icon-check' ([ordered]@{
    opacity = '1'
})
Add-CssRule $nodes '.chat-copy-btn[data-copying="1"]' ([ordered]@{
    opacity          = '0'
    'pointer-events' = 'none'
})
Add-CssRule $nodes '.chat-copy-btn[data-error="1"]' ([ordered]@{
    'border-color' = 'var(--danger-subtle)'
    background    = 'var(--danger-subtle)'
    color         = 'var(--danger)'
})
Add-CssRule $nodes '.chat-copy-btn[data-copied="1"]' ([ordered]@{
    'border-color' = 'var(--ok-subtle)'
    background    = 'var(--ok-subtle)'
    color         = 'var(--ok)'
})
Add-CssRule $nodes '.chat-copy-btn:focus-visible, .chat-expand-btn:focus-visible' ([ordered]@{
    outline        = '2px solid var(--accent)'
    'outline-offset' = '2px'
})
Add-CssRule $nodes '.chat-expand-btn__icon' ([ordered]@{
    display = 'inline-flex'
    width   = '14px'
    height  = '14px'
})
Add-CssComment $nodes ''
Add-CssComment $nodes '/* Light mode: restore borders */'
Add-CssRule $nodes ':root[data-theme-mode="light"] .chat-bubble' ([ordered]@{
    'border-color' = 'var(--border)'
    'box-shadow'   = 'inset 0 1px 0 var(--card-highlight)'
})
Add-CssRule $nodes '.chat-bubble:hover' ([ordered]@{
    background = 'var(--bg-hover)'
})
Add-CssComment $nodes ''
Add-CssComment $nodes '/* User bubbles have different styling */'
Add-CssRule $nodes '.chat-group.user .chat-bubble' ([ordered]@{
    background     = 'var(--accent-subtle)'
    'border-color' = 'transparent'
})
Add-CssRule $nodes ':root[data-theme-mode="light"] .chat-group.user .chat-bubble' ([ordered]@{
    'border-color' = 'color-mix(in srgb, var(--accent) 20%, transparent)'
    background    = 'var(--accent-subtle)'
})
Add-CssRule $nodes '.chat-group.user .chat-bubble:hover' ([ordered]@{
    background = 'color-mix(in srgb, var(--accent) 20%, transparent)'
})
Add-CssComment $nodes ''
Add-CssComment $nodes '/* Streaming animation */'
Add-CssRule $nodes '.chat-bubble.streaming' ([ordered]@{
    animation = 'pulsing-border 1.5s ease-out infinite'
})
Add-CssComment $nodes ''
$borderKeyframes = [System.Collections.ArrayList]::new()
Add-CssRule $borderKeyframes '0%, 100%' ([ordered]@{
    'border-color' = 'var(--border)'
})
Add-CssRule $borderKeyframes '50%' ([ordered]@{
    'border-color' = 'var(--accent)'
})
Add-CssAtRule $nodes '@keyframes pulsing-border' $borderKeyframes
Add-CssComment $nodes ''
Add-CssComment $nodes '/* Fade-in animation for new messages */'
Add-CssRule $nodes '.chat-bubble.fade-in' ([ordered]@{
    animation = 'fade-in 200ms ease-out'
})
Add-CssComment $nodes ''
$fadeKeyframes = [System.Collections.ArrayList]::new()
Add-CssRule $fadeKeyframes 'from' ([ordered]@{
    opacity   = '0'
    transform = 'translateY(4px)'
})
Add-CssRule $fadeKeyframes 'to' ([ordered]@{
    opacity   = '1'
    transform = 'translateY(0)'
})
Add-CssAtRule $nodes '@keyframes fade-in' $fadeKeyframes
Add-CssComment $nodes ''
Add-CssComment $nodes '/* ── Message metadata (tokens, cost, model, context %) ── */'
Add-CssRule $nodes '.msg-meta' ([ordered]@{
    display         = 'inline-flex'
    'align-items'   = 'center'
    gap             = '8px'
    'font-size'     = '11px'
    'line-height'   = '1'
    color           = 'var(--muted)'
    'margin-top'    = '4px'
    'flex-wrap'     = 'wrap'
})
Add-CssRule $nodes '.msg-meta__tokens, .msg-meta__cache, .msg-meta__cost, .msg-meta__ctx, .msg-meta__model' ([ordered]@{
    display         = 'inline-flex'
    'align-items'   = 'center'
    gap             = '2px'
    'white-space'   = 'nowrap'
})
Add-CssRule $nodes '.msg-meta__model' ([ordered]@{
    background      = 'var(--bg-hover, rgba(255, 255, 255, 0.06))'
    padding         = '1px 6px'
    'border-radius' = 'var(--radius-sm, 4px)'
    'font-family'   = 'var(--font-mono, monospace)'
})
Add-CssRule $nodes '.msg-meta__cost' ([ordered]@{
    color = 'var(--ok)'
})
Add-CssRule $nodes '.msg-meta__ctx--warn' ([ordered]@{
    color = 'var(--warn)'
})
Add-CssRule $nodes '.msg-meta__ctx--danger' ([ordered]@{
    color = 'var(--danger)'
})
Add-CssComment $nodes ''
Add-CssComment $nodes '/* ── Delete confirmation popover ── */'
Add-CssRule $nodes '.chat-delete-wrap' ([ordered]@{
    position = 'relative'
    display  = 'inline-flex'
})
Add-CssRule $nodes '.chat-delete-confirm' ([ordered]@{
    position          = 'absolute'
    bottom            = 'calc(100% + 6px)'
    background        = 'var(--card, #1a1a1a)'
    border            = '1px solid var(--border, rgba(255, 255, 255, 0.1))'
    'border-radius'   = 'var(--radius-md, 8px)'
    padding           = '12px'
    'min-width'       = '200px'
    'max-width'       = 'calc(100vw - 48px)'
    'box-shadow'      = '0 8px 24px rgba(0, 0, 0, 0.4)'
    'z-index'         = '100'
    animation         = 'scale-in 0.15s ease-out'
})
Add-CssRule $nodes '.chat-delete-confirm--left' ([ordered]@{
    right = '0'
})
Add-CssRule $nodes '.chat-delete-confirm--right' ([ordered]@{
    left = '0'
})
Add-CssRule $nodes '.chat-delete-confirm__text' ([ordered]@{
    margin          = '0 0 8px'
    'font-size'     = '13px'
    'font-weight'   = '500'
    color           = 'var(--fg, #fff)'
})
Add-CssRule $nodes '.chat-delete-confirm__remember' ([ordered]@{
    display          = 'flex'
    'align-items'    = 'center'
    gap              = '6px'
    'font-size'      = '11px'
    color            = 'var(--muted, #888)'
    'margin-bottom'  = '10px'
    cursor           = 'pointer'
    'user-select'    = 'none'
})
Add-CssRule $nodes '.chat-delete-confirm__check' ([ordered]@{
    width         = '14px'
    height        = '14px'
    'accent-color' = 'var(--accent)'
    cursor        = 'pointer'
})
Add-CssRule $nodes '.chat-delete-confirm__actions' ([ordered]@{
    display           = 'flex'
    gap               = '6px'
    'justify-content' = 'flex-end'
})
Add-CssRule $nodes '.chat-delete-confirm__cancel, .chat-delete-confirm__yes' ([ordered]@{
    border          = 'none'
    'border-radius' = 'var(--radius-sm, 4px)'
    padding         = '4px 12px'
    'font-size'     = '12px'
    'font-weight'   = '500'
    cursor          = 'pointer'
    transition      = 'background 120ms ease-out'
})
Add-CssRule $nodes '.chat-delete-confirm__cancel' ([ordered]@{
    background = 'var(--bg-hover, rgba(255, 255, 255, 0.08))'
    color      = 'var(--muted, #888)'
})
Add-CssRule $nodes '.chat-delete-confirm__cancel:hover' ([ordered]@{
    background = 'rgba(255, 255, 255, 0.12)'
})
Add-CssRule $nodes '.chat-delete-confirm__yes' ([ordered]@{
    background = 'var(--danger)'
    color      = '#fff'
})
Add-CssRule $nodes '.chat-delete-confirm__yes:hover' ([ordered]@{
    background = '#dc2626'
})
Add-CssComment $nodes ''
$mobileChildren = [System.Collections.ArrayList]::new()
Add-CssRule $mobileChildren '.chat-group' ([ordered]@{
    'margin-left'  = '0'
    'margin-right' = '0'
})
Add-CssRule $mobileChildren '.chat-group-messages' ([ordered]@{
    'max-width' = '82%'
})
Add-CssAtRule $nodes '@media (max-width: 768px)' $mobileChildren
Add-CssComment $nodes ''
$smallMobileChildren = [System.Collections.ArrayList]::new()
Add-CssRule $smallMobileChildren '.chat-group-messages' ([ordered]@{
    'max-width' = '100%'
})
Add-CssRule $smallMobileChildren '.chat-avatar, img.chat-avatar' ([ordered]@{
    display = 'none'
})
Add-CssAtRule $nodes '@media (max-width: 400px)' $smallMobileChildren

$builder = [System.Text.StringBuilder]::new()
foreach ($node in $nodes) {
    Write-CssNode -Builder $builder -Node $node -Depth 0
}

[System.IO.File]::WriteAllText(
    $OutputPath,
    $builder.ToString(),
    [System.Text.UTF8Encoding]::new($false)
)
