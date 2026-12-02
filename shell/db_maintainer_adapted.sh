#!/bin/bash
# abstraction-provenance: {"artifact_sha256": "e49ab19d6cc174e743e30a0ae98ad0de708bbf26f8c1f82efc186a621d95b0ec", "source_sha256": "5b380d1a67da5f2652bc4d722b5a632cc7d287de264a2e8af36a525e00d5a9ec", "target_language": "shell"}
# db_maintainer_adapted.py — portiert nach shell
# Quelle: python, OpenClaw@gateway2:db_maintainer_adapted.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# Database Maintainer Sub-Agent - Adapted for container
# Automated database maintenance with 30min checks, hourly backups (3 days retention),
# band tree command execution for important/openclaw-tree.txt

# Use the actual workspace path inside container
readonly WORKSPACE="/workspace/.openclaw/workspace"
readonly DB_DIR="$WORKSPACE/db"
readonly BACKUP_DIR="$DB_DIR/backups"
readonly LOG_DIR="$WORKSPACE/logs/db-maintainer"
readonly IMPORTANT_DIR="$WORKSPACE/important"

# Create directories
mkdir -p "$BACKUP_DIR"
mkdir -p "$LOG_DIR"

# Global variables
declare LOG_FILE=""
declare STATE_FILE="$DB_DIR/maintainer_state.json"
readonly RETENTION_DAYS=3

# Logger functions
init_logger() {
    local today
    today=$(date '+%Y-%m-%d')
    LOG_FILE="$LOG_DIR/$today.log"
}

log() {
    local level="$1"
    local message="$2"
    local timestamp
    timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    local line="[$timestamp] [$level] $message"
    echo "$line"
    echo "$line" >> "$LOG_FILE"
}

info() { log "INFO" "$1"; }
warn() { log "WARN" "$1"; }
error() { log "ERROR" "$1"; }

# State management functions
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

get_file_hash() {
    local filepath="$1"
    if [[ -f "$filepath" ]]; then
        md5sum "$filepath" | cut -d' ' -f1
    else
        echo "null"
    fi
}

run_tree_command() {
    local output
    local exit_code
    
    # First try to use system tree command
    if command -v tree >/dev/null 2>&1; then
        output=$(timeout 60 tree -a -L 6 "$WORKSPACE" 2>&1)
        exit_code=$?
        
        if [[ $exit_code -eq 0 ]]; then
            info "tree -a -L 6 erfolgreich ausgeführt"
            echo "$output"
            return 0
        else
            warn "tree command fehlgeschlagen: $output, fallback to Python implementation"
            _python_tree
            return $?
        fi
    else
        warn "tree command nicht gefunden, verwende Python Implementation"
        _python_tree
        return $?
    fi
}

_python_tree() {
    # Simple bash implementation of tree -a -L 6
    local max_depth=6
    
    # Function to recursively walk directory structure
    _walk() {
        local dir_path="$1"
        local prefix="${2:-}"
        local depth="${3:-0}"
        
        if [[ $depth -gt $max_depth ]]; then
            return
        fi
        
        local entries=()
        local entry
        while IFS= read -r -d '' entry; do
            entries+=("$entry")
        done < <(find "$dir_path" -maxdepth 1 -mindepth 1 -print0 2>/dev/null | sort -z)
        
        local i=0
        local total=${#entries[@]}
        
        for entry in "${entries[@]}"; do
            local is_last=0
            if [[ $i -eq $((total - 1)) ]]; then
                is_last=1
            fi
            
            local connector="├── "
            if [[ $is_last -eq 1 ]]; then
                connector="└── "
            fi
            
            echo "${prefix}${connector}$(basename "$entry")"
            
            if [[ -d "$entry" ]] && [[ $depth -lt $max_depth ]]; then
                local extension="│   "
                if [[ $is_last -eq 1 ]]; then
                    extension="    "
                fi
                _walk "$entry" "${prefix}${extension}" $((depth + 1))
            fi
            
            i=$((i + 1))
        done
    }
    
    echo "$(basename "$WORKSPACE")"
    _walk "$WORKSPACE"
    return 0
}

update_tree_file() {
    local tree_output="$1"
    
    if [[ -z "$tree_output" ]]; then
        return 1
    fi
    
    local tree_file="$IMPORTANT_DIR/openclaw-tree.txt"
    
    # Header mit Timestamp
    local header="# OpenClaw Workspace Tree
# Generiert: $(date --iso-8601=seconds)
# Befehl: tree -a -L 6 $WORKSPACE
# Diese Datei wird automatisch von db-maintainer aktualisiert

"
    
    {
        echo "$header"
        echo "$tree_output"
    } > "$tree_file"
    
    info "openclaw-tree.txt aktualisiert: $tree_file"
    return 0
}

scan_documentations() {
    local docs_json="{"
    local first=true
    
    # Find all .md files excluding backups and node_modules
    while IFS= read -r -d '' file; do
        local rel_path
        rel_path=$(realpath --relative-to="$WORKSPACE" "$file")
        
        # Skip if in excluded paths
        if [[ "$rel_path" != *"db/backups"* ]] && [[ "$rel_path" != *"node_modules"* ]]; then
            if [[ "$first" == true ]]; then
                first=false
            else
                docs_json+=","
            fi
            
            local hash
            hash=$(get_file_hash "$file")
            local mtime
            mtime=$(stat -c %Y "$file")
            
            docs_json+="\"$rel_path\":{\"hash\":\"$hash\",\"mtime\":$mtime}"
        fi
    done < <(find "$WORKSPACE" -name "*.md" -type f ! -path "*/node_modules/*" -print0)
    
    docs_json+="}"
    echo "$docs_json"
}

check_for_changes() {
    local current_docs_json="$1"
    local state_json="$2"
    
    local changes_file="/tmp/changes_$$.txt"
    > "$changes_file"
    
    # Get file hashes from current docs
    local current_hashes_json="{"
    local first=true
    
    local file_path
    for file_path in $(echo "$current_docs_json" | jq -r 'keys[]'); do
        local hash
        hash=$(echo "$current_docs_json" | jq -r ".[\"$file_path\"].hash")
        
        if [[ "$first" == true ]]; then
            first=false
        else
            current_hashes_json+=","
        fi
        current_hashes_json+="\"$file_path\":\"$hash\""
    done
    current_hashes_json+="}"
    
    # Check for new or changed files
    for file_path in $(echo "$current_docs_json" | jq -r 'keys[]'); do
        local current_hash
        current_hash=$(echo "$current_docs_json" | jq -r ".[\"$file_path\"].hash")
        local old_hash
        old_hash=$(echo "$state_json" | jq -r ".file_hashes[\"$file_path\"]")
        
        if [[ "$old_hash" == "null" ]]; then
            echo "NEW: $file_path" >> "$changes_file"
        elif [[ "$old_hash" != "$current_hash" ]]; then
            echo "CHANGED: $file_path" >> "$changes_file"
        fi
    done
    
    # Check for deleted files
    local old_paths
    old_paths=$(echo "$state_json" | jq -r '.file_hashes | keys[]')
    for old_path in $old_paths; do
        local exists_in_current
        exists_in_current=$(echo "$current_docs_json" | jq -r "has(\"$old_path\")")
        if [[ "$exists_in_current" == "false" ]]; then
            echo "DELETED: $old_path" >> "$changes_file"
        fi
    done
    
    echo "$current_hashes_json,$changes_file"
}

update_databases() {
    local script_path="$WORKSPACE/scripts/update_docs_db.py"
    if [[ -f "$script_path" ]]; then
        if timeout 60 python3 "$script_path" >/tmp/update_docs_db_out_$$ 2>/tmp/update_docs_db_err_$$; then
            info "docs.db aktualisiert"
            rm -f /tmp/update_docs_db_out_$$ /tmp/update_docs_db_err_$$
            return 0
        else
            local error_msg
            error_msg=$(cat /tmp/update_docs_db_err_$$)
            error "DB-Update fehlgeschlagen: $error_msg"
            rm -f /tmp/update_docs_db_out_$$ /tmp/update_docs_db_err_$$
            return 1
        fi
    else
        error "Update script not found: $script_path"
        return 1
    fi
}

update_tree_db_v2() {
    local script_path="$WORKSPACE/scripts/tree_indexer_v2.py"
    if [[ -f "$script_path" ]]; then
        if timeout 120 python3 "$script_path" >/tmp/tree_indexer_out_$$ 2>/tmp/tree_indexer_err_$$; then
            info "tree.db v2 aktualisiert"
            rm -f /tmp/tree_indexer_out_$$ /tmp/tree_indexer_err_$$
            return 0
        else
            local error_msg
            error_msg=$(cat /tmp/tree_indexer_err_$$)
            error "Tree-DB v2 fehlgeschlagen: $error_msg"
            rm -f /tmp/tree_indexer_out_$$ /tmp/tree_indexer_err_$$
            return 1
        fi
    else
        error "Tree indexer script not found: $script_path"
        return 1
    fi
}

create_backup() {
    local timestamp
    timestamp=$(date '+%Y-%m-%d_%H-%M')
    
    local db_name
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
    local cutoff_timestamp
    cutoff_timestamp=$(date -d "-$RETENTION_DAYS days" +%s)
    local deleted=0
    
    local db_name
    for db_name in docs.db tree.db; do
        local backup
        for backup in "$BACKUP_DIR"/*_"$db_name".bak; do
            if [[ -f "$backup" ]]; then
                # Extrahiere Datum aus Filename (Format: YYYY-MM-DD_HH-MM)
                local basename
                basename=$(basename "$backup")
                local date_part
                date_part=$(echo "$basename" | cut -d'_' -f1)
                local time_part
                time_part=$(echo "$basename" | cut -d'_' -f2)
                
                if [[ -n "$date_part" && -n "$time_part" ]]; then
                    local backup_date_str="${date_part}_${time_part%.*}"
                    local backup_timestamp
                    backup_timestamp=$(date -d "$backup_date_str" +%s 2>/dev/null || echo "0")
                    
                    if [[ $backup_timestamp -lt $cutoff_timestamp ]]; then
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
    
    local state_json
    state_json=$(load_state)
    
    # 1. Tree-Befehl ausführen und in openclaw-tree.txt schreiben
    info "Führe tree -a -L 8 aus..."
    local tree_output
    tree_output=$(run_tree_command)
    if [[ -n "$tree_output" ]]; then
        update_tree_file "$tree_output"
        local updated_state
        updated_state=$(echo "$state_json" | jq ".last_tree_update=\"$(date --iso-8601=seconds)\"")
        state_json="$updated_state"
    fi
    
    # 2. tree.db aktualisieren (intern v2)
    info "Aktualisiere tree.db v2..."
    update_tree_db_v2
    
    # 3. Änderungen prüfen
    info "Prüfe auf Dokumentations-Änderungen..."
    local current_docs_json
    current_docs_json=$(scan_documentations)
    
    local check_result
    check_result=$(check_for_changes "$current_docs_json" "$state_json")
    local current_hashes_json
    current_hashes_json=$(echo "$check_result" | head -n1 | cut -d',' -f1)
    local changes_file
    changes_file=$(echo "$check_result" | head -n1 | cut -d',' -f2)
    
    if [[ -s "$changes_file" ]]; then
        local change_count
        change_count=$(wc -l < "$changes_file" | tr -d ' ')
        info "$change_count Änderungen gefunden:"
        
        local count=0
        while IFS= read -r change; do
            if [[ $count -lt 10 ]]; then
                info "  - $change"
            fi
            count=$((count + 1))
        done < "$changes_file"
        
        if [[ $change_count -gt 10 ]]; then
            local remaining=$((change_count - 10))
            info "  ... und $remaining weitere"
        fi
        
        # 4. docs.db aktualisieren
        info "Aktualisiere docs.db..."
        if update_databases; then
            local updated_state
            updated_state=$(echo "$state_json" | jq ".last_check=\"$(date --iso-8601=seconds)\"")
            updated_state=$(echo "$updated_state" | jq ".file_hashes=$current_hashes_json")
            state_json="$updated_state"
        fi
    else
        info "Keine Dokumentations-Änderungen gefunden"
    fi
    
    # Clean up temporary changes file
    rm -f "$changes_file"
    
    # 5. Prüfe ob Backup fällig (stündlich)
    local last_backup
    last_backup=$(echo "$state_json" | jq -r '.last_backup')
    
    local do_backup=false
    if [[ "$last_backup" == "null" ]]; then
        do_backup=true
    else
        local last_backup_seconds
        last_backup_seconds=$(date -d "$last_backup" +%s 2>/dev/null || echo "0")
        local current_seconds
        current_seconds=$(date +%s)
        local diff_hours
        diff_hours=$(( (current_seconds - last_backup_seconds) / 3600 ))
        
        if [[ $diff_hours -ge 1 ]]; then
            do_backup=true
        fi
    fi
    
    if [[ "$do_backup" == true ]]; then
        info "Erstelle stündliches Backup..."
        local timestamp
        timestamp=$(create_backup)
        local updated_state
        updated_state=$(echo "$state_json" | jq ".last_backup=\"$(date --iso-8601=seconds)\"")
        state_json="$updated_state"
        
        # 6. Alte Backups aufräumen (3 Tage Retention)
        info "Räume alte Backups auf (3 Tage Retention)..."
        cleanup_old_backups
    else
        info "Backup nicht nötig (letztes < 1h)"
    fi
    
    save_state "$state_json"
    
    info "============================================================"
    info "DB MAINTAINER CYCLE END"
    info "============================================================"
}

main() {
    init_logger
    
    # Run cycle and handle errors
    if ! run_cycle; then
        error "CRITICAL ERROR in run_cycle"
        exit 1
    fi
}

# Run main function
main "$@"
