#!/usr/bin/env bash
# abstraction-provenance: {"artifact_sha256": "3e0d3843d8fa2bd1db4b09fdffab46c8e8c4ed6469e191d08ce1b71fa48a0f84", "source_sha256": "1d99e732c8cf55678334e740a059dc0c89a67c6ac733361e0ea1ea7b4e2de14f", "target_language": "shell"}
# db_maintainer_runner.py — portiert nach shell
# Quelle: python, OpenClaw@gateway2:db_maintainer_runner.py
# Erzeugt: 2026-12-04 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# Database Maintainer Sub-Agent (Sandbox Edition)
# Geklont/modifiziert fuer Sandbox-Ausfuehrung mit find-fallback.

WORKSPACE="/workspace"
DB_DIR="$WORKSPACE/db"
BACKUP_DIR="$DB_DIR/backups"
LOG_DIR="$WORKSPACE/logs/db-maintainer"
IMPORTANT_DIR="$WORKSPACE/important"

# Verzeichnisse erstellen
mkdir -p "$BACKUP_DIR"
mkdir -p "$LOG_DIR"

# Globale Variablen
STATE_FILE="$DB_DIR/maintainer_state.json"
RETENTION_DAYS=3
LOG_FILE=""

# Hilfsfunktionen
log_file_init() {
    local today
    today=$(date +%Y-%m-%d)
    LOG_FILE="$LOG_DIR/$today.log"
}

log_msg() {
    local level="$1"
    local message="$2"
    local timestamp
    timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    local line="[$timestamp] [$level] $message"
    echo "$line"
    echo "$line" >> "$LOG_FILE"
}

log_info() { log_msg "INFO" "$1"; }
log_warn() { log_msg "WARN" "$1"; }
log_error() { log_msg "ERROR" "$1"; }

# JSON-Helper-Funktionen (ohne jq)
load_state() {
    if [[ -f "$STATE_FILE" ]]; then
        cat "$STATE_FILE"
    else
        echo '{"last_check":null,"last_backup":null,"last_tree_update":null,"file_hashes":{}}'
    fi
}

save_state() {
    local state="$1"
    echo "$state" > "$STATE_FILE"
}

get_file_hash() {
    local filepath="$1"
    if [[ -f "$filepath" && ! -L "$filepath" ]]; then
        md5sum "$filepath" 2>/dev/null | cut -d' ' -f1
    else
        echo ""
    fi
}

run_tree_command() {
    local tree_output=""
    # Versuche zuerst tree
    if command -v tree >/dev/null 2>&1; then
        tree_output=$(timeout 60 tree -a -L 6 "$WORKSPACE" 2>/dev/null) || true
        if [[ -n "$tree_output" ]]; then
            log_info "tree -a -L 6 erfolgreich"
            echo "$tree_output"
            return 0
        fi
    fi

    # Fallback: find
    log_info "tree nicht verfuegbar, verwende find-fallback"
    local find_output
    find_output=$(timeout 60 find "$WORKSPACE" -maxdepth 6 \
        -not -path '*/node_modules/*' \
        -not -path '*/.git/*' \
        -not -path '*/db/backups/*' 2>/dev/null) || true

    if [[ -z "$find_output" ]]; then
        return 1
    fi

    local lines=()
    while IFS= read -r line; do
        [[ -z "$line" ]] && continue
        local rel="${line#"$WORKSPACE"/}"
        [[ "$rel" == "$line" ]] && continue
        local depth
        depth=$(echo "$rel" | tr -cd '/' | wc -c)
        local indent=""
        local prefix=""
        if [[ $depth -gt 0 ]]; then
            prefix="├── "
            indent=$(printf '%*s' $((depth * 4)) '' | tr ' ' ' ')
        fi
        local name="${rel##*/}"
        lines+=("${indent}${prefix}${name}")
    done <<< "$(echo "$find_output" | sort)"

    printf '%s\n' "${lines[@]}"
}

update_tree_file() {
    local tree_output="$1"
    if [[ -z "$tree_output" ]]; then
        return 1
    fi

    local tree_file="$IMPORTANT_DIR/openclaw-tree.txt"
    local header="# OpenClaw Workspace Tree
# Generiert: $(date -Iseconds)
# Befehl: tree -a -L 6 $WORKSPACE (find-fallback)
# Diese Datei wird automatisch von db-maintainer aktualisiert

"
    if ! echo -e "${header}${tree_output}" > "$tree_file"; then
        log_error "Fehler beim Schreiben von openclaw-tree.txt"
        return 1
    fi
    log_info "openclaw-tree.txt aktualisiert: $tree_file"
    return 0
}

scan_documentations() {
    local docs_json="["
    local first=true
    # Finde alle .md Dateien
    while IFS= read -r -d '' md_file; do
        local s="$md_file"
        if [[ "$s" == *"db/backups"* || "$s" == *"node_modules"* || "$s" == *".openclaw/sandbox-skills"* ]]; then
            continue
        fi
        local hash
        hash=$(get_file_hash "$md_file")
        local mtime
        mtime=$(stat -c %Y "$md_file" 2>/dev/null || echo "0")
        local rel_path="${md_file#$WORKSPACE/}"
        if [[ "$first" == "true" ]]; then
            first=false
        else
            docs_json+=","
        fi
        docs_json+="{\"path\":\"$rel_path\",\"hash\":\"$hash\",\"mtime\":$mtime}"
    done < <(find "$WORKSPACE" \( -name "*.md" -o -name "**/*.md" \) -type f -print0 2>/dev/null)
    docs_json+="]"
    echo "$docs_json"
}

check_for_changes() {
    local state_json
    state_json=$(load_state)
    local current_docs_json
    current_docs_json=$(scan_documentations)

    # Extrahiere file_hashes aus state
    local old_hashes_json
    old_hashes_json=$(echo "$state_json" | grep -o '"file_hashes":{[^}]*}' | sed 's/"file_hashes"://')

    # Erstelle temp files fuer Vergleich
    local tmp_old_hashes tmp_new_hashes tmp_changes
    tmp_old_hashes=$(mktemp)
    tmp_new_hashes=$(mktemp)
    tmp_changes=$(mktemp)

    # Parse old hashes
    echo "$old_hashes_json" | tr ',' '\n' | while read -r item; do
        local path hash
        path=$(echo "$item" | grep -o '"path":"[^"]*"' | sed 's/"path":"//;s/"$//')
        hash=$(echo "$item" | grep -o '"hash":"[^"]*"' | sed 's/"hash":"//;s/"$//')
        if [[ -n "$path" && -n "$hash" ]]; then
            echo "$path $hash"
        fi
    done > "$tmp_old_hashes"

    # Parse new hashes
    echo "$current_docs_json" | tr ',' '\n' | while read -r item; do
        local path hash
        path=$(echo "$item" | grep -o '"path":"[^"]*"' | sed 's/"path":"//;s/"$//')
        hash=$(echo "$item" | grep -o '"hash":"[^"]*"' | sed 's/"hash":"//;s/"$//')
        if [[ -n "$path" && -n "$hash" ]]; then
            echo "$path $hash"
        fi
    done > "$tmp_new_hashes"

    # Vergleiche
    # NEW und CHANGED
    while read -r path hash; do
        local old_hash
        old_hash=$(grep "^$path " "$tmp_old_hashes" 2>/dev/null | awk '{print $2}')
        if [[ -z "$old_hash" ]]; then
            echo "NEW: $path" >> "$tmp_changes"
        elif [[ "$old_hash" != "$hash" ]]; then
            echo "CHANGED: $path" >> "$tmp_changes"
        fi
    done < "$tmp_new_hashes"

    # DELETED
    while read -r path hash; do
        if ! grep -q "^$path " "$tmp_new_hashes" 2>/dev/null; then
            echo "DELETED: $path" >> "$tmp_changes"
        fi
    done < "$tmp_old_hashes"

    # Ausgabe
    local changes_count
    changes_count=$(wc -l < "$tmp_changes")
    log_info "$changes_count Aenderungen gefunden:"
    head -n 10 "$tmp_changes" | while read -r line; do
        log_info "  - $line"
    done
    if [[ $changes_count -gt 10 ]]; then
        log_info "  ... und $((changes_count - 10)) weitere"
    fi

    # Aktualisiere file_hashes im state
    local new_hashes_json="{"
    local first=true
    while read -r path hash; do
        if [[ -n "$path" && -n "$hash" ]]; then
            if [[ "$first" == "true" ]]; then
                first=false
            else
                new_hashes_json+=","
            fi
            new_hashes_json+="\"$path\":\"$hash\""
        fi
    done < "$tmp_new_hashes"
    new_hashes_json+="}"

    # Rueckgabe: changes und neue hashes
    cat "$tmp_changes"
    echo "---HASHES_SEPARATOR---"
    echo "$new_hashes_json"

    rm -f "$tmp_old_hashes" "$tmp_new_hashes" "$tmp_changes"
}

update_databases() {
    local update_script="$WORKSPACE/scripts/update_docs_db.py"
    if [[ ! -f "$update_script" ]]; then
        log_warn "update_docs_db.py nicht gefunden: $update_script"
        return 1
    fi
    local result
    result=$(timeout 60 python3 "$update_script" 2>&1) || true
    local ret=$?
    if [[ $ret -eq 0 ]]; then
        log_info "docs.db aktualisiert"
        return 0
    else
        log_error "DB-Update fehlgeschlagen: $result"
        return 1
    fi
}

update_tree_db_v2() {
    local tree_script="$WORKSPACE/scripts/tree_indexer_v2.py"
    if [[ ! -f "$tree_script" ]]; then
        log_warn "tree_indexer_v2.py nicht gefunden: $tree_script"
        return 1
    fi
    local result
    result=$(timeout 120 python3 "$tree_script" 2>&1) || true
    local ret=$?
    if [[ $ret -eq 0 ]]; then
        log_info "tree.db v2 aktualisiert"
        return 0
    else
        log_error "Tree-DB v2 fehlgeschlagen: $result"
        return 1
    fi
}

create_backup() {
    local timestamp
    timestamp=$(date '+%Y-%m-%d_%H-%M')
    for db_name in docs.db tree.db; do
        local source="$DB_DIR/$db_name"
        if [[ -f "$source" ]]; then
            local backup_name="${timestamp}_${db_name}.bak"
            local backup_path="$BACKUP_DIR/$backup_name"
            cp -p "$source" "$backup_path"
            log_info "Backup erstellt: $backup_name"
        fi
    done
}

cleanup_old_backups() {
    local cutoff_date
    cutoff_date=$(date -d "-$RETENTION_DAYS days" '+%Y-%m-%d_%H-%M')
    local deleted=0
    for db_name in docs.db tree.db; do
        for backup in "$BACKUP_DIR"/*_"$db_name".bak; do
            [[ ! -f "$backup" ]] && continue
            local backup_name
            backup_name=$(basename "$backup")
            local date_str time_str backup_time
            date_str=$(echo "$backup_name" | cut -d'_' -f1)
            time_str=$(echo "$backup_name" | cut -d'_' -f2)
            backup_time="${date_str}_${time_str}"
            if [[ "$backup_time" < "$cutoff_date" ]]; then
                rm -f "$backup"
                ((deleted++)) || true
                log_info "Altes Backup geloescht: $backup_name"
            fi
        done
    done
    if [[ $deleted -eq 0 ]]; then
        log_info "Keine alten Backups zum Loeschen"
    else
        log_info "$deleted alte Backups geloescht (< 3 Tage)"
    fi
}

run_cycle() {
    log_info "============================================================"
    log_info "DB MAINTAINER CYCLE START"
    log_info "============================================================"

    local state_json
    state_json=$(load_state)

    # 1. Tree
    log_info "Fuehre tree/find aus..."
    local tree_output
    tree_output=$(run_tree_command) || true
    if [[ -n "$tree_output" ]]; then
        update_tree_file "$tree_output"
        # Aktualisiere last_tree_update im state
        state_json=$(echo "$state_json" | sed 's/"last_tree_update":null/"last_tree_update":"'"$(date -Iseconds)"'"/')
    fi

    # 2. tree.db
    log_info "Aktualisiere tree.db v2..."
    update_tree_db_v2 || true

    # 3. Changes
    log_info "Pruefe auf Dokumentations-Aenderungen..."
    local changes_and_hashes
    changes_and_hashes=$(check_for_changes)
    local changes
    changes=$(echo "$changes_and_hashes" | sed -n '1,/---HASHES_SEPARATOR---/p' | sed '/---HASHES_SEPARATOR---/d')
    local new_hashes
    new_hashes=$(echo "$changes_and_hashes" | sed -n '/---HASHES_SEPARATOR---/,$p' | sed '1d')

    if [[ -n "$changes" ]]; then
        log_info "Aktualisiere docs.db..."
        if update_databases; then
            # Aktualisiere last_check und file_hashes im state
            state_json=$(echo "$state_json" | sed 's/"last_check":null/"last_check":"'"$(date -Iseconds)"'"/')
            state_json=$(echo "$state_json" | sed 's/"file_hashes":{[^}]*}/"file_hashes":'"$new_hashes"'/')
        fi
    else
        log_info "Keine Dokumentations-Aenderungen gefunden"
    fi

    # 4. Backup
    local last_backup
    last_backup=$(echo "$state_json" | grep -o '"last_backup":"[^"]*"' | sed 's/"last_backup":"//;s/"$//')
    local do_backup=true
    if [[ -n "$last_backup" ]]; then
        local last_backup_time
        last_backup_time=$(date -d "$last_backup" +%s 2>/dev/null) || last_backup_time=0
        local now_time
        now_time=$(date +%s)
        local diff=$((now_time - last_backup_time))
        if [[ $diff -lt 3600 ]]; then
            do_backup=false
        fi
    fi

    if [[ "$do_backup" == "true" ]]; then
        log_info "Erstelle stuendliches Backup..."
        create_backup
        # Aktualisiere last_backup im state
        state_json=$(echo "$state_json" | sed 's/"last_backup":null/"last_backup":"'"$(date -Iseconds)"'"/')
        log_info "Raeume alte Backups auf (3 Tage Retention)..."
        cleanup_old_backups
    else
        log_info "Backup nicht noetig (letztes < 1h)"
    fi

    save_state "$state_json"

    log_info "============================================================"
    log_info "DB MAINTAINER CYCLE END"
    log_info "============================================================"
}

main() {
    log_file_init
    run_cycle
}

main "$@"
