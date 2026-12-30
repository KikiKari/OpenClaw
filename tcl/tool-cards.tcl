#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "9f0f57a17798ad8c07033c17dac56f648f0c84ac7df5652937d5448015e86187", "source_sha256": "aa01e8327992827e83740a4c05a53f0f110f8e92d07c9e798c59faf79474d45a", "target_language": "tcl"}
# tool-cards.css — portiert nach tcl
# Quelle: css, workspace@local:skills/github-clones/openclaw/ui/src/styles/chat/tool-cards.css
# Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

if {$argc != 1} {
    puts stderr "Usage: [file tail $argv0] output-file"
    exit 2
}

set css ""
set indent 0

proc emitComment {text} {
    global css indent
    append css [string repeat "  " $indent] "/* $text */\n"
}

proc emitRule {selector declarations} {
    global css indent
    set pad [string repeat "  " $indent]
    append css $pad $selector " {\n"
    incr indent
    foreach {property value} $declarations {
        append css [string repeat "  " $indent] $property ": " $value ";\n"
    }
    incr indent -1
    append css $pad "}\n\n"
}

proc startAtRule {text} {
    global css indent
    append css [string repeat "  " $indent] $text " {\n"
    incr indent
}

proc endAtRule {} {
    global css indent
    incr indent -1
    append css [string repeat "  " $indent] "}\n\n"
}

emitComment "Tool Card Styles"
emitRule {.chat-tool-card} {
    border {1px solid color-mix(in srgb, var(--border) 85%, transparent)}
    border-radius {var(--radius-md)}
    padding {12px 14px}
    margin-top {6px}
    background {color-mix(in srgb, var(--card) 88%, var(--secondary) 12%)}
    box-shadow {inset 0 1px 0 color-mix(in srgb, var(--bg) 75%, transparent)}
    transition {
        border-color var(--duration-fast) ease-out,
        background var(--duration-fast) ease-out,
        box-shadow var(--duration-fast) ease-out
    }
    max-height {120px}
    overflow {hidden}
}

emitRule {.chat-tool-card--expanded} {
    max-height {none}
    overflow {visible}
}

emitRule {.chat-tool-card:hover} {
    border-color {color-mix(in srgb, var(--border-strong) 80%, transparent)}
    background {color-mix(in srgb, var(--card) 70%, var(--bg-hover) 30%)}
    box-shadow {inset 0 1px 0 color-mix(in srgb, var(--bg) 85%, transparent)}
}

emitComment "First tool card in a group - no top margin"
emitRule {.chat-tool-card:first-child} {
    margin-top {0}
}

emitRule {.chat-tool-card--clickable} {
    cursor {pointer}
}

emitRule {.chat-tool-card--clickable:focus} {
    outline {2px solid var(--accent)}
    outline-offset {2px}
}

emitComment "Header with title and chevron"
emitRule {.chat-tool-card__header} {
    display {flex}
    justify-content {space-between}
    align-items {flex-start}
    gap {10px}
}

emitRule {.chat-tool-card__actions} {
    display {inline-flex}
    align-items {center}
    gap {6px}
    flex-wrap {wrap}
    justify-content {flex-end}
}

emitRule {.chat-tool-card__title} {
    display {inline-flex}
    align-items {center}
    gap {6px}
    font-weight {600}
    font-size {14px}
    line-height {1.2}
}

emitRule {.chat-tool-card__icon} {
    display {inline-flex}
    align-items {center}
    justify-content {center}
    width {16px}
    height {16px}
    flex-shrink {0}
}

emitRule {.chat-tool-card__icon svg} {
    width {14px}
    height {14px}
    stroke {currentColor}
    fill {none}
    stroke-width {1.5px}
    stroke-linecap {round}
    stroke-linejoin {round}
}

emitComment {"View >" action link}
emitRule {.chat-tool-card__action, .chat-tool-card__action-btn} {
    display {inline-flex}
    align-items {center}
    justify-content {center}
    gap {4px}
    font-size {11px}
    color {var(--muted)}
    opacity {1}
    transition {
        color 150ms ease-out,
        background 150ms ease-out,
        border-color 150ms ease-out
    }
}

emitRule {.chat-tool-card__action-btn} {
    width {28px}
    height {28px}
    padding {0}
    border {1px solid color-mix(in srgb, var(--border) 80%, transparent)}
    border-radius {999px}
    background {color-mix(in srgb, var(--secondary) 55%, transparent)}
    cursor {pointer}
    font {inherit}
}

emitRule {.chat-tool-card__action-icon} {
    display {inline-flex}
    align-items {center}
    justify-content {center}
}

emitRule {.chat-tool-card__action-icon svg} {
    width {11px}
    height {11px}
    stroke {currentColor}
    fill {none}
    stroke-width {1.5px}
    stroke-linecap {round}
    stroke-linejoin {round}
}

emitRule {.chat-tool-card--clickable:hover .chat-tool-card__action, .chat-tool-card__action-btn:hover, .chat-tool-card__action-btn:focus-visible} {
    color {var(--text)}
    background {color-mix(in srgb, var(--bg-hover) 70%, transparent)}
    border-color {color-mix(in srgb, var(--border-strong) 70%, transparent)}
}

emitComment "Status indicator for completed/empty results"
emitRule {.chat-tool-card__status} {
    display {inline-flex}
    align-items {center}
    color {var(--ok)}
}

emitRule {.chat-tool-card__status svg} {
    width {14px}
    height {14px}
    stroke {currentColor}
    fill {none}
    stroke-width {2px}
    stroke-linecap {round}
    stroke-linejoin {round}
}

emitRule {.chat-tool-card__status-text} {
    font-size {11px}
    margin-top {10px}
}

emitRule {.chat-tool-card__detail} {
    font-size {12px}
    color {var(--muted)}
    margin-top {6px}
}

emitComment "Collapsed preview - fixed height with truncation"
emitRule {.chat-tools-inline} {
    display {grid}
    gap {6px}
}

emitRule {.chat-tool-card__block} {
    margin-top {12px}
}

emitRule {.chat-tool-card__preview, .chat-tool-card__raw} {
    margin-top {12px}
}

emitRule {.chat-tool-card__preview} {
    border {1px solid color-mix(in srgb, var(--border) 78%, transparent)}
    border-radius {var(--radius-md)}
    background {color-mix(in srgb, var(--secondary) 78%, transparent)}
    overflow {hidden}
}

emitRule {.chat-tool-card__preview-header} {
    display {flex}
    align-items {center}
    justify-content {space-between}
    gap {10px}
    padding {10px 12px}
    border-bottom {1px solid color-mix(in srgb, var(--border) 72%, transparent)}
    background {color-mix(in srgb, var(--card) 82%, transparent)}
}

emitRule {.chat-tool-card__preview-label} {
    font-size {11px}
    font-weight {600}
    letter-spacing {0.04em}
    text-transform {uppercase}
    color {var(--muted)}
}

emitRule {.chat-tool-card__preview-tabs} {
    display {inline-flex}
    align-items {center}
    gap {4px}
}

emitRule {.chat-tool-card__preview-tab} {
    border {1px solid color-mix(in srgb, var(--border) 76%, transparent)}
    background {color-mix(in srgb, var(--bg) 72%, transparent)}
    color {var(--muted)}
    border-radius {999px}
    padding {4px 10px}
    font {inherit}
    font-size {12px}
    cursor {pointer}
    transition {
        color 150ms ease-out,
        border-color 150ms ease-out,
        background 150ms ease-out
    }
}

emitRule {.chat-tool-card__preview-tab.is-active, .chat-tool-card__preview-tab:hover, .chat-tool-card__preview-tab:focus-visible} {
    color {var(--text)}
    border-color {color-mix(in srgb, var(--border-strong) 80%, transparent)}
    background {color-mix(in srgb, var(--card) 92%, transparent)}
}

emitRule {.chat-tool-card__preview-panel} {
    padding {12px}
}

emitRule {.chat-tool-card__preview-frame} {
    display {block}
    width {100%}
    min-height {420px}
    border {1px solid color-mix(in srgb, var(--border) 68%, transparent)}
    border-radius {var(--radius-md)}
    background {#fff}
}

emitRule {.chat-tool-card__raw-toggle} {
    width {100%}
    display {inline-flex}
    align-items {center}
    justify-content {space-between}
    gap {8px}
    padding {10px 12px}
    border {1px solid color-mix(in srgb, var(--border) 75%, transparent)}
    border-radius {var(--radius-md)}
    background {color-mix(in srgb, var(--secondary) 68%, transparent)}
    color {var(--muted)}
    font {inherit}
    font-size {12px}
    cursor {pointer}
    transition {
        color 150ms ease-out,
        border-color 150ms ease-out,
        background 150ms ease-out
    }
}

emitRule {.chat-tool-card__raw-toggle:hover, .chat-tool-card__raw-toggle:focus-visible} {
    color {var(--text)}
    border-color {color-mix(in srgb, var(--border-strong) 80%, transparent)}
    background {color-mix(in srgb, var(--card) 92%, transparent)}
}

emitRule {.chat-tool-card__raw-toggle[aria-expanded="true"] .chat-tool-card__raw-toggle-icon} {
    transform {rotate(180deg)}
}

emitRule {.chat-tool-card__raw-toggle-icon} {
    display {inline-flex}
    align-items {center}
    justify-content {center}
    transition {transform 150ms ease-out}
}

emitRule {.chat-tool-card__raw-toggle-icon svg} {
    width {14px}
    height {14px}
    stroke {currentColor}
    fill {none}
    stroke-width {1.6px}
    stroke-linecap {round}
    stroke-linejoin {round}
}

emitRule {.chat-tool-card__raw-body} {
    margin-top {8px}
}

emitRule {.chat-tool-card__block-header} {
    display {inline-flex}
    align-items {center}
    gap {6px}
    margin-bottom {6px}
    color {var(--muted)}
}

emitRule {.chat-tool-card__block-icon} {
    display {inline-flex}
    align-items {center}
    justify-content {center}
    width {14px}
    height {14px}
}

emitRule {.chat-tool-card__block-icon svg} {
    width {14px}
    height {14px}
    stroke {currentColor}
    fill {none}
    stroke-width {1.5px}
    stroke-linecap {round}
    stroke-linejoin {round}
}

emitRule {.chat-tool-card__block-label} {
    font-size {11px}
    font-weight {600}
    letter-spacing {0.04em}
    text-transform {uppercase}
    color {inherit}
}

emitRule {.chat-tool-card__block-preview, .chat-tool-card__block-content, .chat-tool-card__block-empty} {
    margin {0}
    padding {11px 12px}
    border-radius {var(--radius-md)}
    border {1px solid color-mix(in srgb, var(--border) 75%, transparent)}
    background {color-mix(in srgb, var(--secondary) 82%, transparent)}
    font-size {11px}
    line-height {1.45}
    white-space {pre-wrap}
    word-break {break-word}
}

emitRule {.chat-tool-card__block-preview, .chat-tool-card__block-empty} {
    color {var(--muted)}
}

emitRule {.chat-tool-card__block-content} {
    color {var(--text)}
    overflow-x {auto}
}

emitRule {.chat-tool-card__block-preview} {
    overflow {hidden}
    max-height {52px}
}

emitRule {.chat-tools-summary} {
    display {flex}
    align-items {center}
    gap {6px}
    padding {8px 12px}
    cursor {pointer}
    font-size {12px}
    font-weight {500}
    color {var(--muted)}
    user-select {none}
    list-style {none}
    transition {
        color 150ms ease,
        background 150ms ease
    }
}

emitRule {.chat-tools-summary::-webkit-details-marker} {
    display {none}
}

emitRule {.chat-tools-summary::before} {
    content {"▸"}
    font-size {10px}
    flex-shrink {0}
    transition {transform 150ms ease}
}

emitRule {.chat-tools-collapse[open] > .chat-tools-summary::before} {
    transform {rotate(90deg)}
}

emitRule {.chat-tools-summary:hover} {
    color {var(--text)}
    background {color-mix(in srgb, var(--bg-hover) 50%, transparent)}
}

emitRule {.chat-tools-summary__icon} {
    display {inline-flex}
    align-items {center}
    width {14px}
    height {14px}
    color {var(--accent)}
    opacity {0.7}
    flex-shrink {0}
}

emitRule {.chat-tools-summary__icon svg} {
    width {14px}
    height {14px}
    stroke {currentColor}
    fill {none}
    stroke-width {1.5px}
    stroke-linecap {round}
    stroke-linejoin {round}
}

emitRule {.chat-tools-summary__count} {
    font-weight {600}
    color {var(--text)}
}

emitRule {.chat-tools-summary__names} {
    color {var(--muted)}
    font-weight {400}
    overflow {hidden}
    text-overflow {ellipsis}
    white-space {nowrap}
}

emitRule {.chat-tools-collapse__body} {
    padding {4px 12px 12px}
    border-top {1px solid color-mix(in srgb, var(--border) 60%, transparent)}
}

emitRule {.chat-tools-collapse__body .chat-tool-card:first-child} {
    margin-top {8px}
}

emitRule {.chat-json-collapse} {
    margin-top {4px}
    border {1px solid color-mix(in srgb, var(--border) 80%, transparent)}
    border-radius {var(--radius-md)}
    background {color-mix(in srgb, var(--secondary) 60%, transparent)}
    overflow {hidden}
}

emitRule {.chat-json-summary} {
    display {flex}
    align-items {center}
    gap {6px}
    padding {6px 10px}
    cursor {pointer}
    font-size {12px}
    color {var(--muted)}
    user-select {none}
    list-style {none}
    transition {
        color 150ms ease,
        background 150ms ease
    }
}

emitRule {.chat-json-summary::-webkit-details-marker} {
    display {none}
}

emitRule {.chat-json-summary::before} {
    content {"▸"}
    font-size {10px}
    flex-shrink {0}
    transition {transform 150ms ease}
}

emitRule {.chat-json-collapse[open] > .chat-json-summary::before} {
    transform {rotate(90deg)}
}

emitRule {.chat-json-summary:hover} {
    color {var(--text)}
    background {color-mix(in srgb, var(--bg-hover) 50%, transparent)}
}

emitRule {.chat-json-badge} {
    display {inline-flex}
    align-items {center}
    padding {1px 5px}
    border-radius {var(--radius-sm)}
    background {color-mix(in srgb, var(--accent) 15%, transparent)}
    color {var(--accent)}
    font-size {10px}
    font-weight {600}
    text-transform {uppercase}
    letter-spacing {0.04em}
    line-height {1.4}
    flex-shrink {0}
}

emitRule {.chat-json-label} {
    font-family {var(--mono)}
    font-size {11px}
    overflow {hidden}
    text-overflow {ellipsis}
    white-space {nowrap}
}

emitRule {.chat-json-content} {
    margin {0}
    padding {10px 12px}
    border-top {1px solid color-mix(in srgb, var(--border) 60%, transparent)}
    font-family {var(--mono)}
    font-size {12px}
    line-height {1.5}
    color {var(--text)}
    overflow-x {auto}
    max-height {400px}
    overflow-y {auto}
}

emitRule {.chat-json-content code} {
    font-family {inherit}
    font-size {inherit}
}

emitRule {.chat-tool-msg-collapse} {
    margin-top {2px}
}

emitRule {.chat-tool-msg-summary} {
    display {flex}
    align-items {center}
    gap {6px}
    padding {6px 10px}
    cursor {pointer}
    font-size {12px}
    color {var(--muted)}
    user-select {none}
    list-style {none}
    border {1px solid color-mix(in srgb, var(--border) 75%, transparent)}
    border-radius {var(--radius-md)}
    background {color-mix(in srgb, var(--bg-hover) 35%, transparent)}
    width {100%}
    text-align {left}
    appearance {none}
    -webkit-appearance {none}
    font {inherit}
    transition {
        color 150ms ease,
        background 150ms ease,
        border-color 150ms ease
    }
}

emitRule {.chat-tool-msg-summary[type="button"]} {
    background {color-mix(in srgb, var(--bg-hover) 35%, transparent)}
}

emitRule {.chat-tool-msg-summary::-webkit-details-marker} {
    display {none}
}

emitRule {.chat-tool-msg-summary::before} {
    content {"▸"}
    font-size {10px}
    flex-shrink {0}
    transition {transform 150ms ease}
}

emitRule {.chat-tool-msg-collapse--static > .chat-tool-msg-summary::before} {
    display {none}
}

emitRule {.chat-tool-msg-collapse--manual.is-open > .chat-tool-msg-summary::before, .chat-tool-msg-summary[aria-expanded="true"]::before} {
    transform {rotate(90deg)}
}

emitRule {.chat-tool-msg-collapse[open] > .chat-tool-msg-summary::before} {
    transform {rotate(90deg)}
}

emitRule {.chat-tool-msg-summary:hover} {
    color {var(--text)}
    background {color-mix(in srgb, var(--bg-hover) 60%, transparent)}
    border-color {color-mix(in srgb, var(--border-strong) 70%, transparent)}
}

emitRule {.chat-tool-msg-summary__icon} {
    display {inline-flex}
    align-items {center}
    justify-content {center}
    width {14px}
    height {14px}
    color {var(--accent)}
    opacity {0.75}
    flex-shrink {0}
}

emitRule {.chat-tool-msg-summary__icon svg} {
    width {14px}
    height {14px}
    stroke {currentColor}
    fill {none}
    stroke-width {1.5px}
    stroke-linecap {round}
    stroke-linejoin {round}
}

emitRule {.chat-tool-msg-summary__label} {
    font-weight {600}
    color {var(--text)}
    flex-shrink {0}
}

emitRule {.chat-tool-msg-summary__names} {
    font-family {var(--mono)}
    font-size {11px}
    opacity {0.85}
    flex {1 1 0}
    overflow {hidden}
    text-overflow {ellipsis}
    white-space {nowrap}
    min-width {0}
}

emitRule {.chat-tool-msg-summary__preview} {
    font-family {var(--mono)}
    font-size {11px}
    opacity {0.85}
    flex {1 1 0}
    overflow {hidden}
    text-overflow {ellipsis}
    white-space {nowrap}
    min-width {0}
}

emitRule {.chat-tool-msg-summary__spacer} {
    flex {1 1 auto}
}

emitRule {.chat-tool-msg-summary__btn} {
    width {24px}
    height {24px}
    padding {0}
    border {1px solid color-mix(in srgb, var(--border) 70%, transparent)}
    border-radius {999px}
    background {color-mix(in srgb, var(--secondary) 55%, transparent)}
    color {var(--muted)}
    display {inline-flex}
    align-items {center}
    justify-content {center}
    cursor {pointer}
    flex-shrink {0}
}

emitRule {.chat-tool-msg-summary__btn:hover, .chat-tool-msg-summary__btn:focus-visible} {
    color {var(--text)}
    background {color-mix(in srgb, var(--bg-hover) 70%, transparent)}
    border-color {color-mix(in srgb, var(--border-strong) 70%, transparent)}
}

emitRule {.chat-tool-msg-summary__btn svg} {
    width {11px}
    height {11px}
    stroke {currentColor}
    fill {none}
    stroke-width {1.5px}
    stroke-linecap {round}
    stroke-linejoin {round}
}

emitRule {.chat-tool-msg-body} {
    padding-top {8px}
}

emitComment "Reading Indicator"
emitRule {.chat-reading-indicator} {
    background {transparent}
    border {1px solid var(--border)}
    padding {12px}
    display {inline-flex}
}

emitRule {.chat-reading-indicator__dots} {
    display {flex}
    gap {6px}
    align-items {center}
}

emitRule {.chat-reading-indicator__dots span} {
    width {6px}
    height {6px}
    border-radius {50%}
    background {var(--muted)}
    animation {reading-pulse 1.4s ease-in-out infinite}
}

emitRule {.chat-reading-indicator__dots span:nth-child(1)} {
    animation-delay {0s}
}

emitRule {.chat-reading-indicator__dots span:nth-child(2)} {
    animation-delay {0.2s}
}

emitRule {.chat-reading-indicator__dots span:nth-child(3)} {
    animation-delay {0.4s}
}

startAtRule {@keyframes reading-pulse}
emitRule {0%, 60%, 100%} {
    opacity {0.3}
    transform {scale(0.8)}
}
emitRule {30%} {
    opacity {1}
    transform {scale(1)}
}
endAtRule

startAtRule {@media (max-width: 768px)}
emitRule {.chat-tool-card} {
    padding {8px 10px}
    max-height {100px}
}
emitRule {.chat-tool-card__title} {
    font-size {12px}
}
emitRule {.chat-tool-card__preview} {
    padding {6px 8px}
    margin-top {6px}
    font-size {10px}
    max-height {36px}
}
emitRule {.chat-tool-card__detail} {
    font-size {11px}
}
emitRule {.chat-tools-summary} {
    padding {6px 10px}
}
emitRule {.chat-tools-collapse__body} {
    padding {4px 10px 10px}
}
emitRule {.chat-json-content} {
    padding {8px 10px}
    font-size {11px}
    max-height {300px}
}
endAtRule

startAtRule {@media (max-width: 480px)}
emitRule {.chat-tool-card} {
    padding {6px 8px}
    max-height {80px}
}
emitRule {.chat-tool-card__preview} {
    padding {4px 6px}
    max-height {28px}
}
emitRule {.chat-json-content} {
    max-height {200px}
}
endAtRule

set outputPath [lindex $argv 0]
if {[catch {
    set channel [open $outputPath w]
    fconfigure $channel -encoding utf-8 -translation lf
    puts -nonewline $channel $css
    close $channel
} errorMessage]} {
    if {[info exists channel]} {
        catch {close $channel}
    }
    puts stderr $errorMessage
    exit 1
}
