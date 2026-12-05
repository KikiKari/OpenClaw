#!/usr/bin/env bash
# abstraction-provenance: {"artifact_sha256": "a66eb831dd774690b7f73c7cf20ce46f8d40bd1b28260b8c6418a4c1ed5627a8", "source_sha256": "daf22c296c801d3d533083361cc59fbdc22e5bfe528aa4bad1973b54cc5448a4", "target_language": "shell"}
# index.css — portiert nach shell
# Quelle: css, OpenClaw@main:src/index.css
# Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# Erzeugt das Stylesheet (index.css) aus einer strukturierten Beschreibung
# und schreibt es in die als Parameter uebergebene Datei.

if (( $# != 1 )); then
  printf 'Aufruf: %s <ausgabedatei>\n' "${0##*/}" >&2
  exit 1
fi

readonly OUT=$1

# --- Beschreibung des Stylesheets ---------------------------------------
# Reihenfolge der Regeln und ihre Selektoren.

declare -a RULE_ORDER=(BODY CODE)
declare -A RULE_SELECTOR=(
  [BODY]='body'
  [CODE]='code'
)

# Deklarationen je Regel im Format "eigenschaft|wert".
# Mehrzeilige Werte enthalten echte Zeilenumbrueche; die Folgezeilen
# werden beim Ausgeben eingerueckt.

declare -a DECLS_BODY=(
  'margin|0'
  "font-family|-apple-system, BlinkMacSystemFont, 'Segoe UI', 'Roboto', 'Oxygen',
'Ubuntu', 'Cantarell', 'Fira Sans', 'Droid Sans', 'Helvetica Neue',
sans-serif"
  '-webkit-font-smoothing|antialiased'
  '-moz-osx-font-smoothing|grayscale'
)

declare -a DECLS_CODE=(
  "font-family|source-code-pro, Menlo, Monaco, Consolas, 'Courier New',
monospace"
)

# --- Ausgabe ------------------------------------------------------------

render_rule() {
  local name=$1
  local -n decls="DECLS_${name}"
  local selector=${RULE_SELECTOR[$name]}
  local decl prop value
  local -a lines
  local i last

  printf '%s {\n' "$selector"
  for decl in "${decls[@]}"; do
    prop=${decl%%|*}
    value=${decl#*|}
    mapfile -t lines <<< "$value"
    last=$(( ${#lines[@]} - 1 ))
    lines[$last]+=';'
    printf '  %s: %s\n' "$prop" "${lines[0]}"
    for (( i = 1; i <= last; i++ )); do
      printf '    %s\n' "${lines[$i]}"
    done
  done
  printf '}\n'
}

first=1
for name in "${RULE_ORDER[@]}"; do
  if (( first )); then
    first=0
  else
    printf '\n'
  fi
  render_rule "$name"
done > "$OUT"
