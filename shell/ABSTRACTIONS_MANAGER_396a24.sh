#!/bin/bash
# abstraction-provenance: {"artifact_sha256": "b69ead198a942644fb6ef43013e7e7f847461ee998fee28354bc470608236e13", "source_sha256": "396a2469540ba69f7d23af43b726a34f1f3878c9df8b66d1ff8a0bff8051b34f", "target_language": "shell"}
# ABSTRACTIONS_MANAGER.py — portiert nach shell
# Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/ABSTRACTIONS_MANAGER.py
# Erzeugt: 2026-11-30 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# Konfiguration
WORKSPACE=${ABSTRACTIONS_WORKSPACE:-/home/openclaw/.openclaw/workspace}
ABSTRACTIONS_REPO=$WORKSPACE/git/OpenClaw-gateway1-abstractions
QUELLEN_DIR=$WORKSPACE/git/quellen
LOG_DIR=$WORKSPACE/logs/abstractions-manager
STATE_FILE=$WORKSPACE/db/abstractions_state.json

GITHUB_BENUTZER="KikiKari"

# Herkunft der Quelldateien. Projects wird ueber alle Branches gelesen, weil
# dort jedes Projekt in einem eigenen verwaisten Branch liegt.
declare -A QUELLEN
QUELLEN[OpenClaw]="main gateway1 gateway2"
QUELLEN[Projects]="alle"
QUELLEN[Onboarding]="main"

# Dateiendung -> Quellsprache. Bestimmt zugleich, was eingelesen wird.
declare -A QUELLSPRACHEN
QUELLSPRACHEN[.pl]="perl5"
QUELLSPRACHEN[.pm]="perl5"
QUELLSPRACHEN[.raku]="perl6"
QUELLSPRACHEN[.rakumod]="perl6"
QUELLSPRACHEN[.rb]="ruby"
QUELLSPRACHEN[.lua]="lua"
QUELLSPRACHEN[.go]="go"
QUELLSPRACHEN[.ps1]="powershell"
QUELLSPRACHEN[.psm1]="powershell"
QUELLSPRACHEN[.sh]="shell"
QUELLSPRACHEN[.bash]="shell"
QUELLSPRACHEN[.tcl]="tcl"
QUELLSPRACHEN[.html]="html"
QUELLSPRACHEN[.htm]="html"
QUELLSPRACHEN[.js]="javascript"
QUELLSPRACHEN[.mjs]="javascript"
QUELLSPRACHEN[.cjs]="javascript"
QUELLSPRACHEN[.py]="python"
QUELLSPRACHEN[.css]="css"
QUELLSPRACHEN[.java]="java"
QUELLSPRACHEN[.c]="c"
QUELLSPRACHEN[.cpp]="cpp"
QUELLSPRACHEN[.cc]="cpp"
QUELLSPRACHEN[.cxx]="cpp"
QUELLSPRACHEN[.php]="php"
QUELLSPRACHEN[.fs]="fsharp"
QUELLSPRACHEN[.fsx]="fsharp"

# Die zehn Zielverzeichnisse, nach der Vorlage aus
# OpenClaw@gateway1-abstractions. Sie liegen im Wurzelverzeichnis des
# Abstraktions-Repositories.
declare -A ZIELSPRACHEN
ZIELSPRACHEN[javascript,ext]="js"
ZIELSPRACHEN[javascript,bezeichnung]="JavaScript fuer Node 20"
ZIELSPRACHEN[perl5,ext]="pl"
ZIELSPRACHEN[perl5,bezeichnung]="Perl 5 mit use strict und use warnings"
ZIELSPRACHEN[powershell,ext]="ps1"
ZIELSPRACHEN[powershell,bezeichnung]="PowerShell 7"
ZIELSPRACHEN[python,ext]="py"
ZIELSPRACHEN[python,bezeichnung]="Python 3.12"
ZIELSPRACHEN[shell,ext]="sh"
ZIELSPRACHEN[shell,bezeichnung]="Bash 5 mit set -euo pipefail"
ZIELSPRACHEN[tcl,ext]="tcl"
ZIELSPRACHEN[tcl,bezeichnung]="Tcl 8.6"
ZIELSPRACHEN[perl6,ext]="raku"
ZIELSPRACHEN[perl6,bezeichnung]="Raku"
ZIELSPRACHEN[ruby,ext]="rb"
ZIELSPRACHEN[ruby,bezeichnung]="Ruby"
ZIELSPRACHEN[lua,ext]="lua"
ZIELSPRACHEN[lua,bezeichnung]="Lua"
ZIELSPRACHEN[go,ext]="go"
ZIELSPRACHEN[go,bezeichnung]="Go"
ZIELSPRACHEN[java,ext]="java"
ZIELSPRACHEN[java,bezeichnung]="Java"
ZIELSPRACHEN[c,ext]="c"
ZIELSPRACHEN[c,bezeichnung]="C"
ZIELSPRACHEN[cpp,ext]="cpp"
ZIELSPRACHEN[cpp,bezeichnung]="C++"
ZIELSPRACHEN[php,ext]="php"
ZIELSPRACHEN[php,bezeichnung]="PHP"
ZIELSPRACHEN[fsharp,ext]="fs"
ZIELSPRACHEN[fsharp,bezeichnung]="F#"
ZIELSPRACHEN[css,ext]="css"
ZIELSPRACHEN[css,bezeichnung]="CSS"

# Verzeichnisse und Muster, die nie eingelesen werden.
AUSSCHLUSS="node_modules/ /.git/ __pycache__/ dist/ build/ vendor/ .venv/ site-packages/ python-hardener-workspace/ .artifacts/ coverage/ .next/ target/ /work/ /backups/"
MAX_BYTES=200000

# Reihenfolge der Ausweichmodelle. Geprueft gegen das Konto: die Anbieter von
# OpenAI und Anthropic sind dort ueber die Privatsphaere-Einstellung
# ausgeschlossen ("All providers have been ignored"), diese hier antworten.
MODELLE=("qwen/qwen3-coder" "deepseek/deepseek-chat-v3.1" "z-ai/glm-4.6" "mistralai/codestral-2508" "qwen/qwen-2.5-coder-32b-instruct")
API_URL="https://openrouter.ai/api/v1/chat/completions"
ZEITLIMIT=240
VERSUCHE=3

# Mindestreserven auf dem Gateway und auf den entfernten Nodes.
GATEWAY_MIN_FREI=$((40 * 1024**3))
NODE_MIN_FREI=$((1 * 1024**3))
NODE_STATUS_MAX_ALTER_MS=300000

node_speicherstatus() {
  local status
  status=$(openclaw nodes status --json 2>/dev/null) || return
  local timestamp nodes
  timestamp=$(jq -r '.ts' <<< "$status") || return
  nodes=$(jq -r '.nodes[] | select(.connected == true) | .nodeId + " " + (.hostStats.diskAvailableBytes | tostring)' <<< "$status") || return
  local now_ms=$(( $(date +%s) * 1000 ))
  if (( ${now_ms#-} - ${timestamp#-} > NODE_STATUS_MAX_ALTER_MS )); then
    return
  fi
  while read -r node_id free; do
    if (( free >= 0 )); then
      echo "$node_id $free"
    fi
  done <<< "$nodes"
}

node_hat_reserve() {
  local node=$1 device_id=$2 frei=$3
  if [ "$node" = "node1" ]; then
    local frei_bytes
    frei_bytes=$(df --output=avail "$WORKSPACE" | tail -n 1) || return 1
    (( frei_bytes * 1024 >= GATEWAY_MIN_FREI ))
  else
    local wert
    wert=$(grep -w "^$device_id " <<< "$frei" | cut -d' ' -f2) || return 1
    (( wert >= NODE_MIN_FREI ))
  fi
}

# Protokoll
protokoll() {
  local log=/dev/stdout
  if [ -n "$LOG_DIR" ]; then
    mkdir -p "$LOG_DIR" || log=/dev/stderr
    log=$LOG_DIR/manager.log
  fi
  exec 3>&1 4>&2
  exec > >(tee -a "$log" >&3) 2> >(tee -a "$log" >&4)
  date +"[%Y-%m-%d %H:%M:%S] Abstractions Manager gestartet — Arbeitsverzeichnis $WORKSPACE"
}

# Zustand
zustand_laden() {
  if [ -f "$STATE_FILE" ]; then
    jq -r '.' "$STATE_FILE" || { echo "Zustand unlesbar — Lauf wird angehalten" >&2; exit 1; }
  else
    echo '{"erledigt": {}, "statistik": {}}'
  fi
}

zustand_speichern() {
  local zustand=$1
  local kennung=$(mktemp -p "$(dirname "$STATE_FILE")" .zustand_XXXXXX)
  echo "$zustand" > "$kennung"
  mv "$kennung" "$STATE_FILE"
}

# Quellen holen
_git() {
  local verzeichnis=${2:-}
  local befehl=(git)
  if [ -n "$verzeichnis" ]; then
    befehl+=(-C "$verzeichnis")
  fi
  "${befehl[@]}" "$@" 2>/dev/null
}

_indizierter_quellbaum() {
  local spiegel=$1 repo=$2 branch=$3
  local revision sha
  revision=$(_git rev-parse --verify "refs/heads/$branch^{commit}" "$spiegel") || return
  sha=$(cut -d' ' -f1 <<< "$revision")
  if ! [[ $sha =~ ^[0-9a-f]{40}$ ]]; then
    return
  fi
  local listing paths=()
  listing=$(_git ls-tree -r -z --full-tree "$sha" "$spiegel") || return
  while IFS= read -r -d '' record; do
    local metadata path
    metadata=${record%%$'\t'*}
    path=${record#*$'\t'}
    if [ "${metadata##* }" = "blob" ]; then
      local rel=${path//\\/\/}
      if [[ ! $rel =~ ^($AUSSCHLUSS) ]]; then
        local suffix=${rel##*.}
        suffix=${suffix,,}
        if [ ${QUELLSPRACHEN[.$suffix]+_} ]; then
          paths+=("$path")
        fi
      fi
    fi
  done < <(printf '%s\0' "$listing")
  local parent=$QUELLEN_DIR/indizierte-baeume/$repo
  mkdir -p "$parent"
  local baum=$(mktemp -d --tmpdir="$parent" quelle_XXXXXX)
  if (( ${#paths[@]} > 0 )); then
    local index_dir=$(mktemp -d quellindex_XXXXXX)
    local env=(env "GIT_INDEX_FILE=$index_dir/index")
    _git read-tree "$sha" "${env[@]}" "$spiegel"
    _git checkout-index --stdin -z --prefix="$baum/" "${paths[*]}" "${env[@]}" "$spiegel" < <(printf '%s\0' "${paths[@]}")
  fi
  echo "$baum"
}

quellen_holen() {
  mkdir -p "$QUELLEN_DIR"
  for repo in "${!QUELLEN[@]}"; do
    local spiegel=$QUELLEN_DIR/$repo.git
    local url=https://github.com/$GITHUB_BENUTZER/$repo.git
    if [ ! -d "$spiegel" ]; then
      echo "Hole $repo"
      _git clone --mirror --filter=blob:none "$url" "$spiegel" || return
    else
      _git remote update --prune "$spiegel" || return
    fi
    local branches=()
    if [ "${QUELLEN[$repo]}" = "alle" ]; then
      local aus
      aus=$(_git for-each-ref --format='%(refname:short)' refs/heads "$spiegel") || return
      while read -r branch; do
        branches+=("$branch")
      done <<< "$aus"
    else
      branches=(${QUELLEN[$repo]})
    fi
    for branch in "${branches[@]}"; do
      _indizierter_quellbaum "$spiegel" "$repo" "$branch"
    done
  done
}

# Inventar
_prioritaet() {
  local pfad=$1 sprache=$2
  if [[ $sprache =~ ^(html|css)$ ]]; then
    echo "low"
  elif [[ $pfad =~ (^|/)scripts/ ]]; then
    echo "high"
  else
    echo "medium"
  fi
}

enthaelt_zugangsdaten() {
  local roh=$1
  local muster='sk-or-v1-[A-Za-z0-9_-]{20,}|sk-(?:proj-)?[A-Za-z0-9_-]{20,}|gh[opusr]_[A-Za-z0-9_]{20,}|github_pat_[A-Za-z0-9_]{20,}|ntn_[A-Za-z0-9_]{20,}|tvly-[A-Za-z0-9_-]{20,}|nvapi-[A-Za-z0-9_-]{20,}|tskey-[A-Za-z0-9_-]{20,}|xox[baprs]-[A-Za-z0-9_-]{20,}|AKIA[A-Z0-9]{16}|-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----'
  if grep -qE "$muster" <<< "$roh"; then
    return 0
  fi
  for name in "${!KIKIKARI[@]}"; do
    local wert=${KIKIKARI[$name]}
    if [[ $name =~ (TOKEN|SECRET|PASSWORD|API_KEY) ]] && (( ${#wert} >= 12 )); then
      if grep -qF "$wert" <<< "$roh"; then
        return 0
      fi
    fi
  done
  return 1
}

inventar_bauen() {
  local baeume=("$@")
  local dateien=()
  for baum in "${baeume[@]}"; do
    while IFS= read -r -d '' pfad; do
      local rel=${pfad#$baum/}
      rel=${rel//\\/\/}
      local sprache=${QUELLSPRACHEN[${pfad##*.}]}
      if [ -n "$sprache" ]; then
        local roh
        roh=$(cat "$pfad") || continue
        if ! enthaelt_zugangsdaten "$roh"; then
          local schluessel=$(echo -n "$roh" | sha256sum | cut -d' ' -f1)
          schluessel=${schluessel:0:16}
          local eintrag
          eintrag=$(jq -n \
            --arg hash "$schluessel" \
            --arg name "${pfad##*/}" \
            --arg stamm "${pfad%.*}" \
            --arg sprache "$sprache" \
            --argjson bytes "${#roh}" \
            --arg pfad "$pfad" \
            --arg prioritaet "$(_prioritaet "$rel" "$sprache")" \
            '{hash: $hash, name: $name, stamm: $stamm, sprache: $sprache, bytes: $bytes, pfad: $pfad, herkunft: [], prioritaet: $prioritaet}')
          dateien+=("$eintrag")
        fi
      fi
    done < <(find "$baum" -type f -print0)
  done
  printf '%s\n' "${dateien[@]}" | jq -s 'sort_by(.prioritaet, .name)'
}

# Uebersetzung
ANWEISUNG="Du portierst Quellcode zwischen Programmiersprachen.

Regeln:
1. Gib ausschliesslich den vollstaendigen Code der Zielsprache aus. Keine
   Erklaerung davor oder danach, keine Code-Zaeune.
2. Uebersetze die gesamte Funktionalitaet. Kein TODO, kein \"hier waere\",
   kein leerer Rumpf, kein Platzhalter.
3. Erhalte Verhalten, Ein- und Ausgaben, Aufrufparameter und Rueckgabewerte.
4. Verwende die Mittel der Zielsprache statt einer woertlichen Abschrift.
   Wo eine Bibliothek fehlt, loese es mit Bordmitteln der Zielsprache.
5. Kommentare uebernimmst du sinngemaess in der Sprache des Originals.
6. Beginne mit der passenden Shebang-Zeile."

zielsprachen_fuer() {
  local quellsprache=$1 quelle=$2
  local css=false
  if [ "$quellsprache" = "html" ] && [ -n "$quelle" ]; then
    if grep -q '<style' <<< "$quelle"; then
      css=true
    fi
  fi
  for zielsprache in "${!ZIELSPRACHEN[@]}"; do
    if [ "$zielsprache" != "$quellsprache" ] && ( [ "$zielsprache" != "css" ] || $css ); then
      echo "$zielsprache"
    fi
  done
}

system_anweisung() {
  local zielsprache=$1
  if [[ $zielsprache =~ ^(java|c|cpp|php|fsharp|css)$ ]]; then
    echo "${ANWEISUNG/6. Beginne mit der passenden Shebang-Zeile./6. Gib Quelltext im gueltigen Format der Zielsprache aus; verwende keine Shebang-Zeile.}"
  else
    echo "$ANWEISUNG"
  fi
}

modell_fragen() {
  local quelle=$1 quellsprache=$2 zielsprache=$3 name=$4 schluessel=$5
  local ziel=${ZIELSPRACHEN[$zielsprache,bezeichnung]}
  local auftrag="Portiere die folgende Datei $name von $quellsprache nach $ziel.\n\n----- Beginn $name -----\n$quelle\n----- Ende $name -----"
  local modelle=(${MODELLE[@]})
  for modell in "${modelle[@]}"; do
    for ((versuch=1; versuch<=VERSUCHE; versuch++)); do
      local rumpf
      rumpf=$(jq -n \
        --arg modell "$modell" \
        --arg system_prompt "$(system_anweisung "$zielsprache")" \
        --arg user_content "$auftrag" \
        '{model: $modell, messages: [{role: "system", content: $system_prompt}, {role: "user", content: $user_content}], temperature: 0.1, max_tokens: 8000}' | tr -d '\n')
      local anfrage=$(curl -s -X POST \
        -H "Authorization: Bearer $schluessel" \
        -H "Content-Type: application/json" \
        -d "$rumpf" \
        "$API_URL")
      local inhalt=$(jq -r '.choices[0].message.content' <<< "$anfrage")
      if [ -n "$inhalt" ]; then
        echo "$inhalt"
        return
      fi
    done
  done
}

# Pruefung der Erzeugnisse
PRUEFBEFEHLE[javascript]="node --check"
PRUEFBEFEHLE[perl5]="perl -c"
PRUEFBEFEHLE[powershell]="pwsh -NoProfile -Command"
PRUEFBEFEHLE[shell]="bash -n"
PRUEFBEFEHLE[tcl]="tclsh"
PRUEFBEFEHLE[perl6]="raku -c"
PRUEFBEFEHLE[ruby]="ruby -c"
PRUEFBEFEHLE[lua]="luac -p"

erzeugnis_pruefen() {
  local code=$1 zielsprache=$2 quelle=$3
  local quellzeilen=${#quelle}
  local zeilen=$(echo "$code" | grep -c '^')
  local mindestens=$(( quellzeilen / 3 > 2 ? quellzeilen / 3 : 2 ))
  if (( zeilen < mindestens )); then
    echo "false zu kurz ($zeilen statt mindestens $mindestens Zeilen)"
    return
  fi
  local muster='TODO: Implementiere|TODO: implement|not implemented|hier waere|Platzhalter|your code here|pass  # TODO'
  if grep -qEi "$muster" <<< "$code" && ! grep -qEi "$muster" <<< "$quelle"; then
    echo "false unfertig ($(grep -iEo "$muster" <<< "$code" | head -n 1))"
    return
  fi
  case $zielsprache in
    python)
      if python -m py_compile - <<< "$code" &>/dev/null; then
        echo "true syntax ok"
      else
        echo "false Syntaxfehler"
      fi
      ;;
    *)
      local befehl=${PRUEFBEFEHLE[$zielsprache]}
      if [ -n "$befehl" ]; then
        local endung=${ZIELSPRACHEN[$zielsprache,ext]}
        local pfad=$(mktemp --suffix=$endung)
        echo "$code" > "$pfad"
        if $befehl "$pfad" &>/dev/null; then
          echo "true syntax ok"
        else
          echo "false Syntaxfehler: $($befehl "$pfad" 2>&1 | head -n 1)"
        fi
        rm "$pfad"
      else
        echo "false kein Syntaxpruefer konfiguriert"
      fi
      ;;
  esac
}

# Ablage
_zieldatei() {
  local eintrag=$1 zielsprache=$2 belegt=$3
  local endung=${ZIELSPRACHEN[$zielsprache,ext]}
  local stamm=$(jq -r '.stamm' <<< "$eintrag")
  local schluessel=$zielsprache/$stamm
  local vorher=$(jq -r ".\"$schluessel\"" <<< "$belegt")
  if [ "$vorher" != "$(jq -r '.hash' <<< "$eintrag")" ]; then
    stamm+="_$(jq -r '.hash[:6]' <<< "$eintrag")"
  fi
  local verzeichnis=$ABSTRACTIONS_REPO/$zielsprache
  mkdir -p "$verzeichnis"
  local ziel=$verzeichnis/$stamm$endung
  local zaehler=2
  while [ -e "$ziel" ]; do
    ziel=$verzeichnis/$stamm_$zaehler$endung
    ((zaehler++))
  done
  echo "$ziel"
}

_kopf() {
  local eintrag=$1 zielsprache=$2
  local zeichen="--"
  case $zielsprache in
    javascript|go|java|c|cpp|php|fsharp) zeichen="//" ;;
    lua) zeichen="--" ;;
    css) zeichen="/*" ;;
    *) zeichen="#" ;;
  esac
  local heute=$(date -u +"%Y-%m-%d")
  local zeilen=(
    "$zeichen $(jq -r '.name' <<< "$eintrag") — portiert nach $zielsprache"
    "$zeichen Quelle: $(jq -r '.sprache' <<< "$eintrag"), $(jq -r '.herkunft[0]' <<< "$eintrag")"
  )
  for weitere in $(jq -r '.herkunft[1:][]' <<< "$eintrag"); do
    zeilen+=("$zeichen auch in: $weitere")
  done
  zeilen+=(
    "$zeichen Erzeugt: $heute durch ABSTRACTIONS_MANAGER.py"
  )
  if [ "$zeichen" = "/*" ]; then
    zeilen=("${zeilen[@]//\*\//* /} */")
  fi
  printf '%s\n' "${zeilen[@]}"
}

ablegen() {
  local eintrag=$1 zielsprache=$2 code=$3 belegt=$4 quelle=$5
  local ziel=$(_zieldatei "$eintrag" "$zielsprache" "$belegt")
  local inhalt=$(_kopf "$eintrag" "$zielsprache")$'\n'"$code"
  echo "$inhalt" > "$ziel"
}

# Durchlauf
uebersetzen() {
  local inventar=$1 zustand=$2 prioritaet=$3 anzahl=$4 probelauf=$5 schluessel=$6
  local zaehler=(["erzeugt"]=0 ["uebersprungen"]=0 ["verworfen"]=0 ["dateien"]=0)
  local belegt=$(jq -n '{}')
  local erledigt=$(jq -r '.erledigt' <<< "$zustand")
  for eintrag in $(jq -c '.[]' <<< "$inventar"); do
    local ziele=($(zielsprachen_fuer "$(jq -r '.sprache' <<< "$eintrag")" "$(jq -r '.quelle' <<< "$eintrag")"))
    local fertig=($(jq -r ".\"$(jq -r '.hash' <<< "$eintrag")\"" <<< "$erledigt"))
    for zielsprache in "${ziele[@]}"; do
      if [[ ! " ${fertig[*]} " =~ " $zielsprache " ]]; then
        if $probelauf; then
          echo "  $zielsprache: Probelauf, nichts gesendet"
          ((zaehler["uebersprungen"]++))
        else
          local code
          code=$(modell_fragen "$(jq -r '.quelle' <<< "$eintrag")" "$(jq -r '.sprache' <<< "$eintrag")" "$zielsprache" "$(jq -r '.name' <<< "$eintrag")" "$schluessel")
          if [ -n "$code" ]; then
            local angenommen grund
            read -r angenommen grund < <(erzeugnis_pruefen "$code" "$zielsprache" "$(jq -r '.quelle' <<< "$eintrag")")
            if $angenommen; then
              ablegen "$eintrag" "$zielsprache" "$code" "$belegt" "$(jq -r '.quelle' <<< "$eintrag")"
              ((zaehler["erzeugt"]++))
            else
              echo "  $zielsprache: verworfen — $grund"
              ((zaehler["verworfen"]++))
            fi
          else
            ((zaehler["verworfen"]++))
          fi
        fi
      fi
    done
  done
  printf '%s\n' "${zaehler[@]}" | jq -n 'inputs | {erzeugt: .[0], uebersprungen: .[1], verworfen: .[2], dateien: .[3]}'
}

# Bericht und Veroeffentlichung
bericht_schreiben() {
  local inventar=$1 zustand=$2 zaehler=$3
  local je_sprache=$(jq -n '{}')
  for sprache in "${!ZIELSPRACHEN[@]}"; do
    local verzeichnis=$ABSTRACTIONS_REPO/$sprache
    if [ -d "$verzeichnis" ]; then
      local dateien=$(find "$verzeichnis" -type f | wc -l)
      je_sprache=$(jq ".\"$sprache\" = $dateien" <<< "$je_sprache")
    fi
  done
  local je_prio=$(jq -n '{}')
  for prio in high medium low; do
    local anzahl=$(jq "[.[] | select(.prioritaet == \"$prio\")] | length" <<< "$inventar")
    je_prio=$(jq ".\"$prio\" = $anzahl" <<< "$je_prio")
  done
  local offen=0
  for eintrag in $(jq -c '.[]' <<< "$inventar"); do
    local ziele=($(zielsprachen_fuer "$(jq -r '.sprache' <<< "$eintrag")" "$(jq -r '.quelle' <<< "$eintrag")"))
    local fertig=($(jq -r ".\"$(jq -r '.hash' <<< "$eintrag")\"" <<< "$(jq -r '.erledigt' <<< "$zustand")"))
    for zielsprache in "${ziele[@]}"; do
      if [[ ! " ${fertig[*]} " =~ " $zielsprache " ]]; then
        ((offen++))
      fi
    done
  done
  local zeilen=(
    "# Script Abstractions — Status"
    ""
    "**Letzter Lauf:** $(date -u +"%Y-%m-%d %H:%M") UTC"
    ""
    "Quelldateien werden in die jeweils geeigneten Zielsprachen portiert."
    "Es werden vollstaendige Uebersetzungen abgelegt; Erzeugnisse ohne gueltige"
    "Syntax oder mit Platzhaltern werden verworfen."
    ""
    "## Bestand"
    ""
    "| Zielsprache | Dateien |"
    "|---|---:|"
  )
  for sprache in "${!ZIELSPRACHEN[@]}"; do
    local anzahl=$(jq -r ".\"$sprache\"" <<< "$je_sprache")
    zeilen+=("| $sprache | $anzahl |")
  done
  zeilen+=(
    "| **gesamt** | **$(jq 'map(.) | add' <<< "$je_sprache")** |"
    ""
    "## Geladene Quellen"
    ""
    "| Prioritaet | Quelldateien | Bedeutung |"
    "|---|---:|---|"
    "| high | $(jq -r '.high' <<< "$je_prio") | Betriebsscripte aus scripts-Verzeichnissen |"
    "| medium | $(jq -r '.medium' <<< "$je_prio") | uebriger ausfuehrbarer Code |"
    "| low | $(jq -r '.low' <<< "$je_prio") | Markup und Stilvorlagen |"
    "| **gesamt** | **$(jq 'map(.) | add' <<< "$je_prio")** | nach Inhalt dedupliziert |"
    ""
    "Offene Sprachpaare in den geladenen Quellen: **$offen**"
    ""
    "## Letzter Lauf"
    ""
    "- bearbeitete Quelldateien: $(jq -r '.dateien' <<< "$zaehler")"
    "- erzeugte Uebersetzungen: $(jq -r '.erzeugt' <<< "$zaehler")"
    "- verworfen: $(jq -r '.verworfen' <<< "$zaehler")"
    ""
    "## Herkunft"
    ""
    "- \`KikiKari/OpenClaw\` — main, gateway1, gateway2"
    "- \`KikiKari/Projects\` — alle Branches"
    "- \`KikiKari/Onboarding\` — main"
    ""
    "Erzeugt von \`abstractions/ABSTRACTIONS_MANAGER.py\`."
    ""
  )
  printf '%s\n' "${zeilen[@]}" > $ABSTRACTIONS_REPO/STATUS.md
}

main() {
  protokoll
  local prioritaet=${1:-high}
  local anzahl=${2:-40}
  local probelauf=${3:-false}
  local schluessel=${OPENROUTER_API_KEY:-}
  local zustand=$(zustand_laden)
  local inventar=$(quellen_holen)
  inventar=$(inventar_bauen "$inventar")
  local zaehler=$(uebersetzen "$inventar" "$zustand" "$prioritaet" "$anzahl" "$probelauf" "$schluessel")
  bericht_schreiben "$inventar" "$zustand" "$zaehler"
}

main "$@"
