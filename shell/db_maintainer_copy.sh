#!/usr/bin/env bash
# abstraction-provenance: {"artifact_sha256": "623a5f2f7fce34b07fd318c6b93f333ad3e12cd31313be1252865ca2e2075247", "source_sha256": "0e331fcce8e53114bd811a13976aac289aa7bb7dfc0cd5e0656ade58fb6555c7", "target_language": "shell"}
# db_maintainer_copy.py — portiert nach shell
# Quelle: python, OpenClaw@gateway2:db_maintainer_copy.py
# Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# Database Maintainer Sub-Agent
# Automated database maintenance with 30min checks, hourly backups (3 days retention),
# band tree command execution for important/openclaw-tree.txt

WORKSPACE="."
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
TODAY_LOG_FILE="$LOG_DIR/$(date +%Y-%m-%d).log"

# Hilfsfunktionen
log() {
    local level="$1"
    local message="$2"
    local timestamp
    timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    local line="[$timestamp] [$level] $message"
    echo "$line"
    echo "$line" >> "$TODAY_LOG_FILE"
}

log_info() { log "INFO" "$1"; }
log_warn() { log "WARN" "$1"; }
log_error() { log "ERROR" "$1"; }

get_file_hash() {
    local filepath="$1"
    if [[ -f "$filepath" ]]; then
        md5sum "$filepath" 2>/dev/null | cut -d' ' -f1
    else
        echo ""
    fi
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
    local docs_json="[]"
    
    # Finde alle .md Dateien, ausschließlich db/backups und node_modules
    while IFS= read -r -d '' md_file; do
        # Prüfen, ob es eine reguläre Datei ist und keine Symlink
        if [[ -f "$md_file" && ! -L "$md_file" ]]; then
            local rel_path="${md_file#$WORKSPACE/}"
            # Prüfen auf Ausschlusspfade
            if [[ "$rel_path" != db/backups/* && "$rel_path" != *node_modules/* ]]; then
                local file_hash
                file_hash=$(get_file_hash "$md_file")
                local mtime
                mtime=$(stat -c %Y "$md_file" 2>/dev/null || echo "0")
                
                # JSON-Objekt hinzufügen
                docs_json=$(echo "$docs_json" | jq --arg path "$rel_path" --arg hash "$file_hash" --argjson mtime "$mtime" \
                    '. += [{"path": $path, "hash": $hash, "mtime": $mtime}]')
            fi
        fi
    done < <(find "$WORKSPACE" \( -name "*.md" -o -name "**/*.md" \) -print0 2>/dev/null || true)
    
    echo "$docs_json"
}

load_state() {
    if [[ -f "$STATE_FILE" ]]; then
        cat "$STATE_FILE"
    else
        echo '{"last_check": null, "last_backup": null, "last_tree_update": null, "file_hashes": {}}'
    fi
}

save_state() {
    local state_json="$1"
    echo "$state_json" > "$STATE_FILE"
}

check_for_changes() {
    local state_json
    state_json=$(load_state)
    
    local current_docs_json
    current_docs_json=$(scan_documentations)
    
    local changes=()
    local current_hashes_json="{}"
    
    # Iteriere über aktuelle Dokumente
    local count
    count=$(echo "$current_docs_json" | jq 'length')
    for ((i=0; i<count; i++)); do
        local doc
        doc=$(echo "$current_docs_json" | jq ".[$i]")
        local path hash
        path=$(echo "$doc" | jq -r '.path')
        hash=$(echo "$doc" | jq -r '.hash')
        
        current_hashes_json=$(echo "$current_hashes_json" | jq --arg p "$path" --arg h "$hash" '.[$p] = $h')
        
        # Prüfen, ob Datei neu ist
        local old_hash
        old_hash=$(echo "$state_json" | jq -r --arg p "$path" '.file_hashes[$p] // ""')
        if [[ -z "$old_hash" ]]; then
            changes+=("NEW: $path")
        elif [[ "$old_hash" != "$hash" ]]; then
            changes+=("CHANGED: $path")
        fi
    done
    
    # Prüfen auf gelöschte Dateien
    local old_keys
    old_keys=$(echo "$state_json" | jq -r '.file_hashes | keys[]' 2>/dev/null || true)
    while IFS= read -r old_path; do
        [[ -z "$old_path" ]] && continue
        local found
        found=$(echo "$current_hashes_json" | jq -r --arg p "$old_path" 'has($p)')
        if [[ "$found" == "false" ]]; then
            changes+=("DELETED: $old_path")
        fi
    done <<< "$old_keys"
    
    # Ausgabe als JSON-Array für changes und JSON-Objekt für current_hashes
    local changes_json
    changes_json=$(printf '%s\n' "${changes[@]}" | jq -R -s 'split("\n") | map(select(length > 0))')
    
    echo "$changes_json"
    echo "---SEPARATOR---"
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
    
    for db_name in docs.db tree.db; do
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
    local cutoff_epoch
    cutoff_epoch=$(date -d "-$RETENTION_DAYS days" +%s)
    local deleted=0
    
    for db_name in docs.db tree.db; do
        # Finde alle Backups für diese DB
        while IFS= read -r -d '' backup; do
            # Extrahiere Datum und Zeit aus Filename (Format: YYYY-MM-DD_HH-MM)
            local basename
            basename=$(basename "$backup")
            local date_part time_part
            date_part=$(echo "$basename" | cut -d'_' -f1)
            time_part=$(echo "$basename" | cut -d'_' -f2)
            
            # Prüfen, ob Format passt
            if [[ "$date_part" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ && "$time_part" =~ ^[0-9]{2}-[0-9]{2}$ ]]; then
                # Konvertiere zu Epoch
                local backup_time_str="${date_part}_${time_part}"
                local backup_epoch
                backup_epoch=$(date -d "${backup_time_str//_/_ }" +%s 2>/dev/null || echo "0")
                
                if [[ "$backup_epoch" -lt "$cutoff_epoch" ]]; then
                    rm -f "$backup"
                    ((deleted++)) || true
                    log_info "Altes Backup gelöscht: $basename"
                fi
            else
                log_warn "Konnte Backup-Datum nicht parsen: $basename"
            fi
        done < <(find "$BACKUP_DIR" -name "*_${db_name}.bak" -print0 2>/dev/null || true)
    done
    
    if [[ "$deleted" -eq 0 ]]; then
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
        update_tree_file "$tree_output"
        state_json=$(echo "$state_json" | jq --arg now "$(date -Iseconds)" '.last_tree_update = $now')
    fi
    
    # 2. tree.db aktualisieren (intern v2)
    log_info "Aktualisiere tree.db v2..."
    update_tree_db_v2 || true
    
    # 3. Änderungen prüfen
    log_info "Prüfe auf Dokumentations-Änderungen..."
    local changes_json current_hashes_json
    { read -r changes_json; read -r _; read -r current_hashes_json; } < <(check_for_changes)
    
    local change_count
    change_count=$(echo "$changes_json" | jq 'length')
    
    if [[ "$change_count" -gt 0 ]]; then
        log_info "$change_count Änderungen gefunden:"
        local display_changes
        display_changes=$(echo "$changes_json" | jq '.[:10] | .[]')
        echo "$display_changes" | while IFS= read -r change; do
            log_info "  - $change"
        done
        
        if [[ "$change_count" -gt 10 ]]; then
            log_info "  ... und $((change_count - 10)) weitere"
        fi
        
        # 4. docs.db aktualisieren
        log_info "Aktualisiere docs.db..."
        if update_databases; then
            state_json=$(echo "$state_json" | jq --arg now "$(date -Iseconds)" '.last_check = $now | .file_hashes = $current_hashes_json' --argjson current_hashes "$current_hashes_json")
        fi
    else
        log_info "Keine Dokumentations-Änderungen gefunden"
    fi
    
    # 5. Prüfe ob Backup fällig (stündlich)
    local last_backup
    last_backup=$(echo "$state_json" | jq -r '.last_backup // ""')
    local do_backup=false
    
    if [[ -n "$last_backup" && "$last_backup" != "null" ]]; then
        local last_backup_epoch
        last_backup_epoch=$(date -d "$last_backup" +%s 2>/dev/null || echo "0")
        local now_epoch
        now_epoch=$(date +%s)
        local diff=$((now_epoch - last_backup_epoch))
        if [[ "$diff" -ge 3600 ]]; then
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
        log_info "Räume alte Backups auf (3 Tage Retention)..."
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
    run_cycle
}

main "$@"
