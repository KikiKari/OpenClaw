#!/usr/bin/env bash
# abstraction-provenance: {"artifact_sha256": "a02b615b6161bb3ae6cdc9c0ee926cebd07f5ca750a10041020e1c6af6b35235", "source_sha256": "08fdd65a33a6ec90261b4ce48be82ca8338400da1b321dfc70a57bedabfa45aa", "target_language": "shell"}
# App.css — portiert nach shell
# Quelle: css, OpenClaw@main:src/App.css
# Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# Erzeugt das Stylesheet der Anwendung und schreibt es in die angegebene Datei.
# Aufruf: ./generate-app-css.sh <ausgabedatei>

if [[ $# -ne 1 ]]; then
  printf 'Aufruf: %s <ausgabedatei>\n' "${0##*/}" >&2
  exit 1
fi

output=$1
stylesheet=''

# Haengt eine Regel an den Puffer an.
# $1 = Selektor (darf mehrzeilig sein), danach die Deklarationen.
# Mehrzeilige Deklarationen werden um zwei Leerzeichen eingerueckt.
add_rule() {
  local selector=$1
  shift
  local decl line
  stylesheet+="${selector} {"$'\n'
  for decl in "$@"; do
    while IFS= read -r line; do
      stylesheet+="  ${line}"$'\n'
    done <<< "${decl}"
  done
  stylesheet+='}'$'\n'$'\n'
}

add_rule ':root' \
  'color-scheme: dark;' \
  'font-family: Inter, ui-sans-serif, system-ui, -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif;' \
  'background: #0b1020;' \
  'color: #eef2ff;'

add_rule '*' \
  'box-sizing: border-box;'

add_rule 'body' \
  'margin: 0;' \
  'min-width: 320px;' \
  'min-height: 100vh;' \
  $'background:\n  radial-gradient(circle at 20% 20%, rgba(56, 189, 248, 0.22), transparent 30rem),\n  radial-gradient(circle at 80% 10%, rgba(168, 85, 247, 0.2), transparent 28rem),\n  linear-gradient(135deg, #050816 0%, #111827 55%, #172033 100%);'

add_rule '.page-shell' \
  'min-height: 100vh;' \
  'display: grid;' \
  'place-items: center;' \
  'padding: 2rem;'

add_rule '.hero-card' \
  'width: min(100%, 56rem);' \
  'padding: clamp(2rem, 6vw, 4.5rem);' \
  'border: 1px solid rgba(148, 163, 184, 0.28);' \
  'border-radius: 2rem;' \
  'background: rgba(15, 23, 42, 0.72);' \
  'box-shadow: 0 2rem 6rem rgba(0, 0, 0, 0.35);' \
  'backdrop-filter: blur(18px);'

add_rule '.eyebrow' \
  'margin: 0 0 1rem;' \
  'color: #67e8f9;' \
  'font-size: 0.8rem;' \
  'font-weight: 700;' \
  'letter-spacing: 0.18em;' \
  'text-transform: uppercase;'

add_rule 'h1' \
  'margin: 0;' \
  'max-width: 12ch;' \
  'font-size: clamp(2.75rem, 8vw, 6rem);' \
  'line-height: 0.95;' \
  'letter-spacing: -0.06em;'

add_rule '.lead' \
  'margin: 1.5rem 0 0;' \
  'max-width: 42rem;' \
  'color: #cbd5e1;' \
  'font-size: clamp(1.05rem, 2vw, 1.35rem);' \
  'line-height: 1.65;'

add_rule '.link-grid' \
  'display: grid;' \
  'gap: 0.85rem;' \
  'margin-top: 2rem;'

add_rule '.link-grid a' \
  'display: flex;' \
  'align-items: center;' \
  'justify-content: space-between;' \
  'gap: 1rem;' \
  'padding: 1rem 1.15rem;' \
  'border: 1px solid rgba(148, 163, 184, 0.25);' \
  'border-radius: 1rem;' \
  'color: #f8fafc;' \
  'text-decoration: none;' \
  'background: rgba(255, 255, 255, 0.06);'

add_rule $'.link-grid a:hover,\n.link-grid a:focus-visible' \
  'border-color: rgba(103, 232, 249, 0.75);' \
  'outline: none;' \
  'background: rgba(103, 232, 249, 0.12);'

# Die abschliessende Leerzeile entfernen, damit die Datei mit "}" endet.
stylesheet=${stylesheet%$'\n'$'\n'}
stylesheet+=$'\n'

printf '%s' "${stylesheet}" > "${output}"
