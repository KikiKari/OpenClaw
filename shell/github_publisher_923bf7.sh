#!/usr/bin/env bash
# abstraction-provenance: {"artifact_sha256": "f30a1d38c8ee19bd63f1988dbdd9aac2d34b56548dadd706d0e281e6d7a1a042", "source_sha256": "923bf738b8c9f14c94d67aa34e68042fd1e5d1a5fac0b6c318ef83a0b6dbeb0d", "target_language": "shell"}
# github_publisher.py — portiert nach shell
# Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/github_publisher.py
# Erzeugt: 2026-11-30 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# Konstanten
readonly LANGUAGES=("perl5" "powershell" "perl6" "tcl" "javascript" "ruby" "python" "lua" "shell" "go" "java" "c" "cpp" "php" "fsharp" "css")
readonly GITHUB_API_URL="https://api.github.com/repos/KikiKari/OpenClaw"

# Globale Variablen
declare -A STATE
declare -a OBSERVER_COMMIT_OUTBOX=()
declare -A OBSERVER_UNCERTAIN_PUBLICATIONS=()
declare -A AUSSTEHENDE_VEROEFFENTLICHUNGEN=()

# Hilfsfunktionen
log() {
    echo >&2 "$@"
}

die() {
    log "$@"
    exit 1
}

# Prüft ob ein Element in einem Array existiert
array_contains() {
    local element="$1"
    shift
    local array=("$@")
    for item in "${array[@]}"; do
        [[ "$item" == "$element" ]] && return 0
    done
    return 1
}

# Berechnet SHA256 Hash einer Datei
sha256_file() {
    local file="$1"
    if command -v sha256sum >/dev/null 2>&1; then
        sha256sum "$file" | cut -d' ' -f1
    elif command -v shasum >/dev/null 2>&1; then
        shasum -a 256 "$file" | cut -d' ' -f1
    else
        die "Kein SHA256 Tool gefunden"
    fi
}

# Base64 kodieren
base64_encode() {
    if command -v base64 >/dev/null 2>&1; then
        base64 -w0 2>/dev/null || base64
    else
        die "Base64 nicht verfügbar"
    fi
}

# HTTP-Anfrage senden
http_request() {
    local method="$1"
    local url="$2"
    local headers="$3"
    local data="${4:-}"
    
    local curl_args=(-s -f -L --max-time 60)
    
    # Header hinzufügen
    IFS=$'\n' read -rd '' -a header_array <<<"${headers}"$'\0'
    for header in "${header_array[@]}"; do
        curl_args+=(-H "$header")
    done
    
    # Methode setzen
    case "$method" in
        GET) ;;
        PUT) curl_args+=(-X PUT -d "$data") ;;
        POST) curl_args+=(-X POST -d "$data") ;;
        *) die "Nicht unterstützte Methode: $method" ;;
    esac
    
    curl "${curl_args[@]}" "$url" 2>/dev/null || return 1
}

# Replay commit receipts ohne Provider-Credentials zu exposen
flush_observer_outbox() {
    local save_function="${1:-}"
    
    if [[ ${#OBSERVER_COMMIT_OUTBOX[@]} -eq 0 ]]; then
        return 0
    fi
    
    # In echter Implementierung würde hier das Python-Modul geladen werden
    # Da wir nur Bash haben, simulieren wir das Verhalten
    
    while [[ ${#OBSERVER_COMMIT_OUTBOX[@]} -gt 0 ]]; do
        local commit="${OBSERVER_COMMIT_OUTBOX[0]}"
        # Entferne das erste Element
        OBSERVER_COMMIT_OUTBOX=("${OBSERVER_COMMIT_OUTBOX[@]:1}")
        
        if [[ -n "$save_function" ]]; then
            "$save_function"
        fi
    done
    
    return 0
}

# Speichere Publication Commit
remember_publication() {
    local response_json="$1"
    local save_function="${2:-}"
    
    # Extrahiere SHA aus JSON Antwort
    local sha=""
    if [[ "$response_json" =~ \"sha\"[[:space:]]*:[[:space:]]*\"([a-f0-9]{40})\" ]]; then
        sha="${BASH_REMATCH[1]}"
    fi
    
    if [[ -z "$sha" ]] || ! [[ "$sha" =~ ^[a-f0-9]{40}$ ]]; then
        die "Fehlender Publication Commit"
    fi
    
    # Prüfe ob SHA bereits in der Liste ist
    local found=false
    for existing_sha in "${OBSERVER_COMMIT_OUTBOX[@]}"; do
        if [[ "$existing_sha" == "$sha" ]]; then
            found=true
            break
        fi
    done
    
    if [[ "$found" == false ]]; then
        OBSERVER_COMMIT_OUTBOX+=("$sha")
        if [[ -n "$save_function" ]]; then
            "$save_function"
        fi
    fi
    
    flush_observer_outbox "$save_function"
}

# Stelle unsichere Publications wieder her
reconcile_uncertain() {
    local token="$1"
    local save_function="${2:-}"
    
    if [[ ${#OBSERVER_UNCERTAIN_PUBLICATIONS[@]} -eq 0 ]]; then
        return 0
    fi
    
    local base_url="$GITHUB_API_URL"
    local headers="Authorization: Bearer $token"$'\n'"Accept: application/vnd.github+json"$'\n'"X-GitHub-Api-Version: 2022-11-28"$'\n'"User-Agent: abstractions-manager"
    
    # Kopie des Arrays erstellen, da wir während der Iteration löschen
    local temp_names=("${!OBSERVER_UNCERTAIN_PUBLICATIONS[@]}")
    
    for name in "${temp_names[@]}"; do
        local digest="${OBSERVER_UNCERTAIN_PUBLICATIONS[$name]}"
        
        # Überspringe wenn Eintrag nicht mehr existiert
        if [[ -z "${OBSERVER_UNCERTAIN_PUBLICATIONS[$name]:-}" ]]; then
            continue
        fi
        
        # Versuche Commit zu finden
        local query_params="sha=gateway1-abstractions&path=$(printf '%s' "$name" | sed 's/ /%20/g')&per_page=1"
        local commits_json
        commits_json=$(http_request "GET" "$base_url/commits?$query_params" "$headers") || continue
        
        # Prüfe ob Commits vorhanden sind
        if ! echo "$commits_json" | grep -q '"sha"'; then
            continue
        fi
        
        # Extrahiere SHA
        local sha=""
        if echo "$commits_json" | grep -qE '"sha"[[:space:]]*:[[:space:]]*"([a-f0-9]{40})"'; then
            sha=$(echo "$commits_json" | sed -n 's/.*"sha"[[:space:]]*:[[:space:]]*"\([a-f0-9]\{40\}\)".*/\1/p' | head -n1)
        fi
        
        if [[ -z "$sha" ]] || ! [[ "$sha" =~ ^[a-f0-9]{40}$ ]]; then
            continue
        fi
        
        # Hole Content
        local encoded_name
        encoded_name=$(printf '%s' "$name" | sed 's/ /%20/g')
        local content_url="$base_url/contents/$encoded_name?ref=$sha"
        local content_json
        content_json=$(http_request "GET" "$content_url" "$headers") || continue
        
        # Prüfe Encoding
        if ! echo "$content_json" | grep -q '"encoding"[[:space:]]*:[[:space:]]*"base64"'; then
            continue
        fi
        
        # Extrahiere Content
        local content_b64=""
        if echo "$content_json" | grep -qE '"content"[[:space:]]*:[[:space:]]*"([^"]*)"'; then
            content_b64=$(echo "$content_json" | sed -n 's/.*"content"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p')
        fi
        
        if [[ -z "$content_b64" ]]; then
            continue
        fi
        
        # Dekodiere und prüfe Hash
        local content_decoded
        content_decoded=$(echo "$content_b64" | base64 -d 2>/dev/null | sha256_file /dev/stdin) || continue
        
        if [[ "$content_decoded" != "$digest" ]]; then
            continue
        fi
        
        # Speichere Publication
        remember_publication "{\"commit\":{\"sha\":\"$sha\"}}" "$save_function"
        
        # Entferne aus unsicheren Publications
        unset "OBSERVER_UNCERTAIN_PUBLICATIONS[$name]"
        if [[ -n "$save_function" ]]; then
            "$save_function"
        fi
    done
}

# Markiere unsichere Publication
mark_uncertain() {
    local name="$1"
    local digest="$2"
    local save_function="${3:-}"
    
    if [[ -n "${OBSERVER_UNCERTAIN_PUBLICATIONS[$name]:-}" ]] && [[ "${OBSERVER_UNCERTAIN_PUBLICATIONS[$name]}" != "$digest" ]]; then
        die "Vorheriges Publication Resultat bleibt unbekannt"
    fi
    
    OBSERVER_UNCERTAIN_PUBLICATIONS["$name"]="$digest"
    
    if [[ -n "$save_function" ]]; then
        "$save_function"
    fi
}

# Lösche unsichere Publication
clear_uncertain() {
    local name="$1"
    local save_function="${2:-}"
    
    unset "OBSERVER_UNCERTAIN_PUBLICATIONS[$name]"
    
    if [[ -n "$save_function" ]]; then
        "$save_function"
    fi
}

# Synchronisiere Checkout
synchronize_checkout() {
    local root="$1"
    local remote="${2:-https://github.com/KikiKari/OpenClaw.git}"
    local branch="${3:-gateway1-abstractions}"
    
    # Prüfe Root-Verzeichnis
    [[ -d "$root" ]] || die "Root-Verzeichnis existiert nicht: $root"
    
    # Erstelle temporäres Verzeichnis
    local tmp_dir
    tmp_dir=$(mktemp -d) || die "Konnte temporäres Verzeichnis nicht erstellen"
    trap 'rm -rf "$tmp_dir"' EXIT
    
    local snapshot="$tmp_dir/repo"
    
    # Klone Repository
    git clone --quiet --depth=1 --single-branch --branch "$branch" -- "$remote" "$snapshot" >/dev/null 2>&1 || die "Git clone fehlgeschlagen"
    
    # Hole Revision
    local revision
    revision=$(git -C "$snapshot" rev-parse HEAD 2>/dev/null) || die "Konnte Revision nicht bestimmen"
    revision=$(echo "$revision" | tr -d '\n\r ')
    
    # Initialisiere Zähler
    declare -A counts
    
    # Prozessiere jede Sprache
    for language in "${LANGUAGES[@]}"; do
        local source="$snapshot/$language"
        local target="$root/$language"
        
        # Prüfe auf Symlinks
        if [[ -L "$source" ]] || [[ -L "$target" ]]; then
            die "Sprachverzeichnis ist ein Symlink"
        fi
        
        # Erstelle Zielverzeichnis
        mkdir -p "$target"
        
        # Sammle bekannte Dateihashes
        declare -A known_hashes=()
        if [[ -d "$target" ]]; then
            for file in "$target"/*; do
                [[ -f "$file" ]] && [[ ! -L "$file" ]] || continue
                local hash
                hash=$(sha256_file "$file")
                known_hashes["$hash"]=1
            done
        fi
        
        # Zähle Dateien
        local file_count=0
        
        # Kopiere neue Dateien
        if [[ -d "$source" ]]; then
            for item in "$source"/*; do
                [[ -f "$item" ]] && [[ ! -L "$item" ]] || continue
                
                local data_hash
                data_hash=$(sha256_file "$item")
                
                # Überspringe bekannte Dateien
                if [[ -n "${known_hashes[$data_hash]:-}" ]]; then
                    continue
                fi
                
                local filename
                filename=$(basename "$item")
                local destination="$target/$filename"
                
                # Prüfe ob Destination existiert
                if [[ -e "$destination" ]] || [[ -L "$destination" ]]; then
                    # Erstelle alternativen Namen mit Hash
                    local basename_no_ext="${filename%.*}"
                    local ext="${filename##*.}"
                    if [[ "$basename_no_ext" == "$ext" ]]; then
                        ext=""
                    else
                        ext=".$ext"
                    fi
                    destination="$target/${basename_no_ext}__pool_${data_hash}${ext}"
                fi
                
                # Kopiere Datei
                cp "$item" "$destination" || die "Konnte Datei nicht kopieren: $item"
                
                # Aktualisiere bekannte Hashes
                known_hashes["$data_hash"]=1
                ((file_count++))
            done
        fi
        
        counts["$language"]=$file_count
    done
    
    # Rückgabe der Revision und Zähler
    echo "$revision"
    
    # Gebe Zähler als JSON-ähnlichen String zurück
    local count_string=""
    for lang in "${LANGUAGES[@]}"; do
        count_string+="\"$lang\":${counts[$lang]},"
    done
    count_string="{${count_string%,}}"
    echo "$count_string"
}

# Aktualisiere Status-Zähler
update_status_counts() {
    local path="$1"
    local revision="$2"
    local counts_json="$3"
    
    # Wandle JSON in Bash-Array um
    declare -A counts=()
    local lang_name
    local lang_count
    while IFS=':' read -r lang_name lang_count; do
        lang_name=${lang_name//\"/}
        lang_count=${lang_count//,/}
        counts["$lang_name"]="$lang_count"
    done < <(echo "$counts_json" | sed 's/[{}]//g' | tr ',' '\n')
    
    # Lese Dateiinhalt
    local text
    text=$(cat "$path") || die "Konnte Datei nicht lesen: $path"
    
    # Erstelle neue Zeilen
    local rows=()
    rows+=("## Bestand")
    rows+=("")
    rows+=("GitHub-Stand: \`$revision\`")
    rows+=("")
    rows+=("| Zielsprache | Dateien |")
    rows+=("|---|---:|")
    
    local total=0
    for language in "${LANGUAGES[@]}"; do
        local count="${counts[$language]:-0}"
        rows+=("| $language | $count |")
        ((total += count))
    done
    
    rows+=("| **gesamt** | **$total** |")
    rows+=("")
    
    # Ersetze den Bestandsabschnitt
    local new_content=""
    local in_inventory=false
    local replaced=false
    
    while IFS= read -r line; do
        if [[ "$line" == "## Bestand" ]]; then
            in_inventory=true
            # Füge neue Zeilen hinzu
            printf '%s\n' "${rows[@]}"
            replaced=true
            continue
        fi
        
        if [[ "$in_inventory" == true ]] && [[ "$line" =~ ^##\ (Geladene\ )?Quellen ]]; then
            in_inventory=false
            echo "$line"
            continue
        fi
        
        if [[ "$in_inventory" == false ]]; then
            echo "$line"
        fi
    done <<< "$text" > "$path.tmp" || die "Konnte temporäre Datei nicht schreiben"
    
    if [[ "$replaced" == false ]]; then
        die "Status Inventory Abschnitt fehlt"
    fi
    
    mv "$path.tmp" "$path" || die "Konnte Datei nicht aktualisieren"
}

# Queue Artifact
queue_artifact() {
    local state_ref="$1"
    local root="$2"
    local path="$3"
    
    # Prüfe auf Symlink
    if [[ -L "$path" ]]; then
        die "Artifact darf kein Symlink sein"
    fi
    
    # Prüfe relativen Pfad
    local relative
    relative=$(realpath --relative-to="$root" "$path" 2>/dev/null) || die "Konnte relativen Pfad nicht bestimmen"
    
    # Prüfe ob im richtigen Verzeichnis
    if [[ "$relative" != "STATUS.md" ]]; then
        if [[ -z "${relative%%/*}" ]] && ! array_contains "${relative%%/*}" "${LANGUAGES[@]}"; then
            die "Artifact ist außerhalb eines Sprachverzeichnisses"
        fi
    fi
    
    # Berechne Hash
    local hash
    hash=$(sha256_file "$path")
    
    # Speichere in State
    eval "$state_ref['_ausstehende_veroeffentlichungen'][\"$relative\"]=\"$hash\""
}

# Publish Pending
publish_pending() {
    local root="$1"
    local state_ref="$2"
    local save_function="$3"
    local token="$4"
    local sync_function="${5:-}"
    
    # Flush Observer Outbox
    flush_observer_outbox "$save_function"
    
    # Prüfe auf ausstehende Publications
    local has_pending=false
    local has_uncertain=false
    
    # Prüfe normale Queue
    if [[ ${#AUSSTEHENDE_VEROEFFENTLICHUNGEN[@]} -gt 0 ]]; then
        has_pending=true
    fi
    
    # Prüfe unsichere Publications
    if [[ ${#OBSERVER_UNCERTAIN_PUBLICATIONS[@]} -gt 0 ]]; then
        has_uncertain=true
    fi
    
    if [[ "$has_pending" == false ]] && [[ -z "$sync_function" ]] && [[ "$has_uncertain" == false ]]; then
        return 0
    fi
    
    # Prüfe Token
    if [[ -z "$token" ]] || [[ -z "${token//[[:space:]]/}" ]]; then
        return 1
    fi
    
    # Header vorbereiten
    local headers="Authorization: Bearer ${token//[[:space:]]/}"$'\n'"Accept: application/vnd.github+json"$'\n'"X-GitHub-Api-Version: 2022-11-28"$'\n'"User-Agent: abstractions-manager"
    
    # Reconcile unsichere Publications
    reconcile_uncertain "$token" "$save_function"
    
    local success=true
    local synced=false
    
    # Sortiere Einträge - STATUS.md zuletzt
    local sorted_entries=()
    local status_entry=""
    
    for name in "${!AUSSTEHENDE_VEROEFFENTLICHUNGEN[@]}"; do
        if [[ "$name" == "STATUS.md" ]]; then
            status_entry="$name:${AUSSTEHENDE_VEROEFFENTLICHUNGEN[$name]}"
        else
            sorted_entries+=("$name:${AUSSTEHENDE_VEROEFFENTLICHUNGEN[$name]}")
        fi
    done
    
    # Füge STATUS.md am Ende hinzu
    if [[ -n "$status_entry" ]]; then
        sorted_entries+=("$status_entry")
    fi
    
    # Prozessiere Einträge
    for entry in "${sorted_entries[@]}"; do
        local name="${entry%%:*}"
        local expected="${entry#*:}"
        
        # Prüfe Pfad
        local full_path="$root/$name"
        if [[ -L "$full_path" ]]; then
            log "Ungültiger queued path: $full_path"
            success=false
            continue
        fi
        
        # Prüfe relativen Pfad
        local resolved_path
        resolved_path=$(realpath "$full_path" 2>/dev/null) || {
            log "Konnte Pfad nicht auflösen: $full_path"
            success=false
            continue
        }
        
        local relative_check
        relative_check=$(realpath --relative-to="$root" "$resolved_path" 2>/dev/null) || {
            log "Relativer Pfad ungültig: $resolved_path"
            success=false
            continue
        }
        
        if [[ "$relative_check" != "$name" ]]; then
            log "Invalid queued path: $name"
            success=false
            continue
        fi
        
        # Prüfe Dateiinhalt
        local current_hash
        current_hash=$(sha256_file "$full_path")
        if [[ "$current_hash" != "$expected" ]]; then
            log "Queued artifact changed: $name"
            success=false
            continue
        fi
        
        # Spezielle Behandlung für STATUS.md
        if [[ "$name" == "STATUS.md" ]] && [[ -n "$sync_function" ]]; then
            if [[ "$success" == false ]]; then
                log "Artifact publication incomplete"
                success=false
                continue
            fi
            
            # Sync durchführen
            local sync_result
            sync_result=$("$sync_function" "$root")
            local revision="${sync_result%%$'\n'*}"
            local counts_json="${sync_result#*$'\n'}"
            
            synced=true
            
            # Update Status Counts
            update_status_counts "$full_path" "$revision" "$counts_json"
            
            # Neuen Hash berechnen
            current_hash=$(sha256_file "$full_path")
            expected="$current_hash"
            AUSSTEHENDE_VEROEFFENTLICHUNGEN["$name"]="$expected"
            
            if [[ -n "$save_function" ]]; then
                "$save_function"
            fi
        fi
        
        # Lookup Funktion
        lookup() {
            local remote_name="$1"
            local encoded_name
            encoded_name=$(printf '%s' "$remote_name" | sed 's/ /%20/g')
            local endpoint="$GITHUB_API_URL/contents/$encoded_name"
            local url="$endpoint?ref=gateway1-abstractions"
            
            local response
            response=$(http_request "GET" "$url" "$headers" 2>/dev/null) || {
                echo "$endpoint"$'\n'"null"
                return 0
            }
            
            echo "$endpoint"$'\n'"$response"
        }
        
        # Same Funktion
        same() {
            local existing_json="$1"
            local file_data="$2"
            
            # Prüfe Encoding
            if ! echo "$existing_json" | grep -q '"encoding"[[:space:]]*:[[:space:]]*"base64"'; then
                return 1
            fi
            
            # Extrahiere Content
            local content_b64=""
            if echo "$existing_json" | grep -qE '"content"[[:space:]]*:[[:space:]]*"([^"]*)"'; then
                content_b64=$(echo "$existing_json" | sed -n 's/.*"content"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p')
            fi
            
            if [[ -z "$content_b64" ]]; then
                return 1
            fi
            
            # Dekodiere und vergleiche
            local decoded_content
            decoded_content=$(echo "$content_b64" | base64 -d 2>/dev/null) || return 1
            
            local original_hash
            original_hash=$(echo -n "$decoded_content" | sha256_file /dev/stdin)
            
            local file_hash
            file_hash=$(echo -n "$file_data" | sha256_file /dev/stdin)
            
            [[ "$original_hash" == "$file_hash" ]]
        }
        
        # Hole existierende Datei
        local lookup_result
        lookup_result=$(lookup "$name")
        local endpoint="${lookup_result%%$'\n'*}"
        local existing_json="${lookup_result#*$'\n'}"
        
        # Prüfe ob Datei existiert und gleich ist
        local file_content
        file_content=$(cat "$full_path")
        
        if [[ "$name" == "STATUS.md" ]] && [[ "$existing_json" != "null" ]] && ! same "$existing_json" "$file_content"; then
            # Extrahiere SHA
            local sha=""
            if echo "$existing_json" | grep -qE '"sha"[[:space:]]*:[[:space:]]*"([^"]*)"'; then
                sha=$(echo "$existing_json" | sed -n 's/.*"sha"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p')
            fi
            
            if [[ -z "$sha" ]]; then
                log "Missing remote status version"
                success=false
                continue
            fi
            
            # Update Status Datei
            local encoded_content
            encoded_content=$(echo -n "$file_content" | base64_encode)
            
            local body="{\"message\":\"Update abstraction status\",\"branch\":\"gateway1-abstractions\",\"content\":\"$encoded_content\",\"sha\":\"$sha\"}"
            
            mark_uncertain "$name" "$expected" "$save_function"
            
            local receipt_json
            receipt_json=$(http_request "PUT" "$endpoint" "$headers" "$body" 2>/dev/null) || {
                log "Konnte Status nicht updaten"
                success=false
                continue
            }
            
            remember_publication "$receipt_json" "$save_function"
            clear_uncertain "$name" "$save_function"
        elif [[ "$existing_json" != "null" ]] && ! same "$existing_json" "$file_content"; then
            # Konflikt - erstelle alternative Datei
            local candidate_basename
            candidate_basename=$(basename "$name")
            local candidate_stem="${candidate_basename%.*}"
            local candidate_ext="${candidate_basename##*.}"
            if [[ "$candidate_stem" == "$candidate_ext" ]]; then
                candidate_ext=""
            else
                candidate_ext=".$candidate_ext"
            fi
            
            local alternate="${candidate_stem}_${expected:0:12}${candidate_ext}"
            
            # Prüfe alternativen Namen
            local alt_lookup_result
            alt_lookup_result=$(lookup "$alternate")
            local alt_existing_json="${alt_lookup_result#*$'\n'}"
            
            if [[ "$alt_existing_json" != "null" ]] && ! same "$alt_existing_json" "$file_content"; then
                log "Remote artifact conflict"
                success=false
                continue
            fi
        fi
        
        # Wenn Datei nicht existiert, veröffentliche sie
        if [[ "$existing_json" == "null" ]]; then
            local published_name
            published_name=$(echo "$endpoint" | sed 's|.*/contents/||')
            published_name=$(printf '%b' "${published_name//%/\\x}") # URL decode
            
            local encoded_content
            encoded_content=$(echo -n "$file_content" | base64_encode)
            
            local body="{\"message\":\"Publish script abstraction\",\"branch\":\"gateway1-abstractions\",\"content\":\"$encoded_content\"}"
            
            mark_uncertain "$published_name" "$expected" "$save_function"
            
            local receipt_json
            receipt_json=$(http_request "PUT" "$endpoint" "$headers" "$body" 2>/dev/null) || {
                log "Konnte Datei nicht veröffentlichen: $name"
                success=false
                continue
            }
            
            remember_publication "$receipt_json" "$save_function"
            clear_uncertain "$published_name" "$save_function"
        fi
        
        # Entferne aus Queue
        unset "AUSSTEHENDE_VEROEFFENTLICHUNGEN[$name]"
        if [[ -n "$save_function" ]]; then
            "$save_function"
        fi
    done
    
    # Sync falls noch nicht geschehen
    if [[ -n "$sync_function" ]] && [[ "$synced" == false ]]; then
        if ! "$sync_function" "$root" >/dev/null 2>&1; then
            success=false
        fi
    fi
    
    [[ "$success" == true ]]
}

# Main-Funktion (wird ausgeführt wenn Skript direkt aufgerufen wird)
main() {
    # Beispiel für die Verwendung der Funktionen
    log "Github Publisher Bash Implementation"
    log "Dieses Skript stellt Funktionen zur Verfügung, aber sollte als Library verwendet werden."
    
    # Beispielaufrufe:
    # synchronize_checkout "/pfad/zum/root"
    # publish_pending "/pfad/zum/root" "STATE_VAR" "save_function" "TOKEN"
}

# Wenn das Skript direkt ausgeführt wird
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    main "$@"
fi
