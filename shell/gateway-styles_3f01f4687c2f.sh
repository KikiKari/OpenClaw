#!/usr/bin/env bash
# abstraction-provenance: {"artifact_sha256": "ff73ee569c739e3adc7b58290c7025384443f53bb9c3fb3d4c9822308025037f", "source_sha256": "47d390b58fc734629c213c66e58cb7f0c68bbd896bac294215d12289e5e21c07", "target_language": "shell"}
# gateway-styles.css — portiert nach shell
# Quelle: css, OpenClaw@main:examples/gateway-styles.css
# Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# Erzeugt gateway-styles.css (OpenClaw Gateway Dashboard) aus strukturierten
# Design-Token und Regeldefinitionen und schreibt das Ergebnis in eine Datei.

if [[ $# -ne 1 ]]; then
  printf 'Aufruf: %s <ausgabedatei>\n' "${0##*/}" >&2
  exit 1
fi

out=$1

# --- Bausteine -------------------------------------------------------------

# Regel mit mehreren Deklarationen, je Zeile eingerueckt.
rule() {
  local selector=$1
  shift
  printf '%s {\n' "$selector"
  local decl
  for decl in "$@"; do
    printf '  %s;\n' "$decl"
  done
  printf '}\n'
}

# Einzeilige Regel (kompakte Schreibweise wie im Original).
rule_inline() {
  local selector=$1
  shift
  printf '%s { %s }\n' "$selector" "$*"
}

# --- Design-Token ----------------------------------------------------------

declare -A tokens=(
  [bg]='#0d1117'
  [surface]='#161b22'
  [border]='#30363d'
  [text]='#e6edf3'
  [muted]='#8b949e'
  [green]='#3fb950'
  [yellow]='#d29922'
  [red]='#f85149'
  [accent]='#58a6ff'
)
token_order=(bg surface border text muted green yellow red accent)

# Zustaende der Status-Badges: Hintergrundfarbe und Tokenname der Schriftfarbe.
badge_states=(ok warn error)
declare -A badge_bg=( [ok]='#1a3a2a' [warn]='#3a2e0a' [error]='#3a1010' )
declare -A badge_fg=( [ok]='green' [warn]='yellow' [error]='red' )

# --- Dokument erzeugen -----------------------------------------------------

{
  printf '/* OpenClaw Gateway Dashboard */\n\n'

  # Reset fuer alle Elemente und Pseudo-Elemente
  rule_inline '*, *::before, *::after' \
    'box-sizing: border-box;' 'margin: 0;' 'padding: 0;'
  printf '\n'

  # Farbvariablen
  printf ':root {\n'
  for name in "${token_order[@]}"; do
    printf '  %-12s%s;\n' "--$name:" "${tokens[$name]}"
  done
  printf '}\n\n'

  # Grundlayout
  rule 'body' \
    'background: var(--bg)' \
    'color: var(--text)' \
    'font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif' \
    'min-height: 100vh'
  printf '\n'

  rule 'header' \
    'display: flex' \
    'align-items: center' \
    'gap: 1rem' \
    'padding: 1.25rem 2rem' \
    'border-bottom: 1px solid var(--border)' \
    'background: var(--surface)'
  printf '\n'

  rule_inline 'header h1' 'font-size: 1.25rem;' 'color: var(--accent);'
  printf '\n'

  # Status-Badges
  rule '.badge' \
    'padding: .25rem .75rem' \
    'border-radius: 999px' \
    'font-size: .75rem' \
    'font-weight: 600' \
    'background: var(--border)' \
    'color: var(--muted)'
  for state in "${badge_states[@]}"; do
    printf '%-13s{ background: %s; color: var(--%s); }\n' \
      ".badge.$state" "${badge_bg[$state]}" "${badge_fg[$state]}"
  done
  printf '\n'

  # Hauptbereich
  rule 'main' 'padding: 2rem' 'max-width: 960px' 'margin: 0 auto'
  printf '\n'

  # Kartenraster
  rule '.grid' \
    'display: grid' \
    'grid-template-columns: repeat(auto-fit, minmax(260px, 1fr))' \
    'gap: 1rem' \
    'margin-bottom: 2rem'
  printf '\n'

  rule '.card' \
    'background: var(--surface)' \
    'border: 1px solid var(--border)' \
    'border-radius: 8px' \
    'padding: 1.25rem' \
    'position: relative'
  printf '\n'

  rule_inline '.card h2' 'font-size: 1rem;' 'margin-bottom: .25rem;'
  rule_inline '.card .endpoint' 'font-size: .8rem;' 'color: var(--muted);'
  printf '\n'

  # Statuspunkt auf der Karte
  rule '.status-dot' \
    'position: absolute' \
    'top: 1.25rem' \
    'right: 1.25rem' \
    'width: 10px' \
    'height: 10px' \
    'border-radius: 50%' \
    'background: var(--border)'
  rule_inline '.status-dot.green' 'background: var(--green);' 'box-shadow: 0 0 6px var(--green);'
  rule_inline '.status-dot.red' 'background: var(--red);' 'box-shadow: 0 0 6px var(--red);'
  printf '\n'

  # Metriken
  rule_inline '.metrics h2' 'font-size: 1rem;' 'margin-bottom: 1rem;'
  printf '\n'

  # Tabelle
  rule 'table' 'width: 100%' 'border-collapse: collapse' 'font-size: .875rem'
  rule 'th, td' \
    'padding: .625rem 1rem' \
    'text-align: left' \
    'border-bottom: 1px solid var(--border)'
  rule_inline 'th' 'color: var(--muted);' 'font-weight: 500;'
  rule_inline 'tr:last-child td' 'border-bottom: none;'
} > "$out"
