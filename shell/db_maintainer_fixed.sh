#!/usr/bin/env bash
# abstraction-provenance: {"artifact_sha256": "55ca49a29aa0c076f39e12eaeb7e1fe4bad3202b45f5b6440e460bad8850321f", "source_sha256": "099880ca3659e8eed309414d8fe92794760659c816c830a403caac4d126b7766", "target_language": "shell"}
# db_maintainer_fixed.py — portiert nach shell
# Quelle: python, OpenClaw@gateway2:tmp/db_maintainer_fixed.py
# Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# Database Maintainer Sub-Agent
# Automated database maintenance with 30min checks, hourly backups (3 days retention),
# band tree command execution for important/openclaw-tree.txt

WORKSPACE="/workspace"
DB_DIR="${WORKSPACE}/db"
BACKUP_DIR="${DB_DIR}/backups"
LOG_DIR="${WORKSPACE}/logs/db-maintainer"
IMPORTANT_DIR="${WORKSPACE}/important"

# Verzeichnisse erstellen
mkdir -p "${BACKUP_DIR}"
mkdir -p "${LOG_DIR}"

# Hilfsfunktionen
log_file() {
    local today
    today=$(date +%Y-%m-%d)
    echo "${LOG_DIR}/${today}.log"
}

log_msg() {
    local level="$1"
    local message="$2"
    local timestamp
    timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    local line="[${timestamp}] [${level}] ${message}"
    echo "${line}"
    echo "${line}" >> "$(log_file)"
}

log_info() { log_msg "INFO" "$1"; }
log_warn() { log_msg "WARN" "$1"; }
log_error() { log_msg "ERROR" "$1"; }

# Datei-Hash berechnen (MD5)
get_file_hash() {
    local filepath="$1"
    if [[ -f "$filepath" ]]; then
        md5sum "$filepath" 2>/dev/null | cut -d' ' -f1
    else
        echo ""
    fi
}

# tree-Befehl ausführen
run_tree_command() {
    local result
    result=$(tree -a -L 6 "${WORKSPACE}" 2>&1) || {
        log_error "tree command fehlgeschlagen: ${result}"
        return 1
    }
    log_info "tree -a -L 6 erfolgreich ausgeführt"
    echo "${result}"
}

# openclaw-tree.txt aktualisieren
update_tree_file() {
    local tree_output="$1"
    if [[ -z "${tree_output}" ]]; then
        return 1
    fi

    local tree_file="${IMPORTANT_DIR}/openclaw-tree.txt"
    local header
    header="# OpenClaw Workspace Tree
# Generiert: $(date -Iseconds)
# Befehl: tree -a -L 6 ${WORKSPACE}
# Diese Datei wird automatisch von db-maintainer aktualisiert
"

    if ! echo -e "${header}${tree_output}" > "${tree_file}"; then
        log_error "Fehler beim Schreiben von openclaw-tree.txt"
        return 1
    fi
    log_info "openclaw-tree.txt aktualisiert: ${tree_file}"
    return 0
}

# Dokumentationen scannen
scan_documentations() {
    local docs_json="["
    local first=true

    # Finde alle .md Dateien, ausschließlich Dateien (keine Symlinks)
    while IFS= read -r -d '' md_file; do
        # Prüfe, ob Datei in ausgeschlossenen Verzeichnissen liegt
        if [[ "${md_file}" == *"db/backups"* ]] || [[ "${md_file}" == *"node_modules"* ]]; then
            continue
        fi

        local rel_path="${md_file#${WORKSPACE}/}"
        local file_hash
        file_hash=$(get_file_hash "${md_file}")
        local mtime
        mtime=$(stat -c %Y "${md_file}" 2>/dev/null || echo "0")

        if [[ "${first}" == "true" ]]; then
            first=false
        else
            docs_json+=","
        fi

        # JSON-escaped path (sehr einfach gehalten, da keine Anführungszeichen erwartet werden)
        docs_json+="{\"path\":\"${rel_path}\",\"hash\":\"${file_hash}\",\"mtime\":${mtime}}"
    done < <(find "${WORKSPACE}" -type f \( -name "*.md" -o -name "**/*.md" \) -print0 2>/dev/null)

    docs_json+="]"
    echo "${docs_json}"
}

# Änderungen prüfen
check_for_changes() {
    local state_file="${DB_DIR}/maintainer_state.json"
    local current_docs
    current_docs=$(scan_documentations)

    # Falls state_file nicht existiert, leeren Zustand simulieren
    local last_state='{"last_check":null,"last_backup":null,"last_tree_update":null,"file_hashes":{}}'
    if [[ -f "${state_file}" ]]; then
        last_state=$(cat "${state_file}")
    fi

    # Vergleich: neue vs alte Hashes
    local changes=()
    local current_hashes_json="{"

    # Parse current_docs und vergleiche mit last_state
    # Wir extrahieren path und hash aus current_docs
    local current_entries
    current_entries=$(echo "${current_docs}" | jq -c '.[]' 2>/dev/null || true)

    if [[ -n "${current_entries}" ]]; then
        while IFS= read -r entry; do
            local path hash
            path=$(echo "${entry}" | jq -r '.path')
            hash=$(echo "${entry}" | jq -r '.hash')

            # Prüfen, ob path in last_state existiert
            local old_hash
            old_hash=$(echo "${last_state}" | jq -r --arg p "${path}" '.file_hashes[$p] // empty')

            if [[ -z "${old_hash}" ]]; then
                changes+=("NEW: ${path}")
            elif [[ "${old_hash}" != "${hash}" ]]; then
                changes+=("CHANGED: ${path}")
            fi

            # Aktuelle Hashes sammeln
            current_hashes_json+="\"${path}\":\"${hash}\","
        done <<< "${current_entries}"
    fi

    # Prüfen auf gelöschte Dateien
    local old_paths
    old_paths=$(echo "${last_state}" | jq -r '.file_hashes | keys[]' 2>/dev/null || true)

    if [[ -n "${old_paths}" ]]; then
        while IFS= read -r old_path; do
            if [[ -z "${old_path}" ]]; then continue; fi
            # Prüfen, ob old_path in current_hashes_json vorkommt
            if ! echo "${current_hashes_json}" | grep -q "\"${old_path}\":"; then
                changes+=("DELETED: ${old_path}")
            fi
        done <<< "${old_paths}"
    fi

    # current_hashes_json bereinigen (letztes Komma entfernen)
    current_hashes_json="${current_hashes_json%,}}"
    echo "${changes[*]}"
    echo "${current_hashes_json}"
}

# DB-Update ausführen
update_docs_db() {
    local result
    result=$(python3 "${WORKSPACE}/scripts/update_docs_db.py" 2>&1) || {
        log_error "DB-Update fehlgeschlagen: ${result}"
        return 1
    }
    log_info "docs.db aktualisiert"
    return 0
}

# tree.db v2 aktualisieren
update_tree_db_v2() {
    local result
    result=$(python3 "${WORKSPACE}/scripts/tree_indexer_v2.py" 2>&1) || {
        log_error "Tree-DB v2 fehlgeschlagen: ${result}"
        return 1
    }
    log_info "tree.db v2 aktualisiert"
    return 0
}

# Backup erstellen
create_backup() {
    local timestamp
    timestamp=$(date '+%Y-%m-%d_%H-%M')

    for db_name in "docs.db" "tree.db"; do
        local source="${DB_DIR}/${db_name}"
        if [[ -f "${source}" ]]; then
            local backup_name="${timestamp}_${db_name}.bak"
            local backup_path="${BACKUP_DIR}/${backup_name}"
            cp -p "${source}" "${backup_path}"
            log_info "Backup erstellt: ${backup_name}"
        fi
    done
    echo "${timestamp}"
}

# Alte Backups aufräumen
cleanup_old_backups() {
    local cutoff
    cutoff=$(date -d "-3 days" '+%Y-%m-%d_%H-%M' 2>/dev/null || date -v-3d '+%Y-%m-%d_%H-%M')

    for db_name in "docs.db" "tree.db"; do
        local backups
        backups=$(find "${BACKUP_DIR}" -name "*_${db_name}.bak" -type f 2>/dev/null || true)

        if [[ -n "${backups}" ]]; then
            while IFS= read -r backup; do
                if [[ -z "${backup}" ]]; then continue; fi
                local filename
                filename=$(basename "${backup}")
                # Extrahiere Datum aus Filename (Format: YYYY-MM-DD_HH-MM)
                local date_part time_part backup_time
                date_part=$(echo "${filename}" | cut -d'_' -f1)
                time_part=$(echo "${filename}" | cut -d'_' -f2)
                backup_time="${date_part}_${time_part}"

                if [[ "${backup_time}" < "${cutoff}" ]]; then
                    rm -f "${backup}"
                    log_info "Altes Backup gelöscht: ${filename}"
                else
                    log_warn "Konnte Backup-Datum nicht parsen: ${filename}"
                fi
            done <<< "${backups}"
        fi
    done
}

# Hauptzyklus
run_cycle() {
    log_info "============================================================"
    log_info "DB MAINTAINER CYCLE START"
    log_info "============================================================"

    local state_file="${DB_DIR}/maintainer_state.json"
    local last_state='{"last_check":null,"last_backup":null,"last_tree_update":null,"file_hashes":{}}'
    if [[ -f "${state_file}" ]]; then
        last_state=$(cat "${state_file}")
    fi

    # 1. Tree-Befehl ausführen und in openclaw-tree.txt schreiben
    log_info "Führe tree -a -L 6 aus..."
    local tree_output
    if tree_output=$(run_tree_command); then
        update_tree_file "${tree_output}"
        last_state=$(echo "${last_state}" | jq --arg t "$(date -Iseconds)" '.last_tree_update = $t')
    fi

    # 2. tree.db v2 aktualisieren
    log_info "Aktualisiere tree.db v2..."
    update_tree_db_v2 || true

    # 3. Änderungen prüfen
    log_info "Prüfe auf Dokumentations-Änderungen..."
    local changes_line current_hashes_json
    changes_line=$(check_for_changes | head -n1)
    current_hashes_json=$(check_for_changes | tail -n1)

    if [[ -n "${changes_line}" ]]; then
        local change_count
        change_count=$(echo "${changes_line}" | wc -w)
        log_info "${change_count} Änderungen gefunden:"
        echo "${changes_line}" | tr ' ' '\n' | head -n10 | while read -r change; do
            log_info "  - ${change}"
        done
        local remaining
        remaining=$((change_count - 10))
        if [[ ${remaining} -gt 0 ]]; then
            log_info "  ... und ${remaining} weitere"
        fi

        # 4. docs.db aktualisieren
        log_info "Aktualisiere docs.db..."
        if update_docs_db; then
            last_state=$(echo "${last_state}" | jq --arg t "$(date -Iseconds)" '.last_check = $t | .file_hashes = $ARGS.named' --argjson file_hashes "${current_hashes_json}")
        fi
    else
        log_info "Keine Dokumentations-Änderungen gefunden"
    fi

    # 5. Prüfe ob Backup fällig (stündlich)
    local last_backup
    last_backup=$(echo "${last_state}" | jq -r '.last_backup // empty')
    local do_backup=true
    if [[ -n "${last_backup}" ]]; then
        local last_backup_time
        last_backup_time=$(date -d "${last_backup}" +%s 2>/dev/null || date -j -f "%Y-%m-%dT%H:%M:%S" "${last_backup}" +%s 2>/dev/null || echo "0")
        local now
        now=$(date +%s)
        local diff=$((now - last_backup_time))
        if [[ ${diff} -lt 3600 ]]; then
            do_backup=false
        fi
    fi

    if [[ "${do_backup}" == "true" ]]; then
        log_info "Erstelle stündliches Backup..."
        create_backup
        last_state=$(echo "${last_state}" | jq --arg t "$(date -Iseconds)" '.last_backup = $t')

        # 6. Alte Backups aufräumen
        log_info "Räume alte Backups auf (3 Tage Retention)..."
        cleanup_old_backups
    else
        log_info "Backup nicht nötig (letztes < 1h)"
    fi

    # State speichern
    echo "${last_state}" > "${state_file}"

    log_info "============================================================"
    log_info "DB MAINTAINER CYCLE END"
    log_info "============================================================"
}

# Hauptfunktion
main() {
    run_cycle
}

main "$@"
