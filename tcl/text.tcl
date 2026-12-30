#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "4b6f1b18d5d15ad85412da9e1327e36c6535e32758d40c3144fb1ce23bba1b6b", "source_sha256": "1a6f547024d44aa1c6ef7cfac921644043b72e7b828735a3abcdb0a2832faa79", "target_language": "tcl"}
# text.css — portiert nach tcl
# Quelle: css, workspace@local:skills/github-clones/openclaw/ui/src/styles/chat/text.css
# Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

proc makeRule {selector declarations {indent ""}} {
    set result "${indent}${selector} {\n"
    foreach declaration $declarations {
        lassign $declaration property value
        append result "${indent}  ${property}: ${value};\n"
    }
    append result "${indent}}\n"
    return $result
}

if {$argc != 1} {
    puts stderr "Usage: [file tail $argv0] output.css"
    exit 1
}

set css ""

append css "/* =============================================\n"
append css "   CHAT TEXT STYLING\n"
append css "   ============================================= */\n\n"

append css [makeRule {.chat-thinking} {
    {margin-bottom 10px}
    {padding {10px 12px}}
    {border-radius var(--radius-md)}
    {border {1px dashed rgba(255, 255, 255, 0.18)}}
    {background {rgba(255, 255, 255, 0.04)}}
    {color var(--muted)}
    {font-size 12px}
    {line-height 1.4}
}]
append css "\n"

append css [makeRule {:root[data-theme-mode="light"] .chat-thinking} {
    {border-color {rgba(16, 24, 40, 0.25)}}
    {background {rgba(16, 24, 40, 0.04)}}
}]
append css "\n"

append css [makeRule {.chat-text} {
    {font-size 14px}
    {line-height 1.5}
    {word-wrap break-word}
    {overflow-wrap break-word}
}]
append css "\n"

append css [makeRule {.chat-text :where(p, ul, ol, pre, blockquote, table)} {
    {margin 0}
}]
append css "\n"

append css [makeRule {.chat-text :where(p + p, p + ul, p + ol, p + pre, p + blockquote)} {
    {margin-top 0.75em}
}]
append css "\n"

append css [makeRule {.chat-text :where(ul, ol)} {
    {padding-left 1.5em}
}]
append css "\n"

append css [makeRule {.chat-text :where(li + li)} {
    {margin-top 0.25em}
}]
append css "\n"

append css [makeRule {.chat-text :where(a)} {
    {color var(--accent)}
    {text-decoration underline}
    {text-underline-offset 2px}
}]
append css "\n"

append css [makeRule {.chat-text :where(a:hover)} {
    {opacity 0.8}
}]
append css "\n"

append css [makeRule {.chat-text :where(code)} {
    {font-family var(--mono)}
    {font-size 0.9em}
}]
append css "\n"

append css [makeRule {.chat-text :where(.markdown-inline-image)} {
    {display block}
    {max-width {min(100%, 420px)}}
    {max-height 320px}
    {width auto}
    {height auto}
    {margin-top 0.75em}
    {border {1px solid var(--border)}}
    {border-radius var(--radius-md)}
    {background {color-mix(in srgb, var(--secondary) 70%, transparent)}}
    {object-fit contain}
}]
append css "\n"

append css [makeRule {.chat-text :where(:not(pre) > code)} {
    {background {rgba(0, 0, 0, 0.15)}}
    {padding {0.15em 0.4em}}
    {border-radius var(--radius-sm)}
    {overflow-wrap normal}
    {word-break keep-all}
}]
append css "\n"

append css [makeRule {.chat-text :where(pre)} {
    {background {rgba(0, 0, 0, 0.15)}}
    {border-radius var(--radius-sm)}
    {padding {10px 12px}}
    {overflow-x auto}
}]
append css "\n"

append css [makeRule {.chat-text :where(pre code)} {
    {background none}
    {padding 0}
}]
append css "\n"

append css [makeRule {.chat-text :where(blockquote)} {
    {border-left {3px solid var(--border-strong)}}
    {padding-left 12px}
    {margin-left 0}
    {color var(--muted)}
    {background {rgba(255, 255, 255, 0.02)}}
    {padding {8px 12px}}
    {border-radius {0 var(--radius-sm) var(--radius-sm) 0}}
}]
append css "\n"

append css [makeRule {.chat-text :where(blockquote blockquote)} {
    {margin-top 8px}
    {border-left-color var(--border-hover)}
    {background {rgba(255, 255, 255, 0.03)}}
}]
append css "\n"

append css [makeRule {.chat-text :where(blockquote blockquote blockquote)} {
    {border-left-color var(--muted-strong)}
    {background {rgba(255, 255, 255, 0.04)}}
}]
append css "\n"

append css [makeRule {:root[data-theme-mode="light"] .chat-text :where(blockquote)} {
    {background {rgba(0, 0, 0, 0.03)}}
}]
append css "\n"

append css [makeRule {:root[data-theme-mode="light"] .chat-text :where(blockquote blockquote)} {
    {background {rgba(0, 0, 0, 0.05)}}
}]
append css "\n"

append css [makeRule {:root[data-theme-mode="light"] .chat-text :where(blockquote blockquote blockquote)} {
    {background {rgba(0, 0, 0, 0.04)}}
}]
append css "\n"

append css [makeRule {:root[data-theme-mode="light"] .chat-text :where(:not(pre) > code)} {
    {background {rgba(0, 0, 0, 0.08)}}
    {border {1px solid rgba(0, 0, 0, 0.1)}}
}]
append css "\n"

append css [makeRule {:root[data-theme-mode="light"] .chat-text :where(pre)} {
    {background {rgba(0, 0, 0, 0.05)}}
    {border {1px solid rgba(0, 0, 0, 0.1)}}
}]
append css "\n"

append css [makeRule {.chat-text :where(hr)} {
    {border none}
    {border-top {1px solid var(--border)}}
    {margin {1em 0}}
}]
append css "\n"

append css "/* =============================================\n"
append css "   RTL (Right-to-Left) SUPPORT\n"
append css "   ============================================= */\n\n"

append css [makeRule {.chat-text[dir="rtl"]} {
    {text-align right}
}]
append css "\n"

append css [makeRule {.chat-text[dir="rtl"] :where(ul, ol)} {
    {padding-left 0}
    {padding-right 1.5em}
}]
append css "\n"

append css [makeRule {.chat-text[dir="rtl"] :where(blockquote)} {
    {border-left none}
    {border-right {3px solid var(--border)}}
    {padding-left 0}
    {padding-right 1em}
}]
append css "\n"

append css "@media (max-width: 640px) {\n"
append css [makeRule {.chat-text :where(pre)} {
    {padding {8px 10px}}
    {font-size 12px}
    {border-radius var(--radius-sm)}
} "  "]
append css "\n"
append css [makeRule {.chat-text :where(.markdown-inline-image)} {
    {max-width 100%}
    {max-height 240px}
} "  "]
append css "\n"
append css [makeRule {.chat-text :where(blockquote)} {
    {padding {6px 10px}}
} "  "]
append css "}\n"

set outputPath [lindex $argv 0]
set channel [open $outputPath w]
fconfigure $channel -encoding utf-8 -translation lf
puts -nonewline $channel $css
close $channel
