#!/usr/bin/env bash
# abstraction-provenance: {"artifact_sha256": "732158ff19ffe0f8a69c9f87db19c0f73a8ae782b379ab56f7a6f7bf509b0a62", "source_sha256": "9bc633e5d4b146095cac5a7f66a80b034464eb9f60b125e0893cb8979d467667", "target_language": "shell"}
# ABSTRACTIONS_MANAGER.py — portiert nach shell
# Quelle: python, workspace@local:skills/script-abstractions-manager/scripts/ABSTRACTIONS_MANAGER.py
# Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

WORKSPACE=${ABSTRACTIONS_WORKSPACE:-/home/openclaw/.openclaw/workspace}
ABSTRACTIONS_REPO="$WORKSPACE/git/OpenClaw-gateway1-abstractions"
QUELLEN_DIR="$WORKSPACE/git/quellen"
LOG_DIR="$WORKSPACE/logs/abstractions-manager"
STATE_FILE="$WORKSPACE/db/abstractions_state.json"
GITHUB_BENUTZER=KikiKari
MAX_BYTES=200000
ZEITLIMIT=240
VERSUCHE=3
API_URL=https://openrouter.ai/api/v1/chat/completions
MODEL=${ABSTRACTIONS_MODELL:-openai/gpt-4o-mini}
ANZAHL=${ABSTRACTIONS_ANZAHL:-40}
PRIORITAET=
PROBELAUF=0
NUR_VEROEFFENTLICHEN=0

declare -A SOURCE_LANG=(
  [pl]=perl5 [pm]=perl5 [raku]=perl6 [rakumod]=perl6
  [rb]=ruby [lua]=lua [go]=go [ps1]=powershell [psm1]=powershell
  [sh]=shell [bash]=shell [tcl]=tcl [html]=html [htm]=html
  [js]=javascript [mjs]=javascript [cjs]=javascript [py]=python
  [css]=css [java]=java [c]=c [cpp]=cpp [cc]=cpp [cxx]=cpp
  [php]=php [fs]=fsharp [fsx]=fsharp
)
declare -A TARGET_EXT=(
  [javascript]=.js [perl5]=.pl [powershell]=.ps1 [python]=.py
  [shell]=.sh [tcl]=.tcl [perl6]=.raku [ruby]=.rb [lua]=.lua
  [go]=.go [java]=.java [c]=.c [cpp]=.cpp [php]=.php
  [fsharp]=.fs [css]=.css
)
declare -A TARGET_DESC=(
  [javascript]='JavaScript fuer Node 20'
  [perl5]='Perl 5 mit use strict und use warnings'
  [powershell]='PowerShell 7'
  [python]='Python 3.12'
  [shell]='Bash 5 mit set -euo pipefail'
  [tcl]='Tcl 8.6' [perl6]=Raku [ruby]=Ruby [lua]=Lua [go]=Go
  [java]=Java [c]=C [cpp]='C++' [php]=PHP [fsharp]='F#' [css]=CSS
)

mkdir -p "$LOG_DIR"
LOG_FILE="$LOG_DIR/manager.log"
log() {
  local level=$1
  shift
  local line
  line="$(date '+%Y-%m-%d %H:%M:%S') | $level | $*"
  printf '%s\n' "$line"
  printf '%s\n' "$line" >>"$LOG_FILE" 2>/dev/null || :
}
die() {
  log ERROR "$*"
  exit 1
}
need() {
  command -v "$1" >/dev/null 2>&1 || die "Benötigtes Programm fehlt: $1"
}
usage() {
  cat <<'EOF'
Verwendung: ABSTRACTIONS_MANAGER.sh [--prioritaet high|medium|low|alle]
                                    [--anzahl N] [--probelauf]
                                    [--nur-veroeffentlichen]
EOF
}
while (($#)); do
  case $1 in
    --prioritaet)
      (($# >= 2)) || { usage; exit 2; }
      PRIORITAET=$2
      shift 2
      ;;
    --anzahl)
      (($# >= 2)) || { usage; exit 2; }
      ANZAHL=$2
      shift 2
      ;;
    --probelauf) PROBELAUF=1; shift ;;
    --nur-veroeffentlichen) NUR_VEROEFFENTLICHEN=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) usage; exit 2 ;;
  esac
done

[[ $ANZAHL =~ ^[0-9]+$ ]] || die "--anzahl muss eine nichtnegative Ganzzahl sein"
if [[ -n $PRIORITAET && ! $PRIORITAET =~ ^(high|medium|low|alle)$ ]]; then
  die "Ungültige Priorität"
fi
need jq
need git
need curl
need sha256sum

STATE_DEFAULT='{"erledigt":{},"statistik":{}}'
if [[ -f $STATE_FILE ]]; then
  jq -e 'type == "object"' "$STATE_FILE" >/dev/null 2>&1 || die "Zustand unlesbar: $STATE_FILE"
  STATE=$(cat "$STATE_FILE")
else
  STATE=$STATE_DEFAULT
fi
save_state() {
  mkdir -p "$(dirname "$STATE_FILE")"
  local tmp
  tmp=$(mktemp "$(dirname "$STATE_FILE")/.zustand_XXXXXX")
  printf '%s\n' "$STATE" | jq '.' >"$tmp"
  mv -f "$tmp" "$STATE_FILE"
}
if ((NUR_VEROEFFENTLICHEN)); then
  ((PROBELAUF == 0)) || die "--probelauf und --nur-veroeffentlichen sind nicht kombinierbar"
  if [[ -d $ABSTRACTIONS_REPO ]]; then
    git -C "$ABSTRACTIONS_REPO" add -A
    if ! git -C "$ABSTRACTIONS_REPO" diff --cached --quiet; then
      git -C "$ABSTRACTIONS_REPO" -c user.name='Abstractions Manager' \
        -c user.email='abstractions-manager@localhost' \
        commit -m 'Update translated abstractions'
    fi
    if [[ -n ${GITHUB_TOKEN:-${ABSTRACTIONS_PUSH_TOKEN:-}} ]]; then
      git -C "$ABSTRACTIONS_REPO" push || exit 1
    fi
  fi
  exit 0
fi

log INFO "Abstractions Manager gestartet — Arbeitsverzeichnis $WORKSPACE"
if [[ ${ABSTRACTIONS_EXECUTION:-gateway} != gateway && ${ABSTRACTIONS_EXECUTION:-gateway} != standalone ]]; then
  die "Unbekannte Ausführungsart"
fi
if ((PROBELAUF == 0)); then
  [[ -n ${OPENROUTER_API_KEY:-} ]] || die "OPENROUTER_API_KEY fehlt"
fi

TMP=$(mktemp -d)
cleanup() { rm -rf "$TMP"; }
trap cleanup EXIT

is_excluded_path() {
  local p="/$1/"
  [[ $p == *"/node_modules/"* || $p == *"/.git/"* || $p == *"/__pycache__/"* ||
     $p == *"/dist/"* || $p == *"/build/"* || $p == *"/vendor/"* ||
     $p == *"/.venv/"* || $p == *"/site-packages/"* ||
     $p == *"/python-hardener-workspace/"* || $p == *"/.artifacts/"* ||
     $p == *"/coverage/"* || $p == *"/.next/"* || $p == *"/target/"* ||
     $p == *"/work/"* || $p == *"/backups/"* ]]
}
has_credentials() {
  local file=$1
  grep -aEq 'sk-or-v1-[A-Za-z0-9_-]{20,}|sk-(proj-)?[A-Za-z0-9_-]{20,}|gh[opusr]_[A-Za-z0-9_]{20,}|github_pat_[A-Za-z0-9_]{20,}|ntn_[A-Za-z0-9_]{20,}|tvly-[A-Za-z0-9_-]{20,}|nvapi-[A-Za-z0-9_-]{20,}|tskey-[A-Za-z0-9_-]{20,}|xox[baprs]-[A-Za-z0-9_-]{20,}|AKIA[A-Z0-9]{16}|-----BEGIN (RSA |EC |OPENSSH )?PRIVATE KEY-----' "$file"
}
source_language() {
  local name=${1##*.}
  name=${name,,}
  [[ -v SOURCE_LANG[$name] ]] && printf '%s' "${SOURCE_LANG[$name]}"
}
priority_for() {
  local path=$1 lang=$2
  if [[ $lang == html || $lang == css ]]; then
    printf low
  elif [[ $path == scripts/* || $path == */scripts/* ]]; then
    printf high
  else
    printf medium
  fi
}
is_styleful_html() {
  grep -Eiq '<style([[:space:]>])|[[:space:]]style[[:space:]]*=' "$1"
}
add_inventory_file() {
  local repo=$1 branch=$2 root=$3 file=$4 rel=$5
  local lang hash size name stem prio css_only raw
  [[ ${file##*/} != test-skill-contract.py ]] || return 0
  is_excluded_path "$rel" && return 0
  lang=$(source_language "$file") || return 0
  [[ -n $lang ]] || return 0
  [[ -f $file && -r $file ]] || return 0
  [[ -s $file ]] || return 0
  has_credentials "$file" && return 0
  size=$(wc -c <"$file")
  hash=$(sha256sum "$file" | awk '{print substr($1,1,16)}')
  name=${file##*/}
  stem=${name%.*}
  prio=$(priority_for "$rel" "$lang")
  css_only=false
  [[ $repo == openclaw-css ]] && css_only=true
  local origin="$repo@$branch:$rel"
  local entry
  entry=$(jq -cn \
    --arg hash "$hash" --arg name "$name" --arg stamm "$stem" \
    --arg sprache "$lang" --argjson bytes "$size" --arg pfad "$file" \
    --arg prioritaet "$prio" --arg origin "$origin" --argjson css_only "$css_only" \
    '{hash:$hash,name:$name,stamm:$stamm,sprache:$sprache,bytes:$bytes,pfad:$pfad,
      herkunft:[$origin],prioritaet:$prioritaet,css_only:$css_only}')
  if [[ -f $INVENTORY ]]; then
    if jq -e --arg h "$hash" 'any(.[]; .hash==$h)' "$INVENTORY" >/dev/null; then
      jq --arg h "$hash" --arg origin "$origin" --argjson css_only "$css_only" \
        'map(if .hash==$h then .herkunft += [$origin] | .css_only = (.css_only and $css_only) else . end)' \
        "$INVENTORY" >"$TMP/inventory.next"
      mv "$TMP/inventory.next" "$INVENTORY"
    else
      jq --argjson e "$entry" '. += [$e]' "$INVENTORY" >"$TMP/inventory.next"
      mv "$TMP/inventory.next" "$INVENTORY"
    fi
  else
    printf '[%s]\n' "$entry" >"$INVENTORY"
  fi
}
scan_tree() {
  local repo=$1 branch=$2 root=$3 f rel
  [[ -d $root ]] || return 0
  while IFS= read -r -d '' f; do
    rel=${f#"$root"/}
    add_inventory_file "$repo" "$branch" "$root" "$f" "$rel"
  done < <(find "$root" -type f -print0)
}
clone_mirror() {
  local repo=$1 mirror="$QUELLEN_DIR/$1.git"
  local url="https://github.com/$GITHUB_BENUTZER/$repo.git"
  mkdir -p "$QUELLEN_DIR"
  if [[ ! -d $mirror ]]; then
    log INFO "$repo wird geholt"
    git clone --mirror --filter=blob:none "$url" "$mirror" >>"$LOG_FILE" 2>&1 ||
      die "$repo: Quellspiegel konnte nicht geholt werden"
  else
    git -C "$mirror" remote update --prune >>"$LOG_FILE" 2>&1 ||
      die "$repo: Quellspiegel konnte nicht aktualisiert werden"
  fi
}
scan_branch() {
  local repo=$1 branch=$2 mirror="$QUELLEN_DIR/$1.git"
  local commit tree
  commit=$(git -C "$mirror" rev-parse --verify "refs/heads/$branch^{commit}" 2>/dev/null) ||
    { log WARNING "$repo@$branch: Branch-Commit nicht verfügbar"; return 0; }
  tree="$TMP/tree-${repo}-${branch//[^A-Za-z0-9_-]/_}"
  mkdir -p "$tree"
  git -C "$mirror" archive "$commit" | tar -x -C "$tree" || return 0
  scan_tree "$repo" "$branch" "$tree"
}

INVENTORY="$TMP/inventory.json"
if [[ ${ABSTRACTIONS_EXECUTION:-gateway} == standalone ]]; then
  for repo in OpenClaw Projects Onboarding; do clone_mirror "$repo"; done
  while IFS= read -r branch; do [[ -n $branch ]] && scan_branch OpenClaw "$branch"; done \
    < <(printf '%s\n' main gateway1 gateway2)
  while IFS= read -r branch; do [[ -n $branch ]] && scan_branch Projects "$branch"; done \
    < <(git -C "$QUELLEN_DIR/Projects.git" for-each-ref --format='%(refname:short)' refs/heads)
  scan_branch Onboarding main
fi

if [[ -d $WORKSPACE ]]; then
  scan_tree workspace local "$WORKSPACE"
fi
if [[ -d ${WORKSPACE%/*} ]]; then
  cssroot=${WORKSPACE%/*}
  while IFS= read -r -d '' f; do
    [[ ${f,,} == *.html || ${f,,} == *.htm ]] || continue
    rel=${f#"$cssroot"/}
    is_excluded_path "$rel" && continue
    [[ $rel != git/Abstraktionen/* && $rel != git/OpenClaw-gateway1-abstractions/* &&
       $rel != git/quellen/* ]] || continue
    [[ ${rel,,} != *"/.openclaw/"* && ${rel,,} != .openclaw/* ]] || continue
    add_inventory_file openclaw-css local "$cssroot" "$f" "$rel"
  done < <(find "$cssroot" -type f \( -iname '*.html' -o -iname '*.htm' \) -print0)
fi

[[ -s $INVENTORY ]] || printf '[]\n' >"$INVENTORY"
jq -e 'type=="array"' "$INVENTORY" >/dev/null
INVENTORY="$TMP/inventory.sorted.json"
jq 'sort_by((if .prioritaet=="high" then 0 elif .prioritaet=="medium" then 1 else 2 end), .name)' \
  "$TMP/inventory.json" >"$INVENTORY"
COUNT=$(jq 'length' "$INVENTORY")
((COUNT > 0)) || die "Inventar leer"
log INFO "Inventar: $COUNT eindeutige Quelldateien"

if [[ -z $PRIORITAET ]]; then
  PRIORITAET=$(jq -r '.naechste_prioritaet // "high"' <<<"$STATE")
fi
((PROBELAUF == 0)) || log INFO "Probelauf"

done_count=0
created=0
skipped=0
rejected=0
processed=0
declare -A occupied=()

strip_fences() {
  local input=$1
  if [[ $input == '```'* ]]; then
    input=$(printf '%s\n' "$input" | sed '1d')
    input=$(printf '%s\n' "$input" | sed '${/^```[[:space:]]*$/d;}')
  fi
  printf '%s\n' "$input"
}
target_list() {
  local source=$1 htmlfile=$2 t
  for t in javascript perl5 powershell python shell tcl perl6 ruby lua go java c cpp php fsharp css; do
    [[ $t != "$source" ]] || continue
    if [[ $t == css ]]; then
      [[ $source == html ]] || continue
      is_styleful_html "$htmlfile" || continue
    fi
    printf '%s\n' "$t"
  done
}
validate_code() {
  local lang=$1 codefile=$2 sourcefile=$3 nonblank min source_lines
  nonblank=$(grep -c '[^[:space:]]' "$codefile" || :)
  source_lines=$(wc -l <"$sourcefile")
  min=5
  if ((source_lines > 0)); then
    min=$((source_lines / 3))
    ((min < 2)) && min=2
    ((min > 6)) && min=6
  fi
  ((nonblank >= min)) || return 1
  if grep -Eiq 'TODO: Implementiere|TODO: implement|not implemented|hier waere|Platzhalter|your code here|pass[[:space:]]+# TODO' "$codefile" &&
     ! grep -Eiq 'TODO: Implementiere|TODO: implement|not implemented|hier waere|Platzhalter|your code here|pass[[:space:]]+# TODO' "$sourcefile"; then
    return 1
  fi
  case $lang in
    javascript) node --check "$codefile" >/dev/null 2>&1 ;;
    perl5) perl -c "$codefile" >/dev/null 2>&1 ;;
    powershell) pwsh -NoProfile -Command \
      "[ScriptBlock]::Create((Get-Content -Raw -LiteralPath '$codefile'))" >/dev/null 2>&1 ;;
    python) python3 -c 'import sys; compile(open(sys.argv[1], encoding="utf-8").read(), sys.argv[1], "exec")' "$codefile" ;;
    shell) bash -n "$codefile" ;;
    tcl) tclsh "$codefile" </dev/null >/dev/null 2>&1 ;;
    perl6) raku -c "$codefile" >/dev/null 2>&1 ;;
    ruby) ruby -c "$codefile" >/dev/null 2>&1 ;;
    lua) luac -p "$codefile" >/dev/null 2>&1 ;;
    go) gofmt -e "$codefile" >/dev/null 2>&1 ;;
    java|c|cpp|php|fsharp|css)
      if python3 -c 'import tree_sitter_language_pack' >/dev/null 2>&1; then
        python3 - "$lang" "$codefile" <<'PY' >/dev/null 2>&1
import sys
from tree_sitter_language_pack import available_languages, get_parser
language, path = sys.argv[1], sys.argv[2]
if language not in available_languages():
    raise SystemExit(2)
with open(path, "rb") as stream:
    tree = get_parser(language).parse(stream.read())
raise SystemExit(1 if tree.root_node.has_error else 0)
PY
      else
        return 1
      fi
      ;;
    *) return 1 ;;
  esac
}
api_translate() {
  local sourcefile=$1 lang=$2 target=$3 name=$4 response prompt system body
  prompt="Portiere die folgende Datei $name von $lang nach ${TARGET_DESC[$target]}."
  if [[ $lang == html || $lang == css ]]; then
    if [[ $target == css ]]; then
      prompt+=$'\nErzeuge ausschliesslich CSS aus den vorhandenen Stilinformationen des HTML-Dokuments. Erfinde keine Anwendungslogik.'
    else
      prompt+=$'\nDas Original ist HTML. Erzeuge ein Programm in der Zielsprache, das dieses Dokument erzeugt und ueber einen Parameter in eine Datei schreibt — kein blosses Einbetten als Zeichenkette, sondern eine nachvollziehbare Erzeugung der Struktur.'
    fi
  fi
  prompt+=$'\n\n----- Beginn '"$name"$' -----\n'
  prompt+=$(cat "$sourcefile")
  prompt+=$'\n----- Ende '"$name"$' -----'
  system='Du portierst Quellcode zwischen Programmiersprachen.
Regeln:
1. Gib ausschliesslich den vollstaendigen Code der Zielsprache aus. Keine Erklaerung davor oder danach, keine Code-Zaeune.
2. Uebersetze die gesamte Funktionalitaet. Kein TODO, kein leerer Rumpf, kein Platzhalter.
3. Erhalte Verhalten, Ein- und Ausgaben, Aufrufparameter und Rueckgabewerte.
4. Verwende die Mittel der Zielsprache. Wo eine Bibliothek fehlt, nutze Bordmittel.
5. Kommentare uebernimmst du sinngemaess in der Sprache des Originals.
6. Beginne mit der passenden Shebang-Zeile.'
  case $target in java|c|cpp|php|fsharp|css)
    system=${system/6. Beginne mit der passenden Shebang-Zeile./6. Gib gueltigen Quelltext der Zielsprache ohne Shebang-Zeile aus.}
    ;;
  esac
  body=$(jq -cn --arg model "$MODEL" --arg system "$system" --arg prompt "$prompt" \
    '{model:$model,messages:[{role:"system",content:$system},{role:"user",content:$prompt}],temperature:0.1,max_tokens:8000}')
  for ((attempt=1; attempt<=VERSUCHE; attempt++)); do
    response=$(curl --silent --show-error --max-time "$ZEITLIMIT" \
      -H 'Content-Type: application/json' \
      -H "Authorization: Bearer ${OPENROUTER_API_KEY:-}" \
      -H 'HTTP-Referer: https://github.com/KikiKari/Projects' \
      -H 'X-Title: Abstractions Manager' \
      --data "$body" "$API_URL" 2>/dev/null) || response=
    local content
    content=$(jq -r '.choices[0].message.content // empty' <<<"$response" 2>/dev/null || :)
    if [[ -n $content ]]; then
      strip_fences "$content"
      return 0
    fi
    sleep "$((2 ** attempt))"
  done
  return 1
}
write_artifact() {
  local entry=$1 target=$2 codefile=$3 sourcefile=$4 hash name lang origin ext stem dest dir header date
  hash=$(jq -r '.hash' <<<"$entry")
  name=$(jq -r '.name' <<<"$entry")
  lang=$(jq -r '.sprache' <<<"$entry")
  origin=$(jq -r '.herkunft[0]' <<<"$entry")
  stem=$(jq -r '.stamm' <<<"$entry")
  ext=${TARGET_EXT[$target]}
  dir="$ABSTRACTIONS_REPO/$target"
  mkdir -p "$dir"
  local key="$target/$stem"
  if [[ -n ${occupied[$key]:-} && ${occupied[$key]} != "$hash" ]]; then
    stem="${stem}_${hash:0:6}"
  else
    occupied[$key]=$hash
  fi
  dest="$dir/$stem$ext"
  if [[ -e $dest || -L $dest ]]; then
    stem="$(jq -r '.stamm' <<<"$entry")_${hash:0:6}"
    dest="$dir/$stem$ext"
    local n=2
    while [[ -e $dest || -L $dest ]]; do
      dest="$dir/${stem}_${n}$ext"
      ((n+=1))
    done
  fi
  date=$(date -u +%F)
  local comment='#!/usr/bin/env'
  case $target in javascript|go|java|c|cpp|php|fsharp) comment='//' ;;
    lua) comment='--' ;;
    css) comment='/*' ;;
    *) comment='#' ;;
  esac
  header="$comment $name — portiert nach $target"$'\n'"$comment Quelle: $lang, $origin"$'\n'
  if [[ $target == css ]]; then
    header=$(printf '%s' "$header" | sed 's/$/ */')
  fi
  header+="$comment Erzeugt: $date durch ABSTRACTIONS_MANAGER.sh"$'\n'
  local tmp="$dir/.neu_${RANDOM}${ext}"
  {
    if [[ $target == php ]]; then
      head -c 0 "$codefile"
      printf '<?php\n%s' "$header"
      sed '1s/^<?php[[:space:]]*//' "$codefile"
    elif IFS= read -r first <"$codefile" && [[ $first == '#!'* ]]; then
      printf '%s\n%s\n' "$first" "$header"
      sed '1d' "$codefile"
    else
      printf '%s\n' "$header"
      cat "$codefile"
    fi
  } >"$tmp"
  mv -f "$tmp" "$dest"
  printf '%s' "$dest"
}

while IFS= read -r entry; do
  [[ -n $entry ]] || continue
  p=$(jq -r '.prioritaet' <<<"$entry")
  [[ $PRIORITAET == alle || $p == "$PRIORITAET" ]] || continue
  ((processed < ANZAHL)) || break
  bytes=$(jq -r '.bytes' <<<"$entry")
  name=$(jq -r '.name' <<<"$entry")
  lang=$(jq -r '.sprache' <<<"$entry")
  hash=$(jq -r '.hash' <<<"$entry")
  sourcefile=$(jq -r '.pfad' <<<"$entry")
  ((bytes <= MAX_BYTES)) || { log WARNING "$name: Quelldatei überschreitet das Auftragslimit"; ((rejected+=1)); continue; }
  [[ -f $sourcefile ]] || continue
  if has_credentials "$sourcefile"; then
    log WARNING "$name enthält Zugangsdaten und wird nicht gesendet"
    ((rejected+=1))
    continue
  fi
  targets=$(target_list "$lang" "$sourcefile")
  finished=$(jq -r --arg h "$hash" '.erledigt[$h] // [] | .[]' <<<"$STATE" 2>/dev/null || :)
  selected=()
  while IFS= read -r target; do
    [[ -n $target ]] || continue
    [[ " $finished " != *" $target "* ]] || continue
    [[ $(jq -r '.css_only' <<<"$entry") != true || $target == css ]] || continue
    selected+=("$target")
  done <<<"$targets"
  ((${#selected[@]})) || continue
  ((processed+=1))
  log INFO "[$p] $name ($lang, $bytes B) -> ${selected[*]}"
  if ((PROBELAUF)); then
    for target in "${selected[@]}"; do log INFO "  $target: Probelauf, nichts gesendet"; ((skipped+=1)); done
    continue
  fi
  for target in "${selected[@]}"; do
    tmpcode="$TMP/result"
    if ! api_translate "$sourcefile" "$lang" "$target" "$name" >"$tmpcode"; then
      log ERROR "$name -> $target: kein Modell hat geliefert"
      ((rejected+=1))
      continue
    fi
    if [[ $target == go || $target == java || $target == c || $target == cpp || $target == fsharp || $target == css ]]; then
      sed -i '1{/^#!/d;}' "$tmpcode"
    fi
    if ! validate_code "$target" "$tmpcode" "$sourcefile"; then
      log WARNING "$name -> $target: Erzeugnis verworfen oder Syntaxprüfung nicht verfügbar"
      ((rejected+=1))
      continue
    fi
    artifact=$(write_artifact "$entry" "$target" "$tmpcode" "$sourcefile") || {
      ((rejected+=1))
      continue
    }
    log INFO "  $target: ${artifact##*/} (syntax ok)"
    ((created+=1))
    done_count=$((done_count + 1))
    STATE=$(jq --arg h "$hash" --arg t "$target" \
      '.erledigt[$h] = (((.erledigt[$h] // []) + [$t]) | unique | sort)' <<<"$STATE")
    save_state
  done
done < <(jq -c '.[]' "$INVENTORY")

if ((PROBELAUF == 0)); then
  case $PRIORITAET in
    high) next=medium ;;
    medium) next=low ;;
    low) next=high ;;
    *) next=alle ;;
  esac
  STATE=$(jq --arg n "$next" --argjson files "$processed" --argjson created "$created" \
    --argjson rejected "$rejected" \
    '.naechste_prioritaet=$n |
     .statistik={letzter_lauf:(now|strftime("%Y-%m-%dT%H:%M:%SZ")),
                  quelldateien:$files,erzeugt:$created,verworfen:$rejected}' <<<"$STATE")
fi

if [[ -d $ABSTRACTIONS_REPO ]]; then
  {
    printf '# Script Abstractions — Status\n\n'
    printf '**Letzter Lauf:** %s UTC\n\n' "$(date -u '+%Y-%m-%d %H:%M')"
    printf 'Quelldateien werden in geeignete Zielsprachen portiert. Erzeugnisse ohne gültige Syntax oder mit Platzhaltern werden verworfen.\n\n'
    printf '## Bestand\n\n| Zielsprache | Dateien |\n|---|---:|\n'
    total=0
    for target in javascript perl5 powershell python shell tcl perl6 ruby lua go java c cpp php fsharp css; do
      count=0
      [[ -d $ABSTRACTIONS_REPO/$target ]] && count=$(find "$ABSTRACTIONS_REPO/$target" -maxdepth 1 -type f | wc -l)
      total=$((total + count))
      printf '| %s | %s |\n' "$target" "$count"
    done
    printf '| **gesamt** | **%s** |\n\n' "$total"
    printf '## Letzter Lauf\n\n- bearbeitete Quelldateien: %s\n- erzeugte Übersetzungen: %s\n- verworfen: %s\n' "$processed" "$created" "$rejected"
    printf '\n## Herkunft\n\n- `KikiKari/OpenClaw` — main, gateway1, gateway2\n- `KikiKari/Projects` — alle Branches\n- `KikiKari/Onboarding` — main\n'
    printf '\nErzeugt von `abstractions/ABSTRACTIONS_MANAGER.sh`.\n'
  } >"$ABSTRACTIONS_REPO/STATUS.md"
fi
save_state

if ((PROBELAUF == 0)) && [[ -d $ABSTRACTIONS_REPO ]]; then
  git -C "$ABSTRACTIONS_REPO" add -A
  if ! git -C "$ABSTRACTIONS_REPO" diff --cached --quiet; then
    git -C "$ABSTRACTIONS_REPO" -c user.name='Abstractions Manager' \
      -c user.email='abstractions-manager@localhost' commit -m 'Update translated abstractions' || :
    if [[ -n ${GITHUB_TOKEN:-${ABSTRACTIONS_PUSH_TOKEN:-}} ]]; then
      git -C "$ABSTRACTIONS_REPO" push || log WARNING "Veröffentlichung ausstehend"
    fi
  fi
fi

log INFO "Abgeschlossen: $created erzeugt, $rejected verworfen, $processed Quelldateien bearbeitet"
((rejected == 0))
