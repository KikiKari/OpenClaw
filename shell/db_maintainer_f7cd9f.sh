#!/bin/bash
# abstraction-provenance: {"artifact_sha256": "3743ca6358530b09cb96162e963549ebe98c16a69d59ada737214e10c28317e6", "source_sha256": "f7cd9fc1fe6b9909bb0df672b2313709a085b2793c5d761844bc91cea2053c8c", "target_language": "shell"}
# db_maintainer.py — portiert nach shell
# Quelle: python, OpenClaw@gateway2:db_maintainer.py
# auch in: OpenClaw@gateway2:db_maintainer_custom.py
# auch in: OpenClaw@gateway2:db-maintainer.py
# auch in: OpenClaw@gateway2:tmp/db_maintainer.py
# auch in: 2 weiteren Fundstellen
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# Database Maintainer Sub-Agent
# Automated database maintenance with 30min checks, hourly backups (3 days retention),
# band tree command execution for important/openclaw-tree.txt

# Konfiguration
WORKSPACE="/workspace"
DB_DIR="$WORKSPACE/db"
BACKUP_DIR="$DB_DIR/backups"
LOG_DIR="$WORKSPACE/logs/db-maintainer"
IMPORTANT_DIR="$WORKSPACE/important"
STATE_FILE="$DB_DIR/maintainer_state.json"
RETENTION_DAYS=3

# Verzeichnisse erstellen
mkdir -p "$BACKUP_DIR" "$LOG_DIR" "$IMPORTANT_DIR"

# Globale Variablen
TODAY=$(date '+%Y-%m-%d')
LOG_FILE="$LOG_DIR/$TODAY.log"

# Logger Funktionen
log() {
    local level=$1
    local message=$2
    local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    local line="[$timestamp] [$level] $message"
    echo "$line"
    echo "$line" >> "$LOG_FILE"
}

info() { log "INFO" "$1"; }
warn() { log "WARN" "$1"; }
error() { log "ERROR" "$1"; }

# Hilfsfunktionen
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

get_file_hash() {
    local filepath="$1"
    if [[ -f "$filepath" ]]; then
        md5sum "$filepath" | cut -d' ' -f1
    else
        echo ""
    fi
}

run_tree_command() {
    local output
    output=$(timeout 60 tree -a -L 6 "$WORKSPACE" 2>&1)
    local exit_code=$?
    
    if [[ $exit_code -eq 0 ]]; then
        info "tree -a -L 6 erfolgreich ausgeführt"
        echo "$output"
        return 0
    else
        error "tree command fehlgeschlagen: $output"
        return 1
    fi
}

update_tree_file() {
    local tree_output="$1"
    if [[ -z "$tree_output" ]]; then
        return 1
    fi
    
    local tree_file="$IMPORTANT_DIR/openclaw-tree.txt"
    local timestamp=$(date --iso-8601=seconds)
    
    # Header mit Timestamp
    cat > "$tree_file" <<EOF
# OpenClaw Workspace Tree
# Generiert: $timestamp
# Befehl: tree -a -L 6 $WORKSPACE
# Diese Datei wird automatisch von db-maintainer aktualisiert

$tree_output
EOF
    
    info "openclaw-tree.txt aktualisiert: $tree_file"
    return 0
}

scan_documentations() {
    local temp_file=$(mktemp)
    
    find "$WORKSPACE" -type f -name "*.md" ! -path "*/db/backups/*" ! -path "*/node_modules/*" | while read -r file; do
        local rel_path="${file#$WORKSPACE/}"
        local hash=$(get_file_hash "$file")
        local mtime=$(stat -c %Y "$file")
        echo "{\"path\":\"$rel_path\",\"hash\":\"$hash\",\"mtime\":$mtime}"
    done > "$temp_file"
    
    echo "$temp_file"
}

check_for_changes() {
    local state_json="$1"
    local temp_docs=$(scan_documentations)
    local changes_file=$(mktemp)
    local hashes_file=$(mktemp)
    
    # Aktuelle Hashes sammeln
    jq -r '.[] | "\(.path):\(.hash)"' "$temp_docs" > "$hashes_file"
    
    # Neue und geänderte Dateien finden
    while IFS=: read -r path hash; do
        local old_hash=$(echo "$state_json" | jq -r ".file_hashes[\"$path\"] // \"\"")
        if [[ -z "$old_hash" ]]; then
            echo "NEW: $path" >> "$changes_file"
        elif [[ "$old_hash" != "$hash" ]]; then
            echo "CHANGED: $path" >> "$changes_file"
        fi
    done < "$hashes_file"
    
    # Gelöschte Dateien finden
    local existing_paths=$(jq -r 'keys[]' "$temp_docs")
    echo "$state_json" | jq -r '.file_hashes | keys[]' | while read -r old_path; do
        if ! grep -q "^$old_path:" "$hashes_file" 2>/dev/null; then
            echo "DELETED: $old_path" >> "$changes_file"
        fi
    done
    
    echo "$changes_file:$hashes_file:$temp_docs"
}

update_databases() {
    local output
    output=$(timeout 60 python3 "$WORKSPACE/scripts/update_docs_db.py" 2>&1)
    local exit_code=$?
    
    if [[ $exit_code -eq 0 ]]; then
        info "docs.db aktualisiert"
        return 0
    else
        error "DB-Update fehlgeschlagen: $output"
        return 1
    fi
}

update_tree_db_v2() {
    local output
    output=$(timeout 120 python3 "$WORKSPACE/scripts/tree_indexer_v2.py" 2>&1)
    local exit_code=$?
    
    if [[ $exit_code -eq 0 ]]; then
        info "tree.db v2 aktualisiert"
        return 0
    else
        error "Tree-DB v2 fehlgeschlagen: $output"
        return 1
    fi
}

create_backup() {
    local timestamp=$(date '+%Y-%m-%d_%H-%M')
    
    for db_name in docs.db tree.db; do
        local source="$DB_DIR/$db_name"
        if [[ -f "$source" ]]; then
            local backup_name="${timestamp}_${db_name}.bak"
            local backup_path="$BACKUP_DIR/$backup_name"
            cp "$source" "$backup_path"
            info "Backup erstellt: $backup_name"
        fi
    done
    
    echo "$timestamp"
}

cleanup_old_backups() {
    local cutoff=$(date -d "$RETENTION_DAYS days ago" +%s)
    local deleted=0
    
    for db_name in docs.db tree.db; do
        for backup in "$BACKUP_DIR"/*_"$db_name".bak; do
            if [[ -f "$backup" ]]; then
                # Extrahiere Datum aus Filename (Format: YYYY-MM-DD_HH-MM)
                local filename=$(basename "$backup")
                local date_part="${filename%%_*}"
                local time_part=$(echo "${filename#*_}" | cut -d'_' -f1)
                
                if [[ $date_part =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] && [[ $time_part =~ ^[0-9]{2}-[0-9]{2}$ ]]; then
                    local backup_date="${date_part}_${time_part/-/:}"
                    local backup_timestamp=$(date -d "$backup_date" +%s 2>/dev/null || echo "")
                    
                    if [[ -n "$backup_timestamp" ]] && [[ $backup_timestamp -lt $cutoff ]]; then
                        rm "$backup"
                        deleted=$((deleted + 1))
                        info "Altes Backup gelöscht: $(basename "$backup")"
                    fi
                else
                    warn "Konnte Backup-Datum nicht parsen: $(basename "$backup")"
                fi
            fi
        done
    done
    
    if [[ $deleted -eq 0 ]]; then
        info "Keine alten Backups zum Löschen"
    else
        info "$deleted alte Backups gelöscht (< 3 Tage)"
    fi
}

run_cycle() {
    info "============================================================"
    info "DB MAINTAINER CYCLE START"
    info "============================================================"
    
    local state_json=$(load_state)
    
    # 1. Tree-Befehl ausführen und in openclaw-tree.txt schreiben
    info "Führe tree -a -L 8 aus..."
    local tree_output=""
    tree_output=$(run_tree_command) || true
    if [[ -n "$tree_output" ]]; then
        update_tree_file "$tree_output"
        state_json=$(echo "$state_json" | jq --arg ts "$(date --iso-8601=seconds)" '.last_tree_update = $ts')
    fi
    
    # 2. tree.db aktualisieren (intern v2)
    info "Aktualisiere tree.db v2..."
    update_tree_db_v2 || true
    
    # 3. Änderungen prüfen
    info "Prüfe auf Dokumentations-Änderungen..."
    local temp_files=$(check_for_changes "$state_json")
    local changes_file=$(echo "$temp_files" | cut -d: -f1)
    local hashes_file=$(echo "$temp_files" | cut -d: -f2)
    local docs_file=$(echo "$temp_files" | cut -d: -f3)
    
    local changes_count=$(wc -l < "$changes_file" | tr -d ' ')
    
    if [[ $changes_count -gt 0 ]]; then
        info "$changes_count Änderungen gefunden:"
        head -10 "$changes_file" | while read -r change; do
            info "  - $change"
        done
        if [[ $changes_count -gt 10 ]]; then
            local remaining=$((changes_count - 10))
            info "  ... und $remaining weitere"
        fi
        
        # 4. docs.db aktualisieren
        info "Aktualisiere docs.db..."
        if update_databases; then
            state_json=$(echo "$state_json" | jq --arg ts "$(date --iso-8601=seconds)" '.last_check = $ts')
            
            # Hashes aktualisieren
            local new_hashes=$(mktemp)
            while IFS=: read -r path hash; do
                echo "$path:$hash" >> "$new_hashes"
            done < "$hashes_file"
            
            # In JSON konvertieren
            local hash_json="{"
            local first=true
            while IFS=: read -r path hash; do
                if [[ "$first" == true ]]; then
                    first=false
                else
                    hash_json+=","
                fi
                hash_json+="\"$path\":\"$hash\""
            done < "$new_hashes"
            hash_json+="}"
            
            state_json=$(echo "$state_json" | jq --argjson hashes "$hash_json" '.file_hashes = $hashes')
            rm "$new_hashes"
        fi
    else
        info "Keine Dokumentations-Änderungen gefunden"
    fi
    
    # 5. Prüfe ob Backup fällig (stündlich)
    local last_backup=$(echo "$state_json" | jq -r '.last_backup // ""')
    local do_backup=false
    
    if [[ -z "$last_backup" ]] || [[ "$last_backup" == "null" ]]; then
        do_backup=true
    else
        local last_backup_seconds=$(date -d "$last_backup" +%s 2>/dev/null || echo "0")
        local now_seconds=$(date +%s)
        local diff_seconds=$((now_seconds - last_backup_seconds))
        local one_hour_seconds=3600
        
        if [[ $diff_seconds -ge $one_hour_seconds ]]; then
            do_backup=true
        fi
    fi
    
    if [[ "$do_backup" == true ]]; then
        info "Erstelle stündliches Backup..."
        local timestamp=$(create_backup)
        state_json=$(echo "$state_json" | jq --arg ts "$(date --iso-8601=seconds)" '.last_backup = $ts')
        
        # 6. Alte Backups aufräumen (3 Tage Retention)
        info "Räume alte Backups auf (3 Tage Retention)..."
        cleanup_old_backups
    else
        info "Backup nicht nötig (letztes < 1h)"
    fi
    
    save_state "$state_json"
    
    # Temporäre Dateien aufräumen
    rm -f "$changes_file" "$hashes_file" "$docs_file"
    
    info "============================================================"
    info "DB MAINTAINER CYCLE END"
    info "============================================================"
}

main() {
    local exit_code=0
    run_cycle || exit_code=$?
    
    if [[ $exit_code -ne 0 ]]; then
        error "CRITICAL ERROR: Exit code $exit_code"
        exit $exit_code
    fi
}

main "$@"
