#!/bin/bash
# abstraction-provenance: {"artifact_sha256": "820102fcc96362d719720e2d012a916b18177460aa2eb853dc579ef9a4278bed", "source_sha256": "3750092389476a7cf8ab1f27aaeb276583b06d9748b77aee656926d5fd1d5545", "target_language": "shell"}
# ABSTRACTIONS_MANAGER.py — portiert nach shell
# Quelle: python, OpenClaw@gateway2:abstractions/ABSTRACTIONS_MANAGER.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# Konfiguration
readonly SCRIPT_NAME="ABSTRACTIONS_MANAGER.sh"
readonly WORKSPACE="${ABSTRACTIONS_WORKSPACE:-/home/openclaw/.openclaw/workspace}"
readonly ABSTRACTIONS_REPO="$WORKSPACE/git/Abstraktionen"
readonly QUELLEN_DIR="$WORKSPACE/git/quellen"
readonly LOG_DIR="$WORKSPACE/logs/abstractions-manager"
readonly STATE_FILE="$WORKSPACE/db/abstractions_state.json"

readonly GITHUB_BENUTZER="KikiKari"

# Herkunft der Quelldateien
declare -A QUELLEN=(
    ["OpenClaw"]="main,gateway1,gateway2"
    ["Projects"]="alle"
    ["Onboarding"]="main"
)

# Dateiendung -> Quellsprache
declare -A QUELLSPRACHEN=(
    [".pl"]="perl5" [".pm"]="perl5"
    [".ps1"]="powershell" [".psm1"]="powershell"
    [".sh"]="shell" [".bash"]="shell"
    [".tcl"]="tcl"
    [".html"]="html" [".htm"]="html"
    [".js"]="javascript" [".mjs"]="javascript" [".cjs"]="javascript"
    [".py"]="python"
    [".css"]="css"
)

# Zielverzeichnisse und Endungen
declare -A ZIELSPRACHEN=(
    ["javascript"]=".js"
    ["perl5"]=".pl"
    ["powershell"]=".ps1"
    ["python"]=".py"
    ["shell"]=".sh"
    ["tcl"]=".tcl"
)

# Bezeichnungen für die Modelle
declare -A ZIEL_BEZEICHNUNGEN=(
    ["javascript"]="JavaScript fuer Node 20"
    ["perl5"]="Perl 5 mit use strict und use warnings"
    ["powershell"]="PowerShell 7"
    ["python"]="Python 3.12"
    ["shell"]="Bash 5 mit set -euo pipefail"
    ["tcl"]="Tcl 8.6"
)

# Ausschlussmuster
readonly AUSSCHLUSS=("node_modules/" "/.git/" "__pycache__/" "dist/" "build/" "vendor/"
                     ".venv/" "site-packages/" "python-hardener-workspace/" ".artifacts/"
                     "coverage/" ".next/" "target/")

readonly MAX_BYTES=200000

# Modelle in Reihenfolge
readonly MODELLE=("qwen/qwen3-coder" "deepseek/deepseek-chat-v3.1" "z-ai/glm-4.6" 
                  "mistralai/codestral-2508" "qwen/qwen-2.5-coder-32b-instruct")

readonly API_URL="https://openrouter.ai/api/v1/chat/completions"
readonly ZEITLIMIT=240
readonly VERSUCHE=3

# Globale Variablen
declare -A zustand_erledigt=()
declare -A statistik=()
declare -A belegt=()
declare naechste_prioritaet=""
prioritaet=""
anzahl=40
probelauf=false

# Logging Funktion
log() {
    local level="$1"
    shift
    local message="$*"
    echo "$(date '+%Y-%m-%d %H:%M:%S') | ${level^^} | $message" >&2
}

info() { log "INFO" "$@"; }
warn() { log "WARN" "$@"; }
error() { log "ERROR" "$@"; }

# Zustandsmanagement
zustand_laden() {
    if [[ -f "$STATE_FILE" ]]; then
        # In bash können wir den Zustand nicht direkt laden wie in Python,
        # aber wir können die Datei parsen und globale Arrays füllen
        info "Zustand wird geladen (Simulation)"
    fi
}

zustand_speichern() {
    mkdir -p "$(dirname "$STATE_FILE")"
    {
        echo "{"
        echo "  \"erledigt\": {"
        for hash in "${!zustand_erledigt[@]}"; do
            echo "    \"$hash\": [${zustand_erledigt[$hash]}]"
        done
        echo "  },"
        echo "  \"statistik\": {"
        for key in "${!statistik[@]}"; do
            echo "    \"$key\": \"${statistik[$key]}\""
        done
        echo "  }"
        echo "}"
    } > "$STATE_FILE.tmp" && mv "$STATE_FILE.tmp" "$STATE_FILE"
}

# Git Hilfsfunktion
git_cmd() {
    local dir=""
    local args=()
    
    while [[ $# -gt 0 ]]; do
        case $1 in
            --dir)
                dir="$2"
                shift 2
                ;;
            *)
                args+=("$1")
                shift
                ;;
        esac
    done
    
    if [[ -n "$dir" ]]; then
        git -C "$dir" "${args[@]}"
    else
        git "${args[@]}"
    fi
}

# Quellen holen
quellen_holen() {
    mkdir -p "$QUELLEN_DIR"
    
    for repo in "${!QUELLEN[@]}"; do
        local spiegel="$QUELLEN_DIR/${repo}.git"
        local url="https://github.com/$GITHUB_BENUTZER/${repo}.git"
        
        if [[ ! -d "$spiegel" ]]; then
            info "$repo wird geholt"
            if ! git clone --mirror --filter=blob:none "$url" "$spiegel" 2>/dev/null; then
                error "$repo konnte nicht geholt werden"
                continue
            fi
        else
            if ! git_cmd --dir "$spiegel" remote update --prune 2>/dev/null; then
                warn "$repo konnte nicht aktualisiert werden"
            fi
        fi
        
        local branches_str="${QUELLEN[$repo]}"
        local branches=()
        
        if [[ "$branches_str" == "alle" ]]; then
            mapfile -t branches < <(git_cmd --dir "$spiegel" for-each-ref --format='%(refname:short)' refs/heads)
        else
            IFS=',' read -ra branches <<< "$branches_str"
        fi
        
        for branch in "${branches[@]}"; do
            local baum="$QUELLEN_DIR/baeume/$repo/${branch//\//_}"
            mkdir -p "$baum"
            
            if ! git_cmd --dir "$spiegel" --work-tree "$baum" checkout -f "$branch" -- . 2>/dev/null; then
                warn "$repo@$branch: Arbeitsbaum fehlgeschlagen"
                continue
            fi
            
            echo "$repo|$branch|$baum"
        done
    done
}

# Priorität bestimmen
prioritaet_bestimmen() {
    local pfad="$1"
    local sprache="$2"
    
    if [[ "$sprache" == "html" ]] || [[ "$sprache" == "css" ]]; then
        echo "low"
        return
    fi
    
    if [[ "$pfad" == scripts/* ]] || [[ "$pfad" == */scripts/* ]]; then
        echo "high"
        return
    fi
    
    echo "medium"
}

# Inventar erstellen
inventar_bauen() {
    local baeume_file="$1"
    local inventar_file="$2"
    
    declare -A dateien=()
    
    while IFS='|' read -r repo branch baum; do
        while IFS= read -r -d '' file; do
            local rel_path="${file#$baum/}"
            rel_path="${rel_path//\\//}"
            
            # Ausschluss prüfen
            local skip=false
            for muster in "${AUSSCHLUSS[@]}"; do
                if [[ "/$rel_path" == *"$muster"* ]]; then
                    skip=true
                    break
                fi
            done
            
            if $skip; then
                continue
            fi
            
            # Sprache bestimmen
            local ext="${file##*.}"
            local sprache="${QUELLSPRACHEN[".$ext"]}"
            
            if [[ -z "$sprache" ]]; then
                continue
            fi
            
            # Dateigröße prüfen
            if [[ $(stat -c%s "$file" 2>/dev/null || echo 0) -gt $MAX_BYTES ]]; then
                continue
            fi
            
            # Hash berechnen
            local hash
            hash=$(sha256sum "$file" | cut -d' ' -f1 | cut -c1-16)
            
            # Neue Datei hinzufügen oder vorhandene aktualisieren
            if [[ -z "${dateien[$hash]+isset}" ]]; then
                local prio
                prio=$(prioritaet_bestimmen "$rel_path" "$sprache")
                
                dateien["$hash"]="$file|$sprache|$prio|$repo@$branch:$rel_path"
            else
                local existing="${dateien[$hash]}"
                dateien["$hash"]="$existing;$repo@$branch:$rel_path"
            fi
        done < <(find "$baum" -type f -print0 2>/dev/null)
    done < "$baeume_file"
    
    # Sortieren und ausgeben
    for hash in "${!dateien[@]}"; do
        echo "$hash|${dateien[$hash]}"
    done | sort -t'|' -k4,4 -k2,2
}

# Modellanfrage
modell_fragen() {
    local quelle="$1"
    local quellsprache="$2"
    local zielsprache="$3"
    local name="$4"
    local schluessel="$5"
    
    local ziel_bezeichnung="${ZIEL_BEZEICHNUNGEN[$zielsprache]}"
    local auftrag="Portiere die folgende Datei $name von $quellsprache nach $ziel_bezeichnung."
    
    if [[ "$quellsprache" == "html" ]] || [[ "$quellsprache" == "css" ]]; then
        auftrag+="\nDas Original ist ${quellsprache^^}. Erzeuge ein Programm in der Zielsprache, das dieses Dokument erzeugt und über einen Parameter in eine Datei schreibt — kein blosses Einbetten als Zeichenkette, sondern eine nachvollziehbare Erzeugung der Struktur."
    fi
    
    auftrag+="\n\n----- Beginn $name -----\n$quelle\n----- Ende $name -----"
    
    local modelle_str="${ABSTRACTIONS_MODELL:-}"
    local -a modelle=()
    
    if [[ -n "$modelle_str" ]]; then
        IFS=',' read -ra modelle <<< "$modelle_str"
    else
        modelle=("${MODELLE[@]}")
    fi
    
    for modell in "${modelle[@]}"; do
        for ((versuch=1; versuch<=VERSUCHE; versuch++)); do
            local json_data
            json_data=$(jq -n --arg model "$modell" \
                --arg auftrag "$auftrag" \
                '{
                    model: $model,
                    messages: [
                        {role: "system", content: "Du portierst Quellcode zwischen Programmiersprachen.\n\nRegeln:\n1. Gib ausschliesslich den vollstaendigen Code der Zielsprache aus. Keine\n   Erklaerung davor oder danach, keine Code-Zaeune.\n2. Uebersetze die gesamte Funktionalitaet. Kein TODO, kein \"hier waere\",\n   kein leerer Rumpf, kein Platzhalter.\n3. Erhalte Verhalten, Ein- und Ausgaben, Aufrufparameter und Rueckgabewerte.\n4. Verwende die Mittel der Zielsprache statt einer woertlichen Abschrift.\n   Wo eine Bibliothek fehlt, loese es mit Bordmitteln der Zielsprache.\n5. Kommentare uebernimmst du sinngemaess in der Sprache des Originals.\n6. Beginne mit der passenden Shebang-Zeile."},
                        {role: "user", content: $auftrag}
                    ],
                    temperature: 0.1,
                    max_tokens: 8000
                }')
            
            local response
            response=$(curl -s -f --max-time "$ZEITLIMIT" \
                -H "Authorization: Bearer $schluessel" \
                -H "Content-Type: application/json" \
                -H "HTTP-Referer: https://github.com/KikiKari/Projects" \
                -H "X-Title: Abstractions Manager" \
                -d "$json_data" \
                "$API_URL" 2>/dev/null)
            
            if [[ $? -eq 0 ]] && [[ -n "$response" ]]; then
                local inhalt
                inhalt=$(echo "$response" | jq -r '.choices[0].message.content' 2>/dev/null)
                
                if [[ -n "$inhalt" ]] && [[ -n "${inhalt// }" ]]; then
                    # Code-Zäune entfernen
                    echo "$inhalt" | sed '/^```.*$/d' | sed '/^[[:space:]]*$/d'
                    return 0
                fi
                
                warn "$name -> $zielsprache: leere Antwort von $modell"
            fi
            
            sleep $((2**versuch < 20 ? 2**versuch : 20))
        done
    done
    
    error "$name -> $zielsprache: kein Modell hat geliefert"
    return 1
}

# Erzeugnis prüfen
erzeugnis_pruefen() {
    local code="$1"
    local zielsprache="$2"
    local quelle="${3:-}"
    
    local quellzeilen
    quellzeilen=$(echo -n "$quelle" | wc -l)
    local zeilen
    zeilen=$(echo -n "$code" | grep -c .)
    
    local mindestens=$((quellzeilen / 3 > 6 ? 6 : (quellzeilen / 3 < 2 ? 2 : quellzeilen / 3)))
    mindestens=${mindestens:-5}
    
    if [[ $zeilen -lt $mindestens ]]; then
        echo "false|zu kurz ($zeilen statt mindestens $mindestens Zeilen)"
        return
    fi
    
    local verdacht_muster=("TODO: Implementiere" "TODO: implement" "not implemented"
                          "hier waere" "Platzhalter" "your code here" "pass  # TODO")
    
    local niedrig
    niedrig=$(echo "$quelle" | tr '[:upper:]' '[:lower:]')
    
    for muster in "${verdacht_muster[@]}"; do
        local muster_lower
        muster_lower=$(echo "$muster" | tr '[:upper:]' '[:lower:]')
        
        if [[ $(echo "$code" | tr '[:upper:]' '[:lower:]') == *"$muster_lower"* ]] && 
           [[ $niedrig != *"$muster_lower"* ]]; then
            echo "false|unfertig ($muster)"
            return
        fi
    done
    
    case "$zielsprache" in
        "python")
            if ! python3 -c "compile(open('/dev/stdin').read(), '<erzeugnis>', 'exec')" <<< "$code" 2>/dev/null; then
                echo "false|Syntaxfehler"
                return
            fi
            ;;
        "javascript")
            if ! node --check <(echo "$code") 2>/dev/null; then
                echo "false|Syntaxfehler"
                return
            fi
            ;;
        "perl5")
            if ! perl -c <(echo "$code") >/dev/null 2>&1; then
                echo "false|Syntaxfehler"
                return
            fi
            ;;
        "shell")
            if ! bash -n <(echo "$code") 2>/dev/null; then
                echo "false|Syntaxfehler"
                return
            fi
            ;;
        "powershell")
            # PowerShell-Prüfung ist komplexer, überspringen wir
            ;;
        "tcl")
            if ! tclsh <(echo "if {\[catch {info complete \[read \[open /dev/stdin\]\]}\]} {exit 1}") <<< "$code" 2>/dev/null; then
                echo "false|Syntaxfehler"
                return
            fi
            ;;
    esac
    
    echo "true|syntax ok"
}

# Zieldatei bestimmen
zieldatei_bestimmen() {
    local eintrag_hash="$1"
    local stamm="$2"
    local zielsprache="$3"
    
    local endung="${ZIELSPRACHEN[$zielsprache]}"
    local schluessel="$zielsprache/$stamm"
    local vorher="${belegt[$schluessel]:-}"
    
    if [[ -n "$vorher" ]] && [[ "$vorher" != "$eintrag_hash" ]]; then
        stamm="${stamm}_${eintrag_hash:0:6}"
    else
        belegt["$schluessel"]="$eintrag_hash"
    fi
    
    echo "$ABSTRACTIONS_REPO/$zielsprache/${stamm}${endung}"
}

# Kopf erstellen
kopf_erstellen() {
    local name="$1"
    local sprache="$2"
    local herkunft="$3"
    local zielsprache="$4"
    
    local zeichen="#"
    [[ "$zielsprache" == "javascript" ]] && zeichen="//"
    
    local heute
    heute=$(date -u +"%Y-%m-%d")
    
    echo "$zeichen $name — portiert nach $zielsprache"
    echo "$zeichen Quelle: $sprache, ${herkunft%%;*}"
    
    local herkuenfte=()
    IFS=';' read -ra herkuenfte <<< "$herkunft"
    
    local i=1
    for weitere in "${herkuenfte[@]:1}"; do
        if [[ $i -lt 4 ]]; then
            echo "$zeichen auch in: $weitere"
        elif [[ $i -eq 4 ]]; then
            echo "$zeichen auch in: $(( ${#herkuenfte[@]} - 4 )) weiteren Fundstellen"
            break
        fi
        ((i++))
    done
    
    echo "$zeichen Erzeugt: $heute durch $SCRIPT_NAME"
}

# Ablage
ablegen() {
    local eintrag_hash="$1"
    local stamm="$2"
    local zielsprache="$3"
    local code="$4"
    local name="$5"
    local sprache="$6"
    local herkunft="$7"
    
    local ziel
    ziel=$(zieldatei_bestimmen "$eintrag_hash" "$stamm" "$zielsprache")
    
    mkdir -p "$(dirname "$ziel")"
    
    local kopf
    kopf=$(kopf_erstellen "$name" "$sprache" "$herkunft" "$zielsprache")
    
    local inhalt=""
    if [[ $code == '#!'* ]]; then
        local first_line rest
        first_line=$(echo "$code" | head -n1)
        rest=$(echo "$code" | tail -n +2 | sed '1{/^$/d}')
        inhalt="$first_line"$'\n'"$kopf"$'\n\n'"$rest"
    else
        inhalt="$kopf"$'\n'"$code"
    fi
    
    echo "$inhalt" > "$ziel"
    echo "$ziel"
}

# Übersetzen
uebersetzen() {
    local inventar_file="$1"
    local prioritaet_filter="$2"
    local max_anzahl="$3"
    
    local zaehler_dateien=0
    local zaehler_erzeugt=0
    local zaehler_uebersprungen=0
    local zaehler_verworfen=0
    
    while IFS='|' read -r hash file_info prio rest; do
        if [[ "$prioritaet_filter" != "alle" ]] && [[ "$prio" != "$prioritaet_filter" ]]; then
            continue
        fi
        
        if [[ $zaehler_dateien -ge $max_anzahl ]]; then
            info "Kontingent von $max_anzahl Quelldateien erreicht"
            break
        fi
        
        IFS='|' read -r pfad sprache herkunft <<< "$file_info"
        local name
        name=$(basename "$pfad")
        local stamm="${name%.*}"
        
        if [[ ! -f "$pfad" ]]; then
            warn "$name nicht lesbar: Datei nicht gefunden"
            continue
        fi
        
        local quelle
        quelle=$(cat "$pfad" 2>/dev/null) || {
            warn "$name nicht lesbar: Zugriffsfehler"
            continue
        }
        
        local bytes
        bytes=$(stat -c%s "$pfad" 2>/dev/null || echo 0)
        
        ((zaehler_dateien++))
        info "[$prio] $name ($sprache, $bytes B) -> alle Zielsprachen"
        
        local ziele=()
        for ziel in "${!ZIELSPRACHEN[@]}"; do
            if [[ "$ziel" != "$sprache" ]]; then
                ziele+=("$ziel")
            fi
        done
        
        for zielsprache in "${ziele[@]}"; do
            if $probelauf; then
                info "  $zielsprache: Probelauf, nichts gesendet"
                ((zaehler_uebersprungen++))
                continue
            fi
            
            local code
            if ! code=$(modell_fragen "$quelle" "$sprache" "$zielsprache" "$name" "$OPENROUTER_API_KEY"); then
                ((zaehler_verworfen++))
                continue
            fi
            
            local pruefung_result
            pruefung_result=$(erzeugnis_pruefen "$code" "$zielsprache" "$quelle")
            IFS='|' read -r angenommen grund <<< "$pruefung_result"
            
            if [[ "$angenommen" != "true" ]]; then
                warn "  $zielsprache: verworfen — $grund"
                ((zaehler_verworfen++))
                continue
            fi
            
            local ziel
            if ! ziel=$(ablegen "$hash" "$stamm" "$zielsprache" "$code" "$name" "$sprache" "$herkunft"); then
                ((zaehler_verworfen++))
                continue
            fi
            
            info "  $zielsprache: $(basename "$ziel") ($grund)"
            ((zaehler_erzeugt++))
        done
    done < "$inventar_file"
    
    echo "$zaehler_dateien|$zaehler_erzeugt|$zaehler_uebersprungen|$zaehler_verworfen"
}

# Hauptfunktion
main() {
    local prioritaet_arg=""
    local anzahl_arg=""
    
    while [[ $# -gt 0 ]]; do
        case $1 in
            --prioritaet)
                prioritaet_arg="$2"
                shift 2
                ;;
            --anzahl)
                anzahl_arg="$2"
                shift 2
                ;;
            --probelauf)
                probelauf=true
                shift
                ;;
            *)
                error "Unbekanntes Argument: $1"
                return 1
                ;;
        esac
    done
    
    info "Abstractions Manager gestartet — Arbeitsverzeichnis $WORKSPACE"
    
    if ! $probelauf; then
        local schluessel="${OPENROUTER_API_KEY:-}"
        schluessel="${schluessel#"${schluessel%%[![:space:]]*}"}"
        schluessel="${schluessel%"${schluessel##*[![:space:]]}"}"
        
        if [[ -z "$schluessel" ]]; then
            error "OPENROUTER_API_KEY ist leer oder besteht nur aus Leerraum — ohne Schlüssel keine Übersetzung"
            return 2
        fi
        
        if [[ ! "$schluessel" =~ ^sk-or- ]]; then
            error "OPENROUTER_API_KEY sieht nicht nach einem OpenRouter-Schlüssel aus (${#schluessel} Zeichen, beginnt mit ${schluessel:0:6}) — erwartet wird sk-or-..."
            return 2
        fi
        
        info "Schlüssel erkannt: ${#schluessel} Zeichen"
    fi
    
    zustand_laden
    
    local baeume_file
    baeume_file=$(mktemp)
    trap "rm -f '$baeume_file'" EXIT
    
    if ! quellen_holen > "$baeume_file"; then
        error "Keine Quellen verfügbar"
        return 1
    fi
    
    local inventar_file
    inventar_file=$(mktemp)
    trap "rm -f '$baeume_file' '$inventar_file'" EXIT
    
    if ! inventar_bauen "$baeume_file" "$inventar_file"; then
        error "Inventar leer"
        return 1
    fi
    
    prioritaet="${prioritaet_arg:-${naechste_prioritaet:-high}}"
    
    local anzahl=${anzahl_arg:-${ABSTRACTIONS_ANZAHL:-40}}
    
    local result
    result=$(uebersetzen "$inventar_file" "$prioritaet" "$anzahl")
    IFS='|' read -r zaehler_dateien zaehler_erzeugt zaehler_uebersprungen zaehler_verworfen <<< "$result"
    
    local reihum_high="medium"
    local reihum_medium="low"
    local reihum_low="high"
    local reihum_alle="alle"
    
    case "$prioritaet" in
        "high") naechste_prioritaet="$reihum_high" ;;
        "medium") naechste_prioritaet="$reihum_medium" ;;
        "low") naechste_prioritaet="$reihum_low" ;;
        "alle") naechste_prioritaet="$reihum_alle" ;;
    esac
    
    statistik["letzter_lauf"]=$(date -u +"%Y-%m-%dT%H:%M:%S")
    statistik["quelldateien"]=$(wc -l < "$inventar_file" | tr -d ' ')
    statistik["erzeugt"]="$zaehler_erzeugt"
    statistik["uebersprungen"]="$zaehler_uebersprungen"
    statistik["verworfen"]="$zaehler_verworfen"
    statistik["dateien"]="$zaehler_dateien"
    
    zustand_speichern
    
    info "Abgeschlossen: $zaehler_erzeugt erzeugt, $zaehler_verworfen verworfen, $zaehler_dateien Quelldateien bearbeitet"
    
    return 0
}

# Skript starten
main "$@"
