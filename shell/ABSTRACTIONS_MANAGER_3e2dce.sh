#!/usr/bin/env bash
# abstraction-provenance: {"artifact_sha256": "a68597747c047dfda1ea858dce470edbc74d3022fa5c9976d25c2f2f4b9608d2", "source_sha256": "3e2dced1583229aab95dc56f3e3cfe0c2b6d405bdfb1ee630f0bd593ab520aa9", "target_language": "shell"}
# ABSTRACTIONS_MANAGER.py — portiert nach shell
# Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/ABSTRACTIONS_MANAGER.py
# Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# Script Abstractions Manager
#
# Uebersetzt Quelldateien aus KikiKari/OpenClaw, KikiKari/Projects und
# KikiKari/Onboarding in Zielsprachen und legt die Ergebnisse im
# Abstraktions-Repository ab.

WORKSPACE=${ABSTRACTIONS_WORKSPACE:-/home/openclaw/.openclaw/workspace}
ABSTRACTIONS_REPO="$WORKSPACE/git/OpenClaw-gateway1-abstractions"
QUELLEN_DIR="$WORKSPACE/git/quellen"
LOG_DIR="$WORKSPACE/logs/abstractions-manager"
STATE_FILE="$WORKSPACE/db/abstractions_state.json"
GITHUB_BENUTZER=KikiKari
MAX_BYTES=200000
VERSUCHE=3
ZEITLIMIT=240

ANZAHL=${ABSTRACTIONS_ANZAHL:-40}
PRIORITAET=""
PROBELAUF=0
NUR_VEROEFFENTLICHEN=0

declare -A ERLEDIGT=()
declare -A DATEI=()
declare -A STAMM=()
declare -A SPRACHE=()
declare -A GROESSE=()
declare -A QUELL_PFAD=()
declare -A HERKUNFT=()
declare -A PRIO=()
declare -A CSS_ONLY=()
declare -A BELEGT=()

erzeugt=0
uebersprungen=0
verworfen=0
dateien=0

mkdir -p "$LOG_DIR"
LOG_DATEI="$LOG_DIR/manager.log"

protokoll() {
    local stufe=$1
    shift
    local zeile
    zeile="$(date '+%Y-%m-%d %H:%M:%S') | $(printf '%-7s' "$stufe") | $*"
    printf '%s\n' "$zeile"
    {
        printf '%s\n' "$zeile"
        if [[ -f "$LOG_DATEI" && $(wc -c <"$LOG_DATEI") -gt 2000000 ]]; then
            for nummer in 3 2 1; do
                if [[ -f "$LOG_DATEI.$nummer" ]]; then
                    if (( nummer == 3 )); then
                        rm -f "$LOG_DATEI.$nummer"
                    else
                        mv "$LOG_DATEI.$nummer" "$LOG_DATEI.$((nummer + 1))"
                    fi
                fi
            done
            mv "$LOG_DATEI" "$LOG_DATEI.1"
        fi
    } >>"$LOG_DATEI" 2>/dev/null || :
}

fehler() {
    protokoll ERROR "$*"
}

hilfe() {
    cat <<'EOF'
Verwendung: ABSTRACTIONS_MANAGER.sh [--prioritaet high|medium|low|alle]
                                   [--anzahl N] [--probelauf]
                                   [--nur-veroeffentlichen]
EOF
}

while (($#)); do
    case $1 in
        --prioritaet)
            (($# >= 2)) || { hilfe; exit 2; }
            PRIORITAET=$2
            shift 2
            ;;
        --anzahl)
            (($# >= 2)) || { hilfe; exit 2; }
            ANZAHL=$2
            shift 2
            ;;
        --probelauf)
            PROBELAUF=1
            shift
            ;;
        --nur-veroeffentlichen)
            NUR_VEROEFFENTLICHEN=1
            shift
            ;;
        -h|--help)
            hilfe
            exit 0
            ;;
        *)
            fehler "Unbekanntes Argument: $1"
            hilfe
            exit 2
            ;;
    esac
done

[[ $ANZAHL =~ ^[0-9]+$ ]] || { fehler "--anzahl muss eine nichtnegative Zahl sein"; exit 2; }
[[ -z $PRIORITAET || $PRIORITAET =~ ^(high|medium|low|alle)$ ]] || {
    fehler "Unbekannte Prioritaet: $PRIORITAET"
    exit 2
}

if ((NUR_VEROEFFENTLICHEN)); then
    if ((PROBELAUF)); then
        fehler "--probelauf und --nur-veroeffentlichen sind nicht kombinierbar"
        exit 2
    fi
    fehler "Veroeffentlichung benoetigt das separate Publisher-Modul"
    exit 1
fi

for befehl in jq git curl sha256sum; do
    command -v "$befehl" >/dev/null 2>&1 || {
        fehler "Erforderliches Programm fehlt: $befehl"
        exit 2
    }
done

[[ -f $STATE_FILE ]] || printf '{"erledigt":{},"statistik":{}}\n' >"$STATE_FILE"
jq -e . "$STATE_FILE" >/dev/null || {
    fehler "Zustandsdatei ist unlesbar: $STATE_FILE"
    exit 1
}

zustand_speichern() {
    mkdir -p "$(dirname "$STATE_FILE")"
    local tmp
    tmp=$(mktemp "$(dirname "$STATE_FILE")/.zustand_XXXXXX")
    jq . "$STATE_FILE" >"$tmp"
    mv -f "$tmp" "$STATE_FILE"
}

dateiendung_sprache() {
    case "${1,,}" in
        pl|pm) printf perl5 ;;
        raku|rakumod) printf perl6 ;;
        rb) printf ruby ;;
        lua) printf lua ;;
        go) printf go ;;
        ps1|psm1) printf powershell ;;
        sh|bash) printf shell ;;
        tcl) printf tcl ;;
        html|htm) printf html ;;
        js|mjs|cjs) printf javascript ;;
        py) printf python ;;
        css) printf css ;;
        java) printf java ;;
        c) printf c ;;
        cpp|cc|cxx) printf cpp ;;
        php) printf php ;;
        fs|fsx) printf fsharp ;;
        *) return 1 ;;
    esac
}

ziel_erweiterung() {
    case $1 in
        javascript) printf .js ;;
        perl5) printf .pl ;;
        powershell) printf .ps1 ;;
        python) printf .py ;;
        shell) printf .sh ;;
        tcl) printf .tcl ;;
        perl6) printf .raku ;;
        ruby) printf .rb ;;
        lua) printf .lua ;;
        go) printf .go ;;
        java) printf .java ;;
        c) printf .c ;;
        cpp) printf .cpp ;;
        php) printf .php ;;
        fsharp) printf .fs ;;
        css) printf .css ;;
    esac
}

ziel_beschreibung() {
    case $1 in
        javascript) printf 'JavaScript fuer Node 20' ;;
        perl5) printf 'Perl 5 mit use strict und use warnings' ;;
        powershell) printf 'PowerShell 7' ;;
        python) printf 'Python 3.12' ;;
        shell) printf 'Bash 5 mit set -euo pipefail' ;;
        tcl) printf 'Tcl 8.6' ;;
        perl6) printf Raku ;;
        ruby) printf Ruby ;;
        lua) printf Lua ;;
        go) printf Go ;;
        java) printf Java ;;
        c) printf C ;;
        cpp) printf 'C++' ;;
        php) printf PHP ;;
        fsharp) printf 'F#' ;;
        css) printf CSS ;;
    esac
}

ziel_ist_erlaubt() {
    local quelle=$1 ziel=$2
    [[ $ziel != "$quelle" ]] || return 1
    if [[ $ziel == css ]]; then
        [[ $quelle == html ]]
    else
        return 0
    fi
}

prioritaet_fuer() {
    local rel=$1 spr=$2
    if [[ $spr == html || $spr == css ]]; then
        printf low
    elif [[ $rel == scripts/* || $rel == */scripts/* ]]; then
        printf high
    else
        printf medium
    fi
}

ausgeschlossen() {
    local rel="/$1/"
    case $rel in
        *"/node_modules/"*|*"/.git/"*|*"/__pycache__/"*|*"/dist/"*|*"/build/"*|\
        *"/vendor/"*|*"/.venv/"*|*"/site-packages/"*|*"/python-hardener-workspace/"*|\
        *"/.artifacts/"*|*"/coverage/"*|*"/.next/"*|*"/target/"*|*"/work/"*|\
        *"/backups/"*|*"/logs/"*|*"/log/"*|*"/db/"*|*"/state/"*|*"/tmp/"*|\
        *"/temp/"*|*"/cache/"*|*"/.cache/"*|*"/artifacts/"*|*"/secrets/"*|\
        *"/credentials/"*|*"/.credentials/"*|*"/private/"*|*"/.private/"*)
            return 0 ;;
    esac
    return 1
}

enthaelt_zugangsdaten() {
    local datei=$1
    grep -aEq 'sk-or-v1-[A-Za-z0-9_-]{20,}|sk-(proj-)?[A-Za-z0-9_-]{20,}|gh[opusr]_[A-Za-z0-9_]{20,}|github_pat_[A-Za-z0-9_]{20,}|ntn_[A-Za-z0-9_]{20,}|tvly-[A-Za-z0-9_-]{20,}|nvapi-[A-Za-z0-9_-]{20,}|tskey-[A-Za-z0-9_-]{20,}|xox[baprs]-[A-Za-z0-9_-]{20,}|AKIA[A-Z0-9]{16}|-----BEGIN (RSA |EC |OPENSSH )?PRIVATE KEY-----' "$datei" && return 0
    local name value
    while IFS='=' read -r name value; do
        if [[ ${name^^} == *TOKEN* || ${name^^} == *SECRET* || ${name^^} == *PASSWORD* || ${name^^} == *API_KEY* ]]; then
            if ((${#value} >= 12)) && grep -aFq -- "$value" "$datei"; then
                return 0
            fi
        fi
    done < <(env)
    return 1
}

register_tree() {
    local repo=$1 branch=$2 tree=$3
    local pfad rel ext spr hash groesse prio css
    while IFS= read -r -d '' pfad; do
        [[ -f $pfad ]] || continue
        rel=${pfad#"$tree"/}
        ausgeschlossen "$rel" && continue
        ext=${pfad##*.}
        spr=$(dateiendung_sprache "$ext") || continue
        [[ $repo != openclaw-css || $ext == html || $ext == htm ]] || continue
        groesse=$(wc -c <"$pfad")
        (( groesse > 0 )) || continue
        enthaelt_zugangsdaten "$pfad" && continue
        hash=$(sha256sum "$pfad" | awk '{print substr($1,1,16)}')
        prio=$(prioritaet_fuer "$rel" "$spr")
        css=0
        [[ $repo == openclaw-css ]] && css=1

        if [[ -z ${DATEI[$hash]+x} ]]; then
            DATEI[$hash]=${pfad##*/}
            STAMM[$hash]=${pfad##*/}
            STAMM[$hash]=${STAMM[$hash]%.*}
            SPRACHE[$hash]=$spr
            GROESSE[$hash]=$groesse
            QUELL_PFAD[$hash]=$pfad
            HERKUNFT[$hash]="$repo@$branch:$rel"
            PRIO[$hash]=$prio
            CSS_ONLY[$hash]=$css
        else
            HERKUNFT[$hash]+=$'\n'"$repo@$branch:$rel"
            [[ $css == 1 ]] || CSS_ONLY[$hash]=0
        fi
    done < <(find "$tree" -type f -print0 2>/dev/null)
}

aufraeumen() {
    [[ -n ${TMP_ROOT:-} && -d ${TMP_ROOT:-} ]] && rm -rf -- "$TMP_ROOT"
}
trap aufraeumen EXIT

TMP_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/abstractions-manager.XXXXXX")
declare -a REPOS=(OpenClaw Projects Onboarding)
for repo in "${REPOS[@]}"; do
    spiegel="$QUELLEN_DIR/$repo.git"
    mkdir -p "$QUELLEN_DIR"
    if [[ ! -d $spiegel ]]; then
        protokoll INFO "$repo wird geholt"
        git clone --mirror --filter=blob:none "https://github.com/$GITHUB_BENUTZER/$repo.git" "$spiegel" >/dev/null 2>&1 || {
            fehler "$repo: Quellspiegel konnte nicht geholt werden"
            exit 1
        }
    else
        git -C "$spiegel" remote update --prune >/dev/null 2>&1 || {
            fehler "$repo: Quellspiegel konnte nicht aktualisiert werden"
            exit 1
        }
    fi

    if [[ $repo == Projects ]]; then
        mapfile -t branches < <(git -C "$spiegel" for-each-ref --format='%(refname:short)' refs/heads)
    elif [[ $repo == OpenClaw ]]; then
        branches=(main gateway1 gateway2)
    else
        branches=(main)
    fi

    for branch in "${branches[@]}"; do
        commit=$(git -C "$spiegel" rev-parse --verify "refs/heads/$branch^{commit}" 2>/dev/null) || continue
        tree="$TMP_ROOT/${repo}_${branch//\//_}"
        mkdir -p "$tree"
        git -C "$spiegel" archive "$commit" | tar -xf - -C "$tree"
        register_tree "$repo" "$branch" "$tree"
    done
done

if [[ ${ABSTRACTIONS_EXECUTION:-gateway} == gateway ]]; then
    if [[ -d $WORKSPACE ]]; then
        register_tree workspace local "$WORKSPACE"
    fi
    if [[ -d $(dirname "$WORKSPACE") ]]; then
        register_tree openclaw-css local "$(dirname "$WORKSPACE")"
    fi
fi

if [[ -z $PRIORITAET ]]; then
    PRIORITAET=$(jq -r '.naechste_prioritaet // "high"' "$STATE_FILE")
fi
[[ $PRIORITAET =~ ^(high|medium|low|alle)$ ]] || PRIORITAET=high

declare -a SORT_KEYS=()
for hash in "${!DATEI[@]}"; do
    case ${PRIO[$hash]} in high) rang=0 ;; medium) rang=1 ;; *) rang=2 ;; esac
    SORT_KEYS+=("$rang"$'\t'"${DATEI[$hash]}"$'\t'"$hash")
done
mapfile -t SORT_KEYS < <(printf '%s\n' "${SORT_KEYS[@]}" | sort -t $'\t' -k1,1n -k2,2)
protokoll INFO "Inventar: ${#SORT_KEYS[@]} eindeutige Quelldateien"

MODEL=${ABSTRACTIONS_MODELL:-google/gemini-2.5-flash}
API_KEY=${OPENROUTER_API_KEY:-}
if ((!PROBELAUF)) && [[ -z $API_KEY ]]; then
    fehler "OPENROUTER_API_KEY fehlt"
    exit 2
fi

zielsprachen=(javascript perl5 powershell python shell tcl perl6 ruby lua go java c cpp php fsharp css)

zaehl_zeilen() {
    awk 'NF { n++ } END { print n+0 }' "$1"
}

syntax_pruefen() {
    local ziel=$1 code_datei=$2
    case $ziel in
        javascript) node --check "$code_datei" >/dev/null 2>&1 ;;
        perl5) perl -c "$code_datei" >/dev/null 2>&1 ;;
        powershell) command -v pwsh >/dev/null 2>&1 && pwsh -NoProfile -Command "\$null = [ScriptBlock]::Create((Get-Content -Raw '$code_datei'))" >/dev/null 2>&1 ;;
        shell) bash -n "$code_datei" ;;
        tcl) command -v tclsh >/dev/null 2>&1 && printf 'set f [open {%s}]; set c [read $f]; close $f; if {![info complete $c]} {exit 1}\n' "$code_datei" | tclsh ;;
        perl6) command -v raku >/dev/null 2>&1 && raku -c "$code_datei" >/dev/null 2>&1 ;;
        ruby) ruby -c "$code_datei" >/dev/null 2>&1 ;;
        lua) luac -p "$code_datei" >/dev/null 2>&1 ;;
        go) gofmt -e "$code_datei" >/dev/null 2>&1 ;;
        python) python3 -m py_compile "$code_datei" >/dev/null 2>&1 ;;
        php) php -l "$code_datei" >/dev/null 2>&1 ;;
        *) return 2 ;;
    esac
}

translate() {
    local quelle=$1 spr=$2 ziel=$3 name=$4 temp_out=$5
    local beschreibung auftrag system body response model attempt
    beschreibung=$(ziel_beschreibung "$ziel")
    system='Du portierst Quellcode zwischen Programmiersprachen.
1. Gib ausschliesslich den vollstaendigen Code der Zielsprache aus. Keine Erklaerung und keine Code-Zaeune.
2. Uebersetze die gesamte Funktionalitaet. Kein TODO und kein Platzhalter.
3. Erhalte Verhalten, Ein- und Ausgaben, Aufrufparameter und Rueckgabewerte.
4. Verwende die Mittel der Zielsprache und loese fehlende Bibliotheken mit Bordmitteln.
5. Kommentare uebernimmst du sinngemaess in der Sprache des Originals.
6. Beginne mit der passenden Shebang-Zeile.'
    case $ziel in java|c|cpp|php|fsharp|css)
        system=${system/6. Beginne mit der passenden Shebang-Zeile./6. Gib gueltigen Quelltext aus; verwende keine Shebang-Zeile.}
        ;;
    esac
    auftrag="Portiere die folgende Datei $name von $spr nach $beschreibung."
    if [[ $spr == html || $spr == css ]]; then
        if [[ $ziel == css ]]; then
            auftrag+=$'\nErzeuge ausschliesslich CSS aus den vorhandenen Stilinformationen des HTML-Dokuments. Erfinde keine Anwendungslogik.'
        else
            auftrag+=$'\nDas Original ist '"${spr^^}"$'. Erzeuge ein Programm in der Zielsprache, das dieses Dokument erzeugt und ueber einen Parameter in eine Datei schreibt; nicht bloss als Zeichenkette einbetten.'
        fi
    fi
    auftrag+=$'\n\n----- Beginn '"$name"$' -----\n'"$quelle"$'\n----- Ende '"$name"' -----'

    local models=("$MODEL")
    if [[ -n ${ABSTRACTIONS_MODELL:-} ]]; then
        models=("$ABSTRACTIONS_MODELL")
    fi
    for model in "${models[@]}"; do
        for attempt in 1 2 3; do
            body=$(jq -n --arg model "$model" --arg system "$system" --arg user "$auftrag" \
                '{model:$model,messages:[{role:"system",content:$system},{role:"user",content:$user}],temperature:0.1,max_tokens:8000}')
            response=$(curl -fsS --max-time "$ZEITLIMIT" \
                -H 'Content-Type: application/json' \
                -H "Authorization: Bearer $API_KEY" \
                -H 'HTTP-Referer: https://github.com/KikiKari/Projects' \
                -H 'X-Title: Abstractions Manager' \
                -d "$body" https://openrouter.ai/api/v1/chat/completions 2>/dev/null) || {
                    protokoll WARNING "$name -> $ziel: API-Aufruf fehlgeschlagen"
                    sleep "$((2 ** attempt))"
                    continue
                }
            if jq -e '.choices[0].message.content | strings | length > 0' >/dev/null 2>&1 <<<"$response"; then
                jq -r '.choices[0].message.content' <<<"$response" >"$temp_out"
                if head -n 1 "$temp_out" | grep -q '^```'; then
                    sed -i '1d' "$temp_out"
                    if tail -n 1 "$temp_out" | grep -q '^[[:space:]]*```'; then
                        sed -i '$d' "$temp_out"
                    fi
                fi
                if [[ $ziel =~ ^(go|java|c|cpp|fsharp|css)$ ]] && head -n 1 "$temp_out" | grep -q '^#!'; then
                    sed -i '1d' "$temp_out"
                fi
                return 0
            fi
            protokoll WARNING "$name -> $ziel: leere Antwort von $model"
            sleep "$((2 ** attempt))"
        done
    done
    return 1
}

for record in "${SORT_KEYS[@]}"; do
    IFS=$'\t' read -r rang name hash <<<"$record"
    [[ -n $hash ]] || continue
    quelle_prio=${PRIO[$hash]}
    [[ $PRIORITAET == alle || $PRIORITAET == "$quelle_prio" ]] || continue
    (( dateien < ANZAHL )) || break

    pfad=${QUELL_PFAD[$hash]}
    [[ -r $pfad ]] || continue
    groesse=${GROESSE[$hash]}
    if (( groesse > MAX_BYTES )); then
        protokoll WARNING "$name: $groesse Bytes ueberschreiten das Auftragslimit"
        verworfen=$((verworfen + 1))
        continue
    fi
    enthaelt_zugangsdaten "$pfad" && {
        protokoll WARNING "$name enthaelt Zugangsdaten und wird nicht gesendet"
        verworfen=$((verworfen + 1))
        continue
    }

    quelle=$(cat -- "$pfad")
    spr=${SPRACHE[$hash]}
    mapfile -t erledigte_ziele < <(jq -r --arg h "$hash" '.erledigt[$h][]? // empty' "$STATE_FILE")
    declare -A bereits=()
    for z in "${erledigte_ziele[@]}"; do bereits[$z]=1; done

    ziele=()
    for ziel in "${zielsprachen[@]}"; do
        ziel_ist_erlaubt "$spr" "$ziel" || continue
        [[ -z ${bereits[$ziel]+x} ]] || continue
        if [[ ${CSS_ONLY[$hash]} == 1 && $ziel != css ]]; then
            continue
        fi
        if [[ $ziel == css ]] && ! grep -Eiq '<style|style[[:space:]]*=' <<<"$quelle"; then
            continue
        fi
        ziele+=("$ziel")
    done
    ((${#ziele[@]})) || { unset bereits; continue; }

    dateien=$((dateien + 1))
    protokoll INFO "[$quelle_prio] $name ($spr, $groesse B) -> ${ziele[*]}"

    for ziel in "${ziele[@]}"; do
        if ((PROBELAUF)); then
            protokoll INFO "  $ziel: Probelauf, nichts gesendet"
            uebersprungen=$((uebersprungen + 1))
            continue
        fi

        tmp_code=$(mktemp "$TMP_ROOT/code.XXXXXX")
        if ! translate "$quelle" "$spr" "$ziel" "$name" "$tmp_code"; then
            verworfen=$((verworfen + 1))
            rm -f "$tmp_code"
            continue
        fi

        quellzeilen=$(printf '%s\n' "$quelle" | awk 'END { print NR }')
        mindestens=5
        if (( quellzeilen > 0 )); then
            mindestens=$((quellzeilen / 3))
            (( mindestens >= 2 )) || mindestens=2
            (( mindestens <= 6 )) || mindestens=6
        fi
        codezeilen=$(zaehl_zeilen "$tmp_code")
        if (( codezeilen < mindestens )); then
            protokoll WARNING "  $ziel: verworfen — zu kurz ($codezeilen statt mindestens $mindestens Zeilen)"
            verworfen=$((verworfen + 1))
            rm -f "$tmp_code"
            continue
        fi

        if grep -Eiq 'TODO: Implementiere|TODO: implement|not implemented|hier waere|Platzhalter|your code here|pass  # TODO' "$tmp_code" &&
           ! grep -Eiq 'TODO: Implementiere|TODO: implement|not implemented|hier waere|Platzhalter|your code here|pass  # TODO' <<<"$quelle"; then
            protokoll WARNING "  $ziel: verworfen — mutmasslicher Platzhalter"
            verworfen=$((verworfen + 1))
            rm -f "$tmp_code"
            continue
        fi

        if ! syntax_pruefen "$ziel" "$tmp_code"; then
            protokoll WARNING "  $ziel: verworfen — Syntaxpruefung fehlgeschlagen oder nicht verfuegbar"
            verworfen=$((verworfen + 1))
            rm -f "$tmp_code"
            continue
        fi

        endung=$(ziel_erweiterung "$ziel")
        stamm=${STAMM[$hash]}
        schluessel="$ziel/$stamm"
        if [[ -n ${BELEGT[$schluessel]+x} && ${BELEGT[$schluessel]} != "$hash" ]]; then
            stamm+="_${hash:0:6}"
        else
            BELEGT[$schluessel]=$hash
        fi
        ziel_dir="$ABSTRACTIONS_REPO/$ziel"
        mkdir -p "$ziel_dir"
        ziel_pfad="$ziel_dir/$stamm$endung"
        if [[ -e $ziel_pfad ]]; then
            stamm="${STAMM[$hash]}_${hash:0:6}"
            ziel_pfad="$ziel_dir/$stamm$endung"
            nummer=2
            while [[ -e $ziel_pfad ]]; do
                ziel_pfad="$ziel_dir/${stamm}_$nummer$endung"
                nummer=$((nummer + 1))
            done
        fi

        if [[ $ziel =~ ^(javascript|go|java|c|cpp|php|fsharp)$ ]]; then
            kommentar='//'
        elif [[ $ziel == lua ]]; then
            kommentar='--'
        elif [[ $ziel == css ]]; then
            kommentar='/*'
        else
            kommentar='#'
        fi
        herkunft_erste=${HERKUNFT[$hash]%%$'\n'*}
        datum=$(date -u '+%Y-%m-%d')
        kopf="$kommentar ${DATEI[$hash]} — portiert nach $ziel"$'\n'
        kopf+="$kommentar Quelle: $spr, $herkunft_erste"$'\n'
        kopf+="$kommentar Erzeugt: $datum durch ABSTRACTIONS_MANAGER.sh"$'\n'
        if [[ $ziel == css ]]; then
            kopf=$(printf '%s' "$kopf" | sed 's/$/ */')
        fi

        tmp_ziel=$(mktemp "$ziel_dir/.neu_XXXXXX")
        if head -n 1 "$tmp_code" | grep -q '^#!'; then
            {
                head -n 1 "$tmp_code"
                printf '%s\n' "$kopf"
                tail -n +2 "$tmp_code"
            } >"$tmp_ziel"
        elif [[ $ziel == php ]]; then
            if ! head -n 1 "$tmp_code" | grep -q '^<?php'; then
                rm -f "$tmp_code" "$tmp_ziel"
                verworfen=$((verworfen + 1))
                continue
            fi
            {
                printf '<?php\n%s\n' "$kopf"
                sed '1s/^<?php//' "$tmp_code"
            } >"$tmp_ziel"
        else
            {
                printf '%s\n' "$kopf"
                cat "$tmp_code"
            } >"$tmp_ziel"
        fi
        mv -f "$tmp_ziel" "$ziel_pfad"
        rm -f "$tmp_code"

        jq --arg h "$hash" --arg z "$ziel" \
            '.erledigt[$h] = ((.erledigt[$h] // []) + [$z] | unique)' \
            "$STATE_FILE" >"$TMP_ROOT/state.json"
        mv "$TMP_ROOT/state.json" "$STATE_FILE"
        protokoll INFO "  $ziel: ${ziel_pfad##*/} (syntax ok)"
        erzeugt=$((erzeugt + 1))
        bereits[$ziel]=1
    done
    unset bereits
done

if (( ! PROBELAUF )); then
    case $PRIORITAET in
        high) naechste=medium ;;
        medium) naechste=low ;;
        low) naechste=high ;;
        *) naechste=alle ;;
    esac
    jq --arg n "$naechste" \
        --arg zeit "$(date -u '+%Y-%m-%dT%H:%M:%SZ')" \
        --argjson dateien "$dateien" \
        --argjson erzeugt "$erzeugt" \
        --argjson verworfen "$verworfen" \
        '.naechste_prioritaet=$n |
         .statistik={letzter_lauf:$zeit,quelldateien:$dateien,erzeugt:$erzeugt,uebersprungen:0,verworfen:$verworfen}' \
        "$STATE_FILE" >"$TMP_ROOT/state.json"
    mv "$TMP_ROOT/state.json" "$STATE_FILE"
fi

if [[ -d $ABSTRACTIONS_REPO ]]; then
    {
        printf '# Script Abstractions — Status\n\n'
        printf '**Letzter Lauf:** %s UTC\n\n' "$(date -u '+%Y-%m-%d %H:%M')"
        printf 'Quelldateien werden in geeignete Zielsprachen portiert.\n\n'
        printf '## Letzter Lauf\n\n'
        printf '%s\n' "- bearbeitete Quelldateien: $dateien" \
            "- erzeugte Uebersetzungen: $erzeugt" \
            "- verworfen: $verworfen"
    } >"$ABSTRACTIONS_REPO/STATUS.md"
fi

protokoll INFO "Abgeschlossen: $erzeugt erzeugt, $verworfen verworfen, $dateien Quelldateien bearbeitet"
if ((verworfen > 0)); then
    exit 1
fi
exit 0
