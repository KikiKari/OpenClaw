#!/usr/bin/env bash
# abstraction-provenance: {"artifact_sha256": "28c17853ba76a16f119ccf3e8ae0da08d73c2e710c8f133e46277b78d1987f39", "source_sha256": "1a6f547024d44aa1c6ef7cfac921644043b72e7b828735a3abcdb0a2832faa79", "target_language": "shell"}
# text.css — portiert nach shell
# Quelle: css, workspace@local:skills/github-clones/openclaw/ui/src/styles/chat/text.css
# Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

if [[ $# -ne 1 ]]; then
  printf 'Usage: %s OUTPUT_FILE\n' "$0" >&2
  exit 2
fi

exec >"$1"

emit_comment() {
  printf '%s\n' "$1"
}

emit_rule() {
  local indent="$1"
  local selector="$2"
  shift 2

  local pad
  printf -v pad '%*s' "$indent" ''

  printf '%s%s {\n' "$pad" "$selector"
  local declaration
  for declaration in "$@"; do
    printf '%s  %s\n' "$pad" "$declaration"
  done
  printf '%s}\n\n' "$pad"
}

emit_comment '/* =============================================
   CHAT TEXT STYLING
   ============================================= */'

emit_rule 0 '.chat-thinking' \
  'margin-bottom: 10px;' \
  'padding: 10px 12px;' \
  'border-radius: var(--radius-md);' \
  'border: 1px dashed rgba(255, 255, 255, 0.18);' \
  'background: rgba(255, 255, 255, 0.04);' \
  'color: var(--muted);' \
  'font-size: 12px;' \
  'line-height: 1.4;'

emit_rule 0 ':root[data-theme-mode="light"] .chat-thinking' \
  'border-color: rgba(16, 24, 40, 0.25);' \
  'background: rgba(16, 24, 40, 0.04);'

emit_rule 0 '.chat-text' \
  'font-size: 14px;' \
  'line-height: 1.5;' \
  'word-wrap: break-word;' \
  'overflow-wrap: break-word;'

emit_rule 0 '.chat-text :where(p, ul, ol, pre, blockquote, table)' \
  'margin: 0;'

emit_rule 0 '.chat-text :where(p + p, p + ul, p + ol, p + pre, p + blockquote)' \
  'margin-top: 0.75em;'

emit_rule 0 '.chat-text :where(ul, ol)' \
  'padding-left: 1.5em;'

emit_rule 0 '.chat-text :where(li + li)' \
  'margin-top: 0.25em;'

emit_rule 0 '.chat-text :where(a)' \
  'color: var(--accent);' \
  'text-decoration: underline;' \
  'text-underline-offset: 2px;'

emit_rule 0 '.chat-text :where(a:hover)' \
  'opacity: 0.8;'

emit_rule 0 '.chat-text :where(code)' \
  'font-family: var(--mono);' \
  'font-size: 0.9em;'

emit_rule 0 '.chat-text :where(.markdown-inline-image)' \
  'display: block;' \
  'max-width: min(100%, 420px);' \
  'max-height: 320px;' \
  'width: auto;' \
  'height: auto;' \
  'margin-top: 0.75em;' \
  'border: 1px solid var(--border);' \
  'border-radius: var(--radius-md);' \
  'background: color-mix(in srgb, var(--secondary) 70%, transparent);' \
  'object-fit: contain;'

emit_rule 0 '.chat-text :where(:not(pre) > code)' \
  'background: rgba(0, 0, 0, 0.15);' \
  'padding: 0.15em 0.4em;' \
  'border-radius: var(--radius-sm);' \
  'overflow-wrap: normal;' \
  'word-break: keep-all;'

emit_rule 0 '.chat-text :where(pre)' \
  'background: rgba(0, 0, 0, 0.15);' \
  'border-radius: var(--radius-sm);' \
  'padding: 10px 12px;' \
  'overflow-x: auto;'

emit_rule 0 '.chat-text :where(pre code)' \
  'background: none;' \
  'padding: 0;'

emit_rule 0 '.chat-text :where(blockquote)' \
  'border-left: 3px solid var(--border-strong);' \
  'padding-left: 12px;' \
  'margin-left: 0;' \
  'color: var(--muted);' \
  'background: rgba(255, 255, 255, 0.02);' \
  'padding: 8px 12px;' \
  'border-radius: 0 var(--radius-sm) var(--radius-sm) 0;'

emit_rule 0 '.chat-text :where(blockquote blockquote)' \
  'margin-top: 8px;' \
  'border-left-color: var(--border-hover);' \
  'background: rgba(255, 255, 255, 0.03);'

emit_rule 0 '.chat-text :where(blockquote blockquote blockquote)' \
  'border-left-color: var(--muted-strong);' \
  'background: rgba(255, 255, 255, 0.04);'

emit_rule 0 ':root[data-theme-mode="light"] .chat-text :where(blockquote)' \
  'background: rgba(0, 0, 0, 0.03);'

emit_rule 0 ':root[data-theme-mode="light"] .chat-text :where(blockquote blockquote)' \
  'background: rgba(0, 0, 0, 0.05);'

emit_rule 0 ':root[data-theme-mode="light"] .chat-text :where(blockquote blockquote blockquote)' \
  'background: rgba(0, 0, 0, 0.04);'

emit_rule 0 ':root[data-theme-mode="light"] .chat-text :where(:not(pre) > code)' \
  'background: rgba(0, 0, 0, 0.08);' \
  'border: 1px solid rgba(0, 0, 0, 0.1);'

emit_rule 0 ':root[data-theme-mode="light"] .chat-text :where(pre)' \
  'background: rgba(0, 0, 0, 0.05);' \
  'border: 1px solid rgba(0, 0, 0, 0.1);'

emit_rule 0 '.chat-text :where(hr)' \
  'border: none;' \
  'border-top: 1px solid var(--border);' \
  'margin: 1em 0;'

emit_comment '/* =============================================
   RTL (Right-to-Left) SUPPORT
   ============================================= */'

emit_rule 0 '.chat-text[dir="rtl"]' \
  'text-align: right;'

emit_rule 0 '.chat-text[dir="rtl"] :where(ul, ol)' \
  'padding-left: 0;' \
  'padding-right: 1.5em;'

emit_rule 0 '.chat-text[dir="rtl"] :where(blockquote)' \
  'border-left: none;' \
  'border-right: 3px solid var(--border);' \
  'padding-left: 0;' \
  'padding-right: 1em;'

printf '@media (max-width: 640px) {\n'

emit_rule 2 '.chat-text :where(pre)' \
  'padding: 8px 10px;' \
  'font-size: 12px;' \
  'border-radius: var(--radius-sm);'

emit_rule 2 '.chat-text :where(.markdown-inline-image)' \
  'max-width: 100%;' \
  'max-height: 240px;'

emit_rule 2 '.chat-text :where(blockquote)' \
  'padding: 6px 10px;'

printf '}\n'
