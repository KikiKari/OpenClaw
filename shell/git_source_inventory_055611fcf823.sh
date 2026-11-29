#!/usr/bin/env bash
# abstraction-provenance: {"artifact_sha256": "942c3eb7c96414459f383655cc0945a33c7d0cd1ee4479a5da2d985fcebb4a7d", "source_sha256": "42646f32f72b1ca4e041673cd4a65a4b6611379252e110d53df9fb001a5ba6de", "target_language": "shell"}
# git_source_inventory.py — portiert nach shell
# Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/git_source_inventory.py
# Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# Git tree inventory and batched selected-blob loading.

# Globals (to be provided by caller or environment)
# MANAGER_QUELLEN_DIR
# MANAGER_QUELLEN
# MANAGER_QUELLSPRACHEN
# MANAGER_GITHUB_BENUTZER
# MANAGER_AUSSCHLUSS
# MANAGER_MAX_BYTES
# MANAGER_PRIORITAET_FUNC (function name)

# Helper: write_private(path, data)
write_private() {
    local path="$1"
    local data="$2"
    local fd
    exec 3>"$path" || return $?
    printf '%s' "$data" >&3
    exec 3<&-
    chmod 600 "$path"
}

# Helper: git wrapper with -C and timeout
_git() {
    local mirror="$1"; shift
    timeout 1800 git -C "$mirror" "$@"
}

# snapshot(manager, run_id, run_attempt, workflow_sha)
# Output: JSON string
snapshot() {
    local run_id="$1"
    local run_attempt="$2"
    local workflow_sha="$3"

    local -A repositories=()
    local -a repo_futures=()
    local repo_json

    # Function: repository_index
    repository_index() {
        local source_repo
        local source_branches
        local name
        local mirror
        local refs_line
        local branch_bytes commit
        local branch
        local -a selected=()
        local -A branches=()
        local -a branch_futures=()
        local item_json

        # Parse source JSON (simplified; assumes jq available)
        source_repo=$(jq -r '.repo' <<< "$1")
        source_branches=$(jq -r '.branches' <<< "$1")

        name="$source_repo"
        mirror="$MANAGER_QUELLEN_DIR/${name}.git"

        # git helper for this mirror
        local -A git_cache=()
        git_local() {
            _git "$mirror" "$@"
        }

        # Get refs
        mapfile -t refs < <(git_local for-each-ref --format='%(refname:strip=2)%00%(objectname)' refs/heads | tr '\0' '\n')

        # Select branches
        for refs_line in "${refs[@]}"; do
            branch_bytes="${refs_line%$'\t'*}"
            commit="${refs_line#*$'\t'}"
            branch=$(printf '%b' "$branch_bytes")
            if [[ "$source_branches" == "alle" ]] || [[ ",$source_branches," == *",$branch,"* ]]; then
                selected+=("$branch:$commit")
            fi
        done

        if (( ${#selected[@]} == 0 )); then
            echo "incomplete source branches" >&2
            return 1
        fi

        # If not 'alle', check completeness
        if [[ "$source_branches" != "alle" ]]; then
            local -A got_branches=()
            local -A want_branches=()
            local b
            for b in ${source_branches//,/ }; do
                want_branches["$b"]=1
            done
            for item in "${selected[@]}"; do
                b="${item%%:*}"
                got_branches["$b"]=1
            done
            for b in "${!want_branches[@]}"; do
                if [[ -z "${got_branches[$b]+isset}" ]]; then
                    echo "incomplete source branches" >&2
                    return 1
                fi
            done
        fi

        # Function: branch_index
        branch_index() {
            local item="$1"
            local branch="${item%%:*}"
            local commit="${item#*:}"
            local -a paths=()
            local entry
            local meta path
            local mode type oid
            local text

            mapfile -t tree_entries < <(git_local ls-tree -r -z --full-tree "$commit" | tr '\0' '\n')
            for entry in "${tree_entries[@]}"; do
                meta="${entry%%$'\t'*}"
                path="${entry#*$'\t'}"
                text="$path"
                mode="${meta%% *}"
                type="${meta#* }"
                type="${type%% *}"
                if [[ "$type" == "blob" ]]; then
                    if [[ -n "${MANAGER_QUELLSPRACHEN[$(printf '%s' "$text" | tr '[:upper:]' '[:lower:]' | sed 's/.*\.//')]}" ]]; then
                        paths+=("$text")
                    fi
                fi
            done

            # Output JSON for this branch
            local paths_json
            printf -v paths_json '%s' "$(printf '%s\n' "${paths[@]}" | jq -R . | jq -s .)"
            printf '{"commit":"%s","paths":%s}' "$commit" "$paths_json"
        }

        # Process branches in parallel
        for item in "${selected[@]}"; do
            {
                local result
                result=$(branch_index "$item")
                printf '%s\t%s\n' "$item" "$result"
            } &
            branch_futures+=($!)
        done

        # Wait and collect
        for job in "${branch_futures[@]}"; do
            wait "$job" || return $?
        done | while IFS=$'\t' read -r item result; do
            branch="${item%%:*}"
            branches["$branch"]="$result"
        done

        # Output repository JSON
        local branches_json
        branches_json=$(printf '%s' "$(printf '%s\n' "${!branches[@]}" | sort | while read -r b; do
            printf '{"%s":%s}' "$b" "${branches[$b]}"
        done | jq -s 'from_entries')" 2>/dev/null)
        printf '{"%s":%s}' "$name" "$branches_json"
    }

    # Process repositories in parallel
    for source in $(printf '%s\n' "${MANAGER_QUELLEN[@]}" | jq -c '.'); do
        {
            local result
            result=$(repository_index "$source")
            printf '%s\n' "$result"
        } &
        repo_futures+=($!)
    done

    for job in "${repo_futures[@]}"; do
        wait "$job" || return $?
    done | while IFS=$'\t' read -r name data; do
        repositories["$name"]="$data"
    done

    # Build final JSON
    local repos_json
    repos_json=$(printf '%s' "$(printf '%s\n' "${!repositories[@]}" | sort | while read -r name; do
        printf '{"%s":%s}' "$name" "${repositories[$name]}"
    done | jq -s 'from_entries')" 2>/dev/null)

    printf '{"version":1,"run_id":"%s","run_attempt":"%s","workflow_sha":"%s","repositories":%s}' \
        "$run_id" "$run_attempt" "$workflow_sha" "$repos_json"
}

# prepare_git_sources(manager, directory, state, priority, count, run_id, run_attempt, workflow_sha)
# Output: JSON index, JSON inventory, cursor
prepare_git_sources() {
    local directory="$1"
    local state_json="$2"
    local priority="$3"
    local count="$4"
    local run_id="$5"
    local run_attempt="$6"
    local workflow_sha="$7"

    local -a sources=()
    local -A grouped=()
    local -a candidates=()
    local -A by_repo=()
    local -A loaded=()
    local -a selected=()
    local cursor
    local pos
    local item
    local repo branch commit path language oid origin
    local blob
    local source_dir="$directory/sources"
    local -a inventory=()
    local raw digest target
    local name stem

    mkdir -p "$MANAGER_QUELLEN_DIR"

    # update(source)
    update() {
        local source="$1"
        local repo
        local mirror
        local url
        local result

        repo=$(printf '%s' "$source" | jq -r '.repo')
        mirror="$MANAGER_QUELLEN_DIR/${repo}.git"

        if [[ -d "$mirror" ]]; then
            result=$(_git "$mirror" remote update --prune 2>&1) || {
                echo "$repo: Quellspiegel nicht verfuegbar" >&2
                return 1
            }
        else
            url="https://github.com/$MANAGER_GITHUB_BENUTZER/$repo.git"
            result=$(_git "$mirror" clone --mirror --filter=blob:none "$url" "$mirror" 2>&1) || {
                echo "$repo: Quellspiegel nicht verfuegbar" >&2
                return 1
            }
        fi
    }

    # Run updates in parallel
    local -a update_futures=()
    for source in $(printf '%s\n' "${MANAGER_QUELLEN[@]}" | jq -c '.'); do
        {
            update "$source"
        } &
        update_futures+=($!)
    done

    for job in "${update_futures[@]}"; do
        wait "$job" || return $?
    done

    # Take snapshot
    local index_json
    index_json=$(snapshot "$run_id" "$run_attempt" "$workflow_sha")

    # list_branch(item)
    list_branch() {
        local item="$1"
        local repo="${item%% *}"
        local branch
        local commit
        local mirror="$MANAGER_QUELLEN_DIR/${repo}.git"
        local records=()
        local line
        local metadata raw_path
        local mode kind oid
        local path
        local language
        local pattern

        branch="${item#* }"
        branch="${branch% *}"
        commit="${item##* }"

        mapfile -t tree_lines < <(_git "$mirror" ls-tree -r -z --full-tree "$commit" | tr '\0' '\n')
        for line in "${tree_lines[@]}"; do
            metadata="${line%%$'\t'*}"
            raw_path="${line#*$'\t'}"
            mode="${metadata%% *}"
            kind="${metadata#* }"
            kind="${kind%% *}"
            oid="${metadata#* }"
            oid="${oid#* }"
            [[ -z "$raw_path" ]] && continue
            path=$(printf '%s' "$raw_path" | sed 's/\\\\\//\//g')
            if [[ "$kind" != "blob" ]] || [[ "$mode" != "100644" && "$mode" != "100755" ]]; then
                continue
            fi
            language="${MANAGER_QUELLSPRACHEN[$(printf '%s' "$path" | tr '[:upper:]' '[:lower:]' | sed 's/.*\.//')]}"
            [[ -z "$language" ]] && continue
            for pattern in "${MANAGER_AUSSCHLUSS[@]}"; do
                if [[ "/$path" == *"$pattern"* ]]; then
                    continue 2
                fi
            done
            if ! [[ "$oid" =~ ^[0-9a-f]{40}$ ]]; then
                echo "invalid Git blob identity" >&2
                return 1
            fi
            printf '%s\n' "$repo $branch $commit $path $language $oid"
        done
    }

    # Get all branches
    local -a branches=()
    local repo details branch data commit
    while IFS=$'\t' read -r repo details; do
        while IFS=$'\t' read -r branch data; do
            commit=$(printf '%s' "$data" | jq -r '.commit')
            branches+=("$repo $branch $commit")
        done < <(printf '%s' "$details" | jq -r 'to_entries[] | "\(.key)\t\(.value)"')
    done < <(printf '%s' "$index_json" | jq -r '.repositories | to_entries[] | "\(.key)\t\(.value)"')

    # Process branches in parallel
    local -a list_futures=()
    for item in "${branches[@]}"; do
        {
            list_branch "$item"
        } &
        list_futures+=($!)
    done

    for job in "${list_futures[@]}"; do
        wait "$job" || return $?
    done | while IFS=' ' read -r repo branch commit path language oid; do
        sources+=("$repo $branch $commit $path $language $oid")
    done

    # Group by oid
    local origin_list
    for item in "${sources[@]}"; do
        read -r repo branch commit path language oid <<< "$item"
        origin="$repo@$branch:$path"
        blob="$oid"
        if [[ -z "${grouped[$blob]+isset}" ]]; then
            local prioritaet
            prioritaet=$("$MANAGER_PRIORITAET_FUNC" "$path" "$language")
            grouped["$blob"]=$(printf '{"blob":"%s","repo":"%s","commit":"%s","path":"%s","sprache":"%s","herkunft":[],"prioritaet":"%s"}' \
                "$blob" "$repo" "$commit" "$path" "$language" "$prioritaet")
            origin_list=()
        else
            origin_list=($(printf '%s' "${grouped[$blob]}" | jq -r '.herkunft[]'))
        fi
        origin_list+=("$origin")
        grouped["$blob"]=$(printf '%s' "${grouped[$blob]}" | jq --argjson origins "$(printf '%s\n' "${origin_list[@]}" | jq -R . | jq -s .)" \
            '.herkunft = $origins')
    done

    # Filter and sort candidates
    local -a temp_candidates=()
    for blob in "${!grouped[@]}"; do
        item="${grouped[$blob]}"
        local prio
        prio=$(printf '%s' "$item" | jq -r '.prioritaet')
        if [[ "$priority" != "alle" ]] && [[ "$prio" != "$priority" ]]; then
            continue
        fi
        temp_candidates+=("$item")
    done

    # Sort by priority (high=0, medium=1, low=2) and then by basename
    mapfile -t candidates < <(printf '%s\n' "${temp_candidates[@]}" | sort -t$'\t' -k1,1 -k2,2 << EOF
$(printf '%s' "${temp_candidates[@]}" | while read -r item; do
    local prio name
    prio=$(printf '%s' "$item" | jq -r '.prioritaet')
    name=$(printf '%s' "$item" | jq -r '.path' | sed 's|.*/||')
    case "$prio" in
        high)   rank=0 ;;
        medium) rank=1 ;;
        low)    rank=2 ;;
        *)      rank=99 ;;
    esac
    printf '%s\t%s\t%s\n' "$rank" "$name" "$item"
done)
EOF
)

    # Apply cursor
    cursor=$(printf '%s' "$state_json" | jq -r ".auswahl_blob_cursor[\"$priority\"] // \"\"")
    if [[ -n "$cursor" && "$cursor" != "null" ]]; then
        pos=0
        for item in "${candidates[@]}"; do
            blob=$(printf '%s' "$item" | jq -r '.blob')
            if [[ "$blob" == "$cursor" ]]; then
                break
            fi
            ((pos++))
        done
        if (( pos < ${#candidates[@]} )); then
            # Rotate: from pos+1 to end, then from start to pos
            mapfile -t candidates < <(printf '%s\n' "${candidates[@]:pos+1}" "${candidates[@]:0:pos+1}")
        fi
    fi

    # Take first 'count' items
    mapfile -t selected < <(printf '%s\n' "${candidates[@]}" | head -n "$count")

    # Group by repo
    for item in "${selected[@]}"; do
        repo=$(printf '%s' "$item" | jq -r '.repo')
        by_repo["$repo"]+="$item"$'\n'
    done

    # read_blobs(pair)
    read_blobs() {
        local pair="$1"
        local repo="${pair%%:*}"
        local items_json="${pair#*:}"
        local mirror="$MANAGER_QUELLEN_DIR/${repo}.git"
        local -a items=()
        local -a checks=()
        local -a eligible=()
        local -a wanted=()
        local item
        local blob size
        local checks_output
        local line
        local fields
        local header
        local raw
        local result=()

        # Parse items
        while IFS=$'\n' read -r item; do
            [[ -z "$item" ]] && continue
            items+=("$item")
        done < <(printf '%s' "$items_json")

        # Request metadata
        local requested
        requested=$(printf '%s\n' "${items[@]}" | jq -r '.blob' | sed 's/$/\n/' | tr -d '\n')
        checks_output=$(_git "$mirror" cat-file --batch-check='%(objectname) %(objecttype) %(objectsize)' <<< "$requested")

        mapfile -t checks < <(printf '%s' "$checks_output" | tr '\n' '\n')
        if (( ${#checks[@]} != ${#items[@]} )); then
            echo "incomplete Git blob metadata" >&2
            return 1
        fi

        for item in "${items[@]}"; do
            line="${checks[0]}"; checks=("${checks[@]:1}")
            fields=($line)
            blob=$(printf '%s' "$item" | jq -r '.blob')
            if (( ${#fields[@]} != 3 )) || [[ "${fields[0]}" != "$blob" ]] || [[ "${fields[1]}" != "blob" ]]; then
                echo "invalid Git blob metadata" >&2
                return 1
            fi
            size="${fields[2]}"
            if (( size <= MANAGER_MAX_BYTES )); then
                eligible+=("$item:$size")
            fi
        done

        [[ ${#eligible[@]} -eq 0 ]] && return 0

        # Request blobs
        wanted=$(printf '%s\n' "${eligible[@]}" | cut -d: -f1 | sed 's/$/\n/' | tr -d '\n')
        local output
        output=$(_git "$mirror" cat-file --batch <<< "$wanted")

        local -A stream=()
        stream[data]="$output"
        stream[pos]=0

        for item_size in "${eligible[@]}"; do
            item="${item_size%:*}"
            size="${item_size#*:}"
            blob=$(printf '%s' "$item" | jq -r '.blob')

            # Read header
            local header_line
            header_line=$(sed -n '1p' <<< "${stream[data]}")
            stream[data]=$(sed '1d' <<< "${stream[data]}")
            header=($header_line)
            if (( ${#header[@]} != 3 )) || [[ "${header[0]}" != "$blob" ]] || [[ "${header[1]}" != "blob" ]] || [[ "${header[2]}" != "$size" ]]; then
                echo "invalid Git blob response" >&2
                return 1
            fi

            # Read raw data
            raw=$(head -c "$size" <<< "${stream[data]}")
            stream[data]=$(tail -c "+$((size + 1))" <<< "${stream[data]}")
            if [[ ${#raw} != "$size" ]] || [[ "${stream[data]:0:1}" != $'\n' ]]; then
                echo "incomplete Git blob response" >&2
                return 1
            fi
            stream[data]=${stream[data]#?} # remove newline

            result+=("$item:$raw")
        done

        # Output results
        for pair in "${result[@]}"; do
            printf '%s\n' "$pair"
        done
    }

    # Run read_blobs in parallel
    local -a read_futures=()
    for repo in "${!by_repo[@]}"; do
        {
            local result
            result=$(read_blobs "$repo:${by_repo[$repo]}")
            printf '%s\n' "$result"
        } &
        read_futures+=($!)
    done

    for job in "${read_futures[@]}"; do
        wait "$job" || return $?
    done | while IFS=':' read -r item raw; do
        blob=$(printf '%s' "$item" | jq -r '.blob')
        loaded["$blob"]="$raw"
    done

    # Build inventory
    mkdir -p "$source_dir"
    chmod 700 "$source_dir"

    for item in "${selected[@]}"; do
        blob=$(printf '%s' "$item" | jq -r '.blob')
        raw="${loaded[$blob]}"
        if [[ -z "$raw" ]]; then
            continue
        fi
        # Strip and check for empty
        if [[ -z "$(printf '%s' "$raw" | xargs)" ]]; then
            continue
        fi
        # Check for credentials
        if "$MANAGER_ENTHAELT_ZUGANGSDATEN_FUNC" "$raw"; then
            continue
        fi
        digest=$(printf '%s' "$raw" | sha256sum | cut -d' ' -f1)
        target="$source_dir/$digest"
        if [[ ! -f "$target" ]]; then
            write_private "$target" "$raw"
        fi
        path=$(printf '%s' "$item" | jq -r '.path')
        name=$(basename "$path")
        stem=${name%.*}
        language=$(printf '%s' "$item" | jq -r '.sprache')
        bytes=${#raw}
        herkunft=$(printf '%s' "$item" | jq -r '.herkunft | join(",")')
        prioritaet=$(printf '%s' "$item" | jq -r '.prioritaet')
        source_repo=$(printf '%s' "$item" | jq -r '.repo')
        source_commit=$(printf '%s' "$item" | jq -r '.commit')
        source_path=$(printf '%s' "$item" | jq -r '.path')

        inventory+=($(jq -n --arg hash "${digest:0:16}" --arg name "$name" --arg stem "$stem" \
            --arg sprache "$language" --argjson bytes "$bytes" --arg pfad "$target" \
            --arg herkunft "$herkunft" --arg prioritaet "$prioritaet" \
            --arg source_blob "$blob" --arg source_repo "$source_repo" \
            --arg source_commit "$source_commit" --arg source_path "$source_path" \
            --arg source_sha256 "$digest" \
            '{"hash":$hash,"name":$name,"stamm":$stem,"sprache":$sprache,"bytes":$bytes,"pfad":$pfad,"herkunft":($herkunft|split(",")),"prioritaet":$prioritaet,"css_only":false,"source_blob":$source_blob,"source_repo":$source_repo,"source_commit":$source_commit,"source_path":$source_path,"source_sha256":$source_sha256}'))
    done

    # Output
    printf '%s\n' "$index_json"
    printf '%s\n' "$(printf '%s\n' "${inventory[@]}" | jq -s .)"
    if (( ${#selected[@]} > 0 )); then
        printf '%s\n' "$(printf '%s' "${selected[-1]}" | jq -r '.blob')"
    else
        printf '%s\n' ""
    fi
}
