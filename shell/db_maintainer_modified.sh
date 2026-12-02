#!/usr/bin/env bash
# abstraction-provenance: {"artifact_sha256": "66256beaeb414c3c7893610045f613346b126ebb10e1eb25cbd55312e07e3607", "source_sha256": "28dc4d8a4fae9b52f4c819847295d39a8cb5619addbeacc425d2c9f4a32fa1c9", "target_language": "shell"}
# db_maintainer_modified.py — portiert nach shell
# Quelle: python, OpenClaw@gateway2:db_maintainer_modified.py
# auch in: OpenClaw@gateway2:db_maintainer_fixed.py
# auch in: OpenClaw@gateway2:skills/db-maintainer/scripts/db_maintainer.py
# Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# Database Maintainer Sub-Agent
# Automated database maintenance with 30min checks, hourly backups (3 days retention),
# band tree command execution for important/openclaw-tree.txt

WORKSPACE="/home/openclaw/.openclaw/workspace"
DB_DIR="$WORKSPACE/db"
BACKUP_DIR="$DB_DIR/backups"
LOG_DIR="$WORKSPACE/logs/db-maintainer"
IMPORTANT_DIR="$WORKSPACE/important"

# Verzeichnisse erstellen
mkdir -p "$BACKUP_DIR"
mkdir -p "$LOG_DIR"

# Globale Variablen
RETENTION_DAYS=3
STATE_FILE="$DB_DIR/maintainer_state.json"
LOG_FILE=""

# Hilfsfunktionen
log_file() {
    local today
    today=$(date +%Y-%m-%d)
    LOG_FILE="$LOG_DIR/$today.log"
}

log() {
    local level="$1"
    local message="$2"
    local timestamp
    timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    local line="[$timestamp] [$level] $message"
    echo "$line"
    log_file
    echo "$line" >> "$LOG_FILE"
}

log_info() { log "INFO" "$1"; }
log_warn() { log "WARN" "$1"; }
log_error() { log "ERROR" "$1"; }

get_file_hash() {
    local filepath="$1"
    if [[ -f "$filepath" ]]; then
        md5sum "$filepath" 2>/dev/null | awk '{print $1}'
    else
        echo ""
    fi
}

load_state() {
    if [[ -f "$STATE_FILE" ]]; then
        cat "$STATE_FILE"
    else
        echo '{"last_check": null, "last_backup": null, "last_tree_update": null, "file_hashes": {}}'
    fi
}

save_state() {
    local state="$1"
    echo "$state" > "$STATE_FILE"
}

run_tree_command() {
    local tree_output
    if tree_output=$(tree -a -L 6 "$WORKSPACE" 2>&1); then
        log_info "tree -a -L 6 erfolgreich ausgeführt"
        echo "$tree_output"
    else
        log_error "tree command fehlgeschlagen: $tree_output"
        return 1
    fi
}

update_tree_file() {
    local tree_output="$1"
    if [[ -z "$tree_output" ]]; then
        return 1
    fi

    local tree_file="$IMPORTANT_DIR/openclaw-tree.txt"
    local header="# OpenClaw Workspace Tree
# Generiert: $(date -Iseconds)
# Befehl: tree -a -L 6 $WORKSPACE
# Diese Datei wird automatisch von db-maintainer aktualisiert

"

    if echo -e "$header$tree_output" > "$tree_file"; then
        log_info "openclaw-tree.txt aktualisiert: $tree_file"
        return 0
    else
        log_error "Fehler beim Schreiben von openclaw-tree.txt"
        return 1
    fi
}

scan_documentations() {
    local docs_json="{}"
    local md_file hash_val

    # Finde alle .md Dateien, ausschließlich Dateien (keine Symlinks)
    while IFS= read -r -d '' md_file; do
        # Prüfe, ob Datei in ausgeschlossenen Verzeichnissen liegt
        if [[ "$md_file" == *"/db/backups/"* ]] || [[ "$md_file" == *"/node_modules/"* ]]; then
            continue
        fi

        hash_val=$(get_file_hash "$md_file")
        if [[ -n "$hash_val" ]]; then
            local rel_path="${md_file#$WORKSPACE/}"
            # Füge zum JSON hinzu
            docs_json=$(echo "$docs_json" | jq --arg path "$rel_path" --arg hash "$hash_val" '. + {($path): $hash}')
        fi
    done < <(find "$WORKSPACE" -type f \( -name "*.md" -o -name "**/*.md" \) -print0 2>/dev/null)

    echo "$docs_json"
}

check_for_changes() {
    local state_json
    state_json=$(load_state)
    local last_hashes
    last_hashes=$(echo "$state_json" | jq -r '.file_hashes // {}')
    local current_docs
    current_docs=$(scan_documentations)
    
    local changes=()
    local current_hashes_json="$current_docs"
    
    # Prüfe auf neue oder geänderte Dateien
    while IFS= read -r path; do
        if [[ -z "$path" ]]; then continue; fi
        local current_hash
        current_hash=$(echo "$current_docs" | jq -r --arg p "$path" '.[$p] // ""')
        local last_hash
        last_hash=$(echo "$last_hashes" | jq -r --arg p "$path" '.[$p] // ""')
        
        if [[ -z "$last_hash" ]]; then
            changes+=("NEW: $path")
        elif [[ "$current_hash" != "$last_hash" ]]; then
            changes+=("CHANGED: $path")
        fi
    done < <(echo "$current_docs" | jq -r 'keys[]')
    
    # Prüfe auf gelöschte Dateien
    while IFS= read -r path; do
        if [[ -z "$path" ]]; then continue; fi
        local current_hash
        current_hash=$(echo "$current_docs" | jq -r --arg p "$path" '.[$p] // ""')
        if [[ -z "$current_hash" ]]; then
            changes+=("DELETED: $path")
        fi
    done < <(echo "$last_hashes" | jq -r 'keys[]')
    
    # Ausgabe als JSON-Array
    printf '%s\n' "${changes[@]}" | jq -R -s -c 'split("\n") | map(select(length > 0))'
    echo "$current_hashes_json"
}

update_databases() {
    if python3 "$WORKSPACE/scripts/update_docs_db.py" >/dev/null 2>&1; then
        log_info "docs.db aktualisiert"
        return 0
    else
        log_error "DB-Update fehlgeschlagen"
        return 1
    fi
}

update_tree_db_v2() {
    if python3 "$WORKSPACE/scripts/tree_indexer_v2.py" >/dev/null 2>&1; then
        log_info "tree.db v2 aktualisiert"
        return 0
    else
        log_error "Tree-DB v2 fehlgeschlagen"
        return 1
    fi
}

create_backup() {
    local timestamp
    timestamp=$(date '+%Y-%m-%d_%H-%M')
    
    for db_name in "docs.db" "tree.db"; do
        local source="$DB_DIR/$db_name"
        if [[ -f "$source" ]]; then
            local backup_name="${timestamp}_${db_name}.bak"
            local backup_path="$BACKUP_DIR/$backup_name"
            cp -p "$source" "$backup_path"
            log_info "Backup erstellt: $backup_name"
        fi
    done
    
    echo "$timestamp"
}

cleanup_old_backups() {
    local cutoff
    cutoff=$(date -d "-$RETENTION_DAYS days" '+%Y-%m-%d_%H-%M')
    local deleted=0
    
    for db_name in "docs.db" "tree.db"; do
        for backup in "$BACKUP_DIR"/*_"$db_name".bak; do
            [[ -e "$backup" ]] || continue
            
            local filename
            filename=$(basename "$backup")
            # Extrahiere Datum und Zeit aus dem Dateinamen (Format: YYYY-MM-DD_HH-MM)
            local date_part time_part backup_time_str
            date_part=$(echo "$filename" | cut -d'_' -f1)
            time_part=$(echo "$filename" | cut -d'_' -f2 | sed 's/\.bak$//')
            backup_time_str="${date_part}_${time_part}"
            
            if [[ "$backup_time_str" < "$cutoff" ]]; then
                rm -f "$backup"
                ((deleted++)) || true
                log_info "Altes Backup gelöscht: $filename"
            fi
        done
    done
    
    if [[ $deleted -eq 0 ]]; then
        log_info "Keine alten Backups zum Löschen"
    else
        log_info "$deleted alte Backups gelöscht (< $RETENTION_DAYS Tage)"
    fi
}

run_cycle() {
    log_info "============================================================"
    log_info "DB MAINTAINER CYCLE START"
    log_info "============================================================"
    
    local state_json
    state_json=$(load_state)
    
    # 1. Tree-Befehl ausführen und in openclaw-tree.txt schreiben
    log_info "Führe tree -a -L 6 aus..."
    local tree_output
    if tree_output=$(run_tree_command); then
        if update_tree_file "$tree_output"; then
            state_json=$(echo "$state_json" | jq --arg now "$(date -Iseconds)" '.last_tree_update = $now')
        fi
    fi
    
    # 2. tree.db aktualisieren (intern v2)
    log_info "Aktualisiere tree.db v2..."
    update_tree_db_v2 || true
    
    # 3. Änderungen prüfen
    log_info "Prüfe auf Dokumentations-Änderungen..."
    local changes_json current_hashes_json
    changes_json=$(check_for_changes | head -n1)
    current_hashes_json=$(check_for_changes | tail -n1)
    
    local change_count
    change_count=$(echo "$changes_json" | jq 'length')
    
    if [[ $change_count -gt 0 ]]; then
        log_info "$change_count Änderungen gefunden:"
        echo "$changes_json" | jq -r '.[:10][]' | while read -r line; do
            log_info "  - $line"
        done
        if [[ $change_count -gt 10 ]]; then
            log_info "  ... und $((change_count - 10)) weitere"
        fi
        
        # 4. docs.db aktualisieren
        log_info "Aktualisiere docs.db..."
        if update_databases; then
            state_json=$(echo "$state_json" | jq --arg now "$(date -Iseconds)" '.last_check = $now | .file_hashes = $current_hashes' --argjson current_hashes "$current_hashes_json")
        fi
    else
        log_info "Keine Dokumentations-Änderungen gefunden"
    fi
    
    # 5. Prüfe ob Backup fällig (stündlich)
    local last_backup
    last_backup=$(echo "$state_json" | jq -r '.last_backup // empty')
    local do_backup=false
    
    if [[ -n "$last_backup" ]]; then
        local last_backup_time
        last_backup_time=$(date -d "$last_backup" +%s 2>/dev/null || echo 0)
        local now_time
        now_time=$(date +%s)
        local diff=$((now_time - last_backup_time))
        if [[ $diff -ge 3600 ]]; then
            do_backup=true
        fi
    else
        do_backup=true
    fi
    
    if [[ "$do_backup" == "true" ]]; then
        log_info "Erstelle stündliches Backup..."
        create_backup
        state_json=$(echo "$state_json" | jq --arg now "$(date -Iseconds)" '.last_backup = $now')
        
        # 6. Alte Backups aufräumen (3 Tage Retention)
        log_info "Räume alte Backups auf ($RETENTION_DAYS Tage Retention)..."
        cleanup_old_backups
    else
        log_info "Backup nicht nötig (letztes < 1h)"
    fi
    
    save_state "$state_json"
    
    log_info "============================================================"
    log_info "DB MAINTAINER CYCLE END"
    log_info "============================================================"
}

main() {
    log_file
    run_cycle
}

main "$@"
