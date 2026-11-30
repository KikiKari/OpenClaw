#!/usr/bin/env bash
# abstraction-provenance: {"artifact_sha256": "c56d62195d07f422ebd58c07e3c3b94e28ab82153d3b2e7047f73f66751c64c6", "source_sha256": "b32d66307e1a3da0f8c6d75edd5baa6dc5d44def64694504db90e3150bc4ac19", "target_language": "shell"}
# sync_agent.py — portiert nach shell
# Quelle: python, OpenClaw@gateway1:skills/clawhub-git-sync-agent/scripts/sync_agent.py
# Erzeugt: 2026-11-30 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# Permanenter ClawHub ↔ Git Sync Agent
# Multi-Node fähig, stündliche Ausführung

# Import sync functions (source the script)
SCRIPT_DIR="/home/openclaw/.openclaw/workspace/scripts"
SYNC_SCRIPT="${SCRIPT_DIR}/sync_clawhub_git.sh"

if [[ ! -f "${SYNC_SCRIPT}" ]]; then
    echo "FATAL: sync_clawhub_git.sh not found at ${SYNC_SCRIPT}" >&2
    exit 1
fi
source "${SYNC_SCRIPT}"

# Konstanten
CLAWHUB_DIR="/home/openclaw/.openclaw/workspace/skills"
GIT_DIR="/home/openclaw/.openclaw/workspace/git/skills"
STATE_FILE="/home/openclaw/.openclaw/workspace/db/sync_state.json"
BACKUP_ROOT="/home/openclaw/.openclaw/workspace/backups/sync_agent"

# Lädt den Sync-State
load_state() {
    if [[ -f "${STATE_FILE}" ]]; then
        cat "${STATE_FILE}"
    else
        echo '{"sync_history":[], "pending":[]}'
    fi
}

# Speichert den Sync-State
save_state() {
    local state_json="$1"
    local state_dir
    state_dir=$(dirname "${STATE_FILE}")
    mkdir -p "${state_dir}"
    echo "${state_json}" | jq '.' > "${STATE_FILE}"
}

# Findet nur valide Skill-Verzeichnisse in beiden Verzeichnissen.
get_all_skills() {
    local skill
    local -a skills=()

    # ClawHub Skills
    if [[ -d "${CLAWHUB_DIR}" ]]; then
        while IFS= read -r skill; do
            if [[ -n "${skill}" && ! "${skill}" =~ ^[._] && -f "${CLAWHUB_DIR}/${skill}/SKILL.md" ]]; then
                skills+=("${skill}")
            fi
        done < <(find "${CLAWHUB_DIR}" -mindepth 1 -maxdepth 1 -type d -exec basename {} \; 2>/dev/null || true)
    fi

    # Git Skills
    if [[ -d "${GIT_DIR}" ]]; then
        while IFS= read -r skill; do
            if [[ -n "${skill}" && ! "${skill}" =~ ^[._] && -f "${GIT_DIR}/${skill}/SKILL.md" ]]; then
                skills+=("${skill}")
            fi
        done < <(find "${GIT_DIR}" -mindepth 1 -maxdepth 1 -type d -exec basename {} \; 2>/dev/null || true)
    fi

    # Entferne Duplikate und sortiere
    printf '%s\n' "${skills[@]}" | sort -u
}

# Initialisiert Git-Repo wenn nötig
init_git_repo() {
    local skill_path="$1"
    local skill_name="$2"
    local git_dir="${skill_path}/.git"

    if [[ ! -d "${git_dir}" ]]; then
        (
            cd "${skill_path}"
            git init &>/dev/null
            git add . &>/dev/null
            git commit -m "Initial commit: ${skill_name} skill" &>/dev/null
        )
        log "Git initialized for ${skill_name}"
    fi
}

# Creates a timestamped tar.gz backup of a skill directory.
backup_skill_dir() {
    local skill_path="$1"
    local skill_name="$2"

    if [[ ! -d "${skill_path}" ]]; then
        return
    fi

    local timestamp
    timestamp=$(date +"%Y%m%d%H%M%S")
    local backup_dir="${BACKUP_ROOT}/${timestamp}"
    local archive_name="${skill_name}_${timestamp}.tar.gz"
    local archive_path="${backup_dir}/${archive_name}"

    mkdir -p "${backup_dir}"
    tar -czf "${archive_path}" -C "$(dirname "${skill_path}")" "$(basename "${skill_path}")" &>/dev/null
    log "Backup created for ${skill_name} at ${archive_path}"
}

# Erzeugt ein Dictionary von Datei-Hashes für einen Skill-Ordner.
get_hashes() {
    local skill_dir="$1"
    local file
    local rel_path
    local hash
    local -A hashes=()

    while IFS= read -r -d '' file; do
        if [[ "${file}" == *.git/* ]]; then
            continue
        fi
        rel_path="${file#${skill_dir}/}"
        hash=$(get_file_hash "${file}")
        # Use associative array simulation via printf
        printf '%s %s\n' "${rel_path}" "${hash}"
    done < <(find "${skill_dir}" -type f -print0 2>/dev/null)

    # Sort by path for consistent output
    sort
}

# Vergleicht zwei Hash-Listen (erwartet sortierte stdin)
hashes_equal() {
    local hash1 hash2
    local line1 line2
    local eof1=0 eof2=0

    while (( eof1 == 0 || eof2 == 0 )); do
        if (( eof1 == 0 )); then
            IFS= read -r line1 || eof1=1
        fi
        if (( eof2 == 0 )); then
            IFS= read -r line2 || eof2=1
        fi

        if (( eof1 && eof2 )); then
            return 0
        fi

        if (( eof1 != eof2 )) || [[ "${line1}" != "${line2}" ]]; then
            return 1
        fi
    done
    return 0
}

# Bidirektionale Synchronisation eines Skills
sync_skill_bidirectional() {
    local skill_name="$1"
    local dry_run="${2:-false}"
    local clawhub_path="${CLAWHUB_DIR}/${skill_name}"
    local git_path="${GIT_DIR}/${skill_name}"
    local result="no_change"

    # Fall 1: Nur in ClawHub → zu Git
    if [[ -d "${clawhub_path}" && ! -d "${git_path}" ]]; then
        log "NEW in ClawHub: ${skill_name} → syncing to Git"
        if [[ "${dry_run}" == false ]]; then
            backup_skill_dir "${clawhub_path}" "${skill_name}_clawhub"
        fi
        if sync_to_git "${skill_name}" "${dry_run}"; then
            if [[ "${dry_run}" == false ]]; then
                init_git_repo "${git_path}" "${skill_name}"
            fi
            result="synced_to_git"
        else
            result="error"
        fi

    # Fall 2: Nur in Git → zu ClawHub
    elif [[ -d "${git_path}" && ! -d "${clawhub_path}" ]]; then
        log "NEW in Git: ${skill_name} → syncing to ClawHub"
        if [[ "${dry_run}" == false ]]; then
            backup_skill_dir "${git_path}" "${skill_name}_git"
        fi
        if sync_to_clawhub "${skill_name}" "${dry_run}"; then
            result="synced_to_clawhub"
        else
            result="error"
        fi

    # Fall 3: In beiden vorhanden → Vergleiche Timestamps
    elif [[ -d "${clawhub_path}" && -d "${git_path}" ]]; then
        # Stelle sicher, dass beide als gültige Skills validiert werden
        if ! validate_skill "${clawhub_path}"; then
            log "Validation failed for ClawHub skill: ${skill_name}" "ERROR"
            result="error"
            return
        fi
        if ! validate_skill "${git_path}"; then
            log "Validation failed for Git skill: ${skill_name}" "ERROR"
            result="error"
            return
        fi

        # Berechne Hashes für clawhub und git
        local -a clawhub_hashes git_hashes
        mapfile -t clawhub_hashes < <(get_hashes "${clawhub_path}")
        mapfile -t git_hashes < <(get_hashes "${git_path}")

        # Vergleiche Hashes
        if ! ( printf '%s\n' "${clawhub_hashes[@]}" && printf '%s\n' "${git_hashes[@]}" ) | sort | uniq -u | read -r; then
            log "Content difference detected for: ${skill_name}"

            # Einfache (aber oft ausreichende) Logik: Wenn clawhub neuer ist, lade hoch.
            local clawhub_mtime git_mtime
            clawhub_mtime=$(stat -c %Y "${clawhub_path}" 2>/dev/null || echo 0)
            git_mtime=$(stat -c %Y "${git_path}" 2>/dev/null || echo 0)

            local direction
            if (( clawhub_mtime >= git_mtime )); then
                direction="to-git"
            else
                direction="to-clawhub"
            fi

            log "UPDATE: ${skill_name} → syncing ${direction}"
            if [[ "${dry_run}" == false ]]; then
                backup_skill_dir "${clawhub_path}" "${skill_name}_clawhub"
                backup_skill_dir "${git_path}" "${skill_name}_git"
            fi

            if [[ "${direction}" == "to-git" ]]; then
                if sync_to_git "${skill_name}" "${dry_run}"; then
                    if [[ "${dry_run}" == false ]]; then
                        (
                            cd "${git_path}"
                            git add . &>/dev/null
                            git commit -m "Sync from ClawHub content diff: $(date '+%Y-%m-%d %H:%M')" &>/dev/null
                        )
                    fi
                    result="updated_git"
                else
                    log "Failed to sync ${skill_name} to Git after content diff" "ERROR"
                    result="error"
                fi
            else
                if sync_to_clawhub "${skill_name}" "${dry_run}"; then
                    result="updated_clawhub"
                else
                    result="error"
                fi
            fi
        else
            log "Content is identical for: ${skill_name}"
            result="no_change"
        fi
    else
        result="no_change"
    fi

    printf '%s\n' "${result}"
}

# Hauptfunktion des Sync-Agents
main() {
    local dry_run=false
    local arg
    for arg in "$@"; do
        if [[ "${arg}" == "--dry-run" ]]; then
            dry_run=true
        fi
    done

    log "=== ClawHub ↔ Git Sync Agent gestartet ==="

    local state_json
    state_json=$(load_state)
    local all_skills
    mapfile -t all_skills < <(get_all_skills)
    log "Gefundene Skills: ${#all_skills[@]}"

    # Ergebnisse sammeln
    local -a synced_to_git=() synced_to_clawhub=() updated_git=() updated_clawhub=() no_change=() errors=()
    local skill result

    for skill in "${all_skills[@]}"; do
        if result=$(sync_skill_bidirectional "${skill}" "${dry_run}") && [[ -n "${result}" ]]; then
            case "${result}" in
                "synced_to_git")      synced_to_git+=("${skill}") ;;
                "synced_to_clawhub")  synced_to_clawhub+=("${skill}") ;;
                "updated_git")        updated_git+=("${skill}") ;;
                "updated_clawhub")    updated_clawhub+=("${skill}") ;;
                "no_change")          no_change+=("${skill}") ;;
                "error")              errors+=("${skill}") ;;
                *)                    errors+=("${skill}") ;;
            esac
        else
            errors+=("${skill}")
        fi
    done

    # Zusammenfassung
    log ""
    log "=== SYNC ZUSAMMENFASSUNG ==="
    log "Neu in Git: ${#synced_to_git[@]} - [$(IFS=,; echo "${synced_to_git[*]}")]"
    log "Neu in ClawHub: ${#synced_to_clawhub[@]} - [$(IFS=,; echo "${synced_to_clawhub[*]}")]"
    log "Git aktualisiert: ${#updated_git[@]} - [$(IFS=,; echo "${updated_git[*]}")]"
    log "ClawHub aktualisiert: ${#updated_clawhub[@]} - [$(IFS=,; echo "${updated_clawhub[*]}")]"
    log "Keine Änderung: ${#no_change[@]}"
    log "Fehler: ${#errors[@]} - [$(IFS=,; echo "${errors[*]}")]"

    # Ein Dry-Run bleibt vollständig nicht-mutierend (abgesehen vom Audit-Log).
    if [[ "${dry_run}" == false ]]; then
        # Aktualisiere den State
        local timestamp
        timestamp=$(date -Iseconds)
        local result_json
        result_json=$(jq -n \
            --argjson history "${state_json}" \
            --arg timestamp "${timestamp}" \
            --argjson synced_to_git "$(printf '%s\n' "${synced_to_git[@]}" | jq -R . | jq -s .)" \
            --argjson synced_to_clawhub "$(printf '%s\n' "${synced_to_clawhub[@]}" | jq -R . | jq -s .)" \
            --argjson updated_git "$(printf '%s\n' "${updated_git[@]}" | jq -R . | jq -s .)" \
            --argjson updated_clawhub "$(printf '%s\n' "${updated_clawhub[@]}" | jq -R . | jq -s .)" \
            --argjson no_change "$(printf '%s\n' "${no_change[@]}" | jq -R . | jq -s .)" \
            --argjson errors "$(printf '%s\n' "${errors[@]}" | jq -R . | jq -s .)" \
            '
            $history
            | .sync_history += [{
                timestamp: $timestamp,
                results: {
                    synced_to_git: $synced_to_git,
                    synced_to_clawhub: $synced_to_clawhub,
                    updated_git: $updated_git,
                    updated_clawhub: $updated_clawhub,
                    no_change: $no_change,
                    errors: $errors
                }
            }]
            | .sync_history |= (.[ -100: ])
            ')

        save_state "${result_json}"
    fi

    log "=== Sync Agent beendet ==="
}

main "$@"
