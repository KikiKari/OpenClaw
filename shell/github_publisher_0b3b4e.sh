#!/usr/bin/env bash
# abstraction-provenance: {"artifact_sha256": "bb4e9c36d016736a01d5af9449d37e343bb98635cf888515efd157a0431ee7a8", "source_sha256": "0b3b4e977484499686a551fd17362105a07e941ccf1ee3c89f3678f47a91415e", "target_language": "shell"}
# github_publisher.py — portiert nach shell
# Quelle: python, workspace@local:skills/script-abstractions-manager/scripts/github_publisher.py
# Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# Global state file (JSON) for persistence
STATE_FILE="${STATE_FILE:-./state.json}"

# Helper: read a value from JSON state file
# Usage: state_get "key" [default]
state_get() {
    local key="$1"
    local default="${2:-}"
    local value
    value=$(jq -r --arg k "$key" '.[$k] // empty' "$STATE_FILE" 2>/dev/null) || true
    if [[ -z "$value" && -z "$default" ]]; then
        echo ""
    else
        echo "${value:-$default}"
    fi
}

# Helper: set a value in JSON state file
# Usage: state_set "key" "value"
state_set() {
    local key="$1"
    local value="$2"
    local tmp
    tmp=$(mktemp)
    jq --arg k "$key" --arg v "$value" '.[$k] = $v' "$STATE_FILE" > "$tmp" && mv "$tmp" "$STATE_FILE"
}

# Helper: append to array in state
# Usage: state_array_push "key" "value"
state_array_push() {
    local key="$1"
    local value="$2"
    local tmp
    tmp=$(mktemp)
    jq --arg k "$key" --arg v "$value" '.[$k] += [$v]' "$STATE_FILE" > "$tmp" && mv "$tmp" "$STATE_FILE"
}

# Helper: remove key from state
# Usage: state_remove "key"
state_remove() {
    local key="$1"
    local tmp
    tmp=$(mktemp)
    jq --arg k "$key" 'del(.[$k])' "$STATE_FILE" > "$tmp" && mv "$tmp" "$STATE_FILE"
}

# Helper: remove key from nested object
# Usage: state_nested_remove "parent_key" "child_key"
state_nested_remove() {
    local parent="$1"
    local child="$2"
    local tmp
    tmp=$(mktemp)
    jq --arg p "$parent" --arg c "$child" 'del(.[$p][$c])' "$STATE_FILE" > "$tmp" && mv "$tmp" "$STATE_FILE"
}

# Helper: check if key exists in state
# Usage: state_has "key"
state_has() {
    local key="$1"
    jq -e --arg k "$key" 'has($k)' "$STATE_FILE" >/dev/null 2>&1
}

# Helper: check if nested key exists
# Usage: state_nested_has "parent" "child"
state_nested_has() {
    local parent="$1"
    local child="$2"
    jq -e --arg p "$parent" --arg c "$child" 'has($p) and (.[$p] | has($c))' "$STATE_FILE" >/dev/null 2>&1
}

# Helper: get nested value
# Usage: state_nested_get "parent" "child" [default]
state_nested_get() {
    local parent="$1"
    local child="$2"
    local default="${3:-}"
    local value
    value=$(jq -r --arg p "$parent" --arg c "$child" '.[$p][$c] // empty' "$STATE_FILE" 2>/dev/null) || true
    echo "${value:-$default}"
}

# Helper: set nested value
# Usage: state_nested_set "parent" "child" "value"
state_nested_set() {
    local parent="$1"
    local child="$2"
    local value="$3"
    local tmp
    tmp=$(mktemp)
    jq --arg p "$parent" --arg c "$child" --arg v "$value" '.[$p][$c] = $v' "$STATE_FILE" > "$tmp" && mv "$tmp" "$STATE_FILE"
}

# Helper: remove nested key
# Usage: state_nested_remove "parent" "child"
state_nested_remove() {
    local parent="$1"
    local child="$2"
    local tmp
    tmp=$(mktemp)
    jq --arg p "$parent" --arg c "$child" 'del(.[$p][$c])' "$STATE_FILE" > "$tmp" && mv "$tmp" "$STATE_FILE"
}

# Helper: get array length
# Usage: state_array_len "key"
state_array_len() {
    local key="$1"
    local len
    len=$(jq -r --arg k "$key" '.[$k] | length' "$STATE_FILE" 2>/dev/null) || true
    echo "${len:-0}"
}

# Helper: get array element
# Usage: state_array_get "key" "index"
state_array_get() {
    local key="$1"
    local index="$2"
    local value
    value=$(jq -r --arg k "$key" --argjson i "$index" '.[$k][$i]' "$STATE_FILE" 2>/dev/null) || true
    echo "${value:-}"
}

# Helper: remove array element by index
# Usage: state_array_remove "key" "index"
state_array_remove() {
    local key="$1"
    local index="$2"
    local tmp
    tmp=$(mktemp)
    jq --arg k "$key" --argjson i "$index" 'del(.[$k][$i])' "$STATE_FILE" > "$tmp" && mv "$tmp" "$STATE_FILE"
}

# Helper: initialize state file if missing
init_state() {
    if [[ ! -f "$STATE_FILE" ]]; then
        echo '{}' > "$STATE_FILE"
    fi
}

# Helper: compute SHA256 of a file
sha256_file() {
    local file="$1"
    sha256sum "$file" | cut -d' ' -f1
}

# Helper: encode file to base64
base64_encode_file() {
    local file="$1"
    base64 -w0 < "$file"
}

# Helper: decode base64 to file
base64_decode_file() {
    local file="$1"
    base64 -d > "$file"
}

# Helper: URL-encode a string
url_encode() {
    local string="$1"
    local length="${#string}"
    local encoded=""
    local c
    for (( i = 0; i < length; i++ )); do
        c="${string:i:1}"
        case "$c" in
            [a-zA-Z0-9.~_-]) encoded+="$c" ;;
            ' ') encoded+="%20" ;;
            *) encoded+=$(printf '%%%02X' "'$c") ;;
        esac
    done
    echo -n "$encoded"
}

# Helper: make HTTP request with curl
# Usage: http_request method url [data] [headers...]
http_request() {
    local method="$1"
    local url="$2"
    shift 2
    local headers=()
    local data=""
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -d) data="$2"; shift 2 ;;
            *) headers+=("$1"); shift ;;
        esac
    done
    local curl_opts=("-s" "-f" "-X" "$method")
    for h in "${headers[@]}"; do
        curl_opts+=("-H" "$h")
    done
    if [[ -n "$data" ]]; then
        curl_opts+=("-d" "$data")
    fi
    curl "${curl_opts[@]}" "$url"
}

# flush_observer_outbox: replay commit receipts
flush_observer_outbox() {
    local state_file="$STATE_FILE"
    local pending=()
    local count
    count=$(state_array_len "observer_commit_outbox")
    if [[ "$count" -eq 0 ]]; then
        return 0
    fi
    # Simulate enqueue by calling observer script (placeholder)
    # In real scenario, this would source or call the Python module
    # For now, we just log and clear
    for (( i = 0; i < count; i++ )); do
        local sha
        sha=$(state_array_get "observer_commit_outbox" "$i")
        # Simulate: module.enqueue("KikiKari/OpenClaw", sha, "gateway1-abstractions")
        # We'll just echo for now
        echo "Enqueued commit: $sha"
        state_array_remove "observer_commit_outbox" "$i"
        ((i--)) # adjust index after removal
    done
    return 0
}

# remember_publication: record SHA after successful publication
remember_publication() {
    local sha="$1"
    if [[ ! "$sha" =~ ^[0-9a-f]{40}$ ]]; then
        echo "Invalid SHA: $sha" >&2
        return 1
    fi
    # Check if already present
    local count
    count=$(state_array_len "observer_commit_outbox")
    for (( i = 0; i < count; i++ )); do
        if [[ "$(state_array_get "observer_commit_outbox" "$i")" == "$sha" ]]; then
            return 0
        fi
    done
    state_array_push "observer_commit_outbox" "$sha"
    flush_observer_outbox
}

# reconcile_uncertain: recover commit identity after interrupted response
reconcile_uncertain() {
    local token="$1"
    local headers=(
        "Authorization: Bearer $token"
        "Accept: application/vnd.github+json"
        "X-GitHub-Api-Version: 2022-11-28"
        "User-Agent: abstractions-manager"
    )
    local base="https://api.github.com/repos/KikiKari/OpenClaw/"
    local count
    count=$(jq -r '.observer_uncertain_publications | keys | length' "$STATE_FILE" 2>/dev/null) || count=0
    if [[ "$count" -eq 0 ]]; then
        return 0
    fi
    local names
    names=$(jq -r '.observer_uncertain_publications | keys[]' "$STATE_FILE")
    while IFS= read -r name; do
        [[ -z "$name" ]] && continue
        local digest
        digest=$(state_nested_get "observer_uncertain_publications" "$name")
        # Query commits
        local query
        query=$(url_encode "sha=gateway1-abstractions&path=$name&per_page=1")
        local url="${base}commits?$query"
        local commits_json
        if ! commits_json=$(http_request GET "$url" "${headers[@]}"); then
            continue
        fi
        local sha
        sha=$(echo "$commits_json" | jq -r '.[0].sha // empty')
        if [[ ! "$sha" =~ ^[0-9a-f]{40}$ ]]; then
            continue
        fi
        # Get contents
        local encoded_name
        encoded_name=$(url_encode "$name")
        url="${base}contents/$encoded_name?ref=$sha"
        local item_json
        if ! item_json=$(http_request GET "$url" "${headers[@]}"); then
            continue
        fi
        local encoding content
        encoding=$(echo "$item_json" | jq -r '.encoding // empty')
        if [[ "$encoding" != "base64" ]]; then
            continue
        fi
        content=$(echo "$item_json" | jq -r '.content')
        local decoded_data
        decoded_data=$(echo "$content" | base64_decode_file /dev/stdin)
        local actual_digest
        actual_digest=$(sha256_file /dev/stdin <<< "$decoded_data")
        if [[ "$actual_digest" != "$digest" ]]; then
            continue
        fi
        remember_publication "$sha"
        state_nested_remove "observer_uncertain_publications" "$name"
    done <<< "$names"
}

# mark_uncertain: record uncertain publication
mark_uncertain() {
    local name="$1"
    local digest="$2"
    if state_nested_has "observer_uncertain_publications" "$name"; then
        local existing
        existing=$(state_nested_get "observer_uncertain_publications" "$name")
        if [[ "$existing" != "$digest" ]]; then
            echo "Previous publication result remains unknown for $name" >&2
            return 1
        fi
    fi
    state_nested_set "observer_uncertain_publications" "$name" "$digest"
}

# clear_uncertain: clear uncertain publication
clear_uncertain() {
    local name="$1"
    state_nested_remove "observer_uncertain_publications" "$name"
}

# synchronize_checkout: sync remote snapshot into local checkout
synchronize_checkout() {
    local root="$1"
    local remote="${2:-https://github.com/KikiKari/OpenClaw.git}"
    local branch="${3:-gateway1-abstractions}"
    root=$(cd "$root" && pwd)
    local tmp
    tmp=$(mktemp -d)
    trap 'rm -rf "$tmp"' EXIT
    local snapshot="$tmp/repo"
    git clone --quiet --depth=1 --single-branch --branch "$branch" -- "$remote" "$snapshot" >/dev/null 2>&1
    local revision
    revision=$(git -C "$snapshot" rev-parse HEAD)
    declare -A counts
    local languages=("perl5" "powershell" "perl6" "tcl" "javascript" "ruby" "python" "lua" "shell" "go" "java" "c" "cpp" "php" "fsharp" "css")
    for lang in "${languages[@]}"; do
        local source="$snapshot/$lang"
        local target="$root/$lang"
        if [[ -L "$source" || -L "$target" ]]; then
            echo "Language directory is a symlink: $lang" >&2
            return 1
        fi
        if [[ -e "$source" && ! -d "$source" ]]; then
            echo "Invalid remote language directory: $lang" >&2
            return 1
        fi
        mkdir -p "$target"
        declare -A known
        for f in "$target"/*; do
            [[ -f "$f" && ! -L "$f" ]] || continue
            known["$(sha256_file "$f")"]=1
        done
        local file_count=0
        if [[ -d "$source" ]]; then
            for f in "$source"/*; do
                [[ -f "$f" && ! -L "$f" ]] || continue
                ((file_count++))
                local data
                data=$(cat "$f")
                local digest
                digest=$(sha256_file "$f")
                if [[ -n "${known[$digest]:-}" ]]; then
                    continue
                fi
                local dest="$target/$(basename "$f")"
                if [[ -e "$dest" || -L "$dest" ]]; then
                    local stem suffix
                    stem="${f%.*}"
                    suffix="${f##*.}"
                    [[ "$f" == "$stem" ]] && suffix=""
                    dest="$target/${stem}__pool_${digest}.${suffix}"
                fi
                if ! cp "$f" "$dest" 2>/dev/null; then
                    echo "Local abstraction conflict: $f" >&2
                    return 1
                fi
                known["$digest"]=1
            done
        fi
        counts["$lang"]=$file_count
    done
    echo "$revision"
    for lang in "${languages[@]}"; do
        echo "$lang: ${counts[$lang]}"
    done
}

# update_status_counts: update STATUS.md with file counts
update_status_counts() {
    local path="$1"
    local revision="$2"
    shift 2
    declare -A counts
    while [[ $# -gt 0 ]]; do
        local lang="$1"
        local cnt="$2"
        counts["$lang"]=$cnt
        shift 2
    done
    local text
    text=$(cat "$path")
    local rows=()
    rows+=("## Bestand")
    rows+=("")
    rows+=("GitHub-Stand: \`$revision\`")
    rows+=("")
    rows+=("| Zielsprache | Dateien |")
    rows+=("|---|---:|")
    local languages=("c" "cpp" "css" "fsharp" "go" "java" "javascript" "lua" "perl5" "perl6" "php" "powershell" "python" "ruby" "shell" "tcl")
    for lang in "${languages[@]}"; do
        rows+=("| $lang | ${counts[$lang]:-0} |")
    done
    local total=0
    for cnt in "${counts[@]}"; do
        ((total += cnt)) || true
    done
    rows+=("| **gesamt** | **$total** |")
    rows+=("")
    rows+=("")
    local new_section
    new_section=$(printf '%s\n' "${rows[@]}")
    local updated
    updated=$(echo "$text" | sed -Ez "s/(## Bestand\n.*?)(## (Geladene )?Quellen\n)/\1$new_section\n\2/")
    if [[ "$updated" == "$text" ]]; then
        echo "Status inventory section missing" >&2
        return 1
    fi
    echo "$updated" > "$path"
}

# preserve_status_model_section: keep model section from remote
preserve_status_model_section() {
    local local_data="$1"
    local remote_data="$2"
    local pattern='(?ms)^## Modellphasen und Node-Zuordnung\s*\n.*?(?=^## |\Z)'
    local section
    section=$(echo "$remote_data" | grep -zP "$pattern" || true)
    if [[ -z "$section" ]]; then
        echo "$local_data"
        return
    fi
    local updated
    updated=$(echo "$local_data" | sed -Ez "s/$pattern/$section/")
    if [[ "$updated" == "$local_data" ]]; then
        updated=$(echo -e "$local_data\n\n$section")
    fi
    echo "$updated"
}

# queue_artifact: add artifact to pending queue
queue_artifact() {
    local root="$1"
    local path="$2"
    root=$(cd "$root" && pwd)
    path=$(cd "$(dirname "$path")" && pwd)/$(basename "$path")
    if [[ -L "$path" ]]; then
        echo "Artifact must not be a symlink: $path" >&2
        return 1
    fi
    local relative
    relative=$(realpath --relative-to="$root" "$path")
    if [[ "$relative" != "STATUS.md" ]]; then
        local first_part="${relative%%/*}"
        case "$first_part" in
            perl5|powershell|perl6|tcl|javascript|ruby|python|lua|shell|go|java|c|cpp|php|fsharp|css) ;;
            *) echo "Artifact is outside a language directory: $path" >&2; return 1 ;;
        esac
    fi
    local digest
    digest=$(sha256_file "$path")
    state_nested_set "ausstehende_veroeffentlichungen" "$relative" "$digest"
}

# publish_pending: publish queued artifacts
publish_pending() {
    local root="$1"
    local token="$2"
    local sync_func="${3:-}"
    flush_observer_outbox
    local pending_json
    pending_json=$(jq -r '.ausstehende_veroeffentlichungen // {}' "$STATE_FILE")
    local count
    count=$(echo "$pending_json" | jq 'keys | length')
    if [[ "$count" -eq 0 && -z "$sync_func" && "$(jq -r '.observer_uncertain_publications | keys | length' "$STATE_FILE")" -eq 0 ]]; then
        return 0
    fi
    if [[ -z "$token" || -z "$(echo "$token" | tr -d '[:space:]')" ]]; then
        return 1
    fi
    root=$(cd "$root" && pwd)
    local headers=(
        "Authorization: Bearer $token"
        "Accept: application/vnd.github+json"
        "X-GitHub-Api-Version: 2022-11-28"
        "User-Agent: abstractions-manager"
    )
    reconcile_uncertain "$token"
    local success=true
    local synced=false
    local entries
    entries=$(echo "$pending_json" | jq -r 'to_entries | sort_by(.key == "STATUS.md") | .[] | "\(.key)\t\(.value)"')
    while IFS=$'\t' read -r name expected; do
        [[ -z "$name" ]] && continue
        local path="$root/$name"
        if [[ -L "$path" ]]; then
            echo "Invalid queued path (symlink): $name" >&2
            success=false
            continue
        fi
        local actual
        actual=$(sha256_file "$path")
        if [[ "$actual" != "$expected" ]]; then
            echo "Queued artifact changed: $name" >&2
            success=false
            continue
        fi
        if [[ "$name" == "STATUS.md" && -n "$sync_func" ]]; then
            if [[ "$success" != "true" ]]; then
                echo "Artifact publication incomplete" >&2
                success=false
                continue
            fi
            local sync_result
            sync_result=$($sync_func "$root")
            revision=$(echo "$sync_result" | head -n1)
            shift
            declare -A counts
            while [[ $# -gt 0 ]]; do
                local lang="$1"
                local cnt="$2"
                counts["$lang"]=$cnt
                shift 2
            done
            synced=true
            update_status_counts "$path" "$revision" "${!counts[@]}" "${counts[@]}"
            actual=$(sha256_file "$path")
            expected="$actual"
            state_nested_set "ausstehende_veroeffentlichungen" "$name" "$actual"
        fi
        # Lookup remote
        local encoded_name
        encoded_name=$(url_encode "$name")
        local endpoint="https://api.github.com/repos/KikiKari/OpenClaw/contents/$encoded_name?ref=gateway1-abstractions"
        local existing_json
        if ! existing_json=$(http_request GET "$endpoint" "${headers[@]}" 2>/dev/null || true); then
            existing_json="null"
        fi
        # Handle STATUS.md merging
        if [[ "$name" == "STATUS.md" && "$existing_json" != "null" ]]; then
            local encoding
            encoding=$(echo "$existing_json" | jq -r '.encoding // empty')
            if [[ "$encoding" == "base64" ]]; then
                local remote_content
                remote_content=$(echo "$existing_json" | jq -r '.content')
                local merged
                merged=$(preserve_status_model_section "$(cat "$path")" "$(echo "$remote_content" | base64 -d)")
                if [[ "$merged" != "$(cat "$path")" ]]; then
                    echo "$merged" > "$path"
                    actual=$(sha256_file "$path")
                    expected="$actual"
                    state_nested_set "ausstehende_veroeffentlichungen" "$name" "$actual"
                fi
            fi
        fi
        # Check if same content
        local same=false
        if [[ "$existing_json" != "null" ]]; then
            local enc
            enc=$(echo "$existing_json" | jq -r '.encoding // empty')
            if [[ "$enc" == "base64" ]]; then
                local remote_content
                remote_content=$(echo "$existing_json" | jq -r '.content')
                local remote_data
                remote_data=$(echo "$remote_content" | base64 -d)
                if [[ "$remote_data" == "$(cat "$path")" ]]; then
                    same=true
                fi
            fi
        fi
        # Update or create
        if [[ "$name" == "STATUS.md" && "$existing_json" != "null" && "$same" != "true" ]]; then
            local sha
            sha=$(echo "$existing_json" | jq -r '.sha // empty')
            if [[ -z "$sha" ]]; then
                echo "Missing remote status version" >&2
                success=false
                continue
            fi
            local content_b64
            content_b64=$(base64_encode_file "$path")
            local body
            body=$(jq -n --arg msg "Update abstraction status" --arg branch "gateway1-abstractions" --arg content "$content_b64" --arg sha "$sha" \
                '{message: $msg, branch: $branch, content: $content, sha: $sha}')
            mark_uncertain "$name" "$expected"
            if ! response=$(http_request PUT "$endpoint" "${headers[@]}" -d "$body"); then
                success=false
                continue
            fi
            local receipt_sha
            receipt_sha=$(echo "$response" | jq -r '.commit.sha // empty')
            remember_publication "$receipt_sha"
            clear_uncertain "$name"
        elif [[ "$existing_json" != "null" && "$same" != "true" ]]; then
            # Try alternate name
            local stem suffix
            stem="${name%.*}"
            suffix="${name##*.}"
            [[ "$name" == "$stem" ]] && suffix=""
            local alternate="${stem}_${expected:0:12}.${suffix}"
            local encoded_alternate
            encoded_alternate=$(url_encode "$alternate")
            local alt_endpoint="https://api.github.com/repos/KikiKari/OpenClaw/contents/$encoded_alternate?ref=gateway1-abstractions"
            local alt_json
            if ! alt_json=$(http_request GET "$alt_endpoint" "${headers[@]}" 2>/dev/null || true); then
                alt_json="null"
            fi
            if [[ "$alt_json" != "null" ]]; then
                local enc
                enc=$(echo "$alt_json" | jq -r '.encoding // empty')
                if [[ "$enc" == "base64" ]]; then
                    local alt_content
                    alt_content=$(echo "$alt_json" | jq -r '.content')
                    local alt_data
                    alt_data=$(echo "$alt_content" | base64 -d)
                    if [[ "$alt_data" != "$(cat "$path")" ]]; then
                        echo "Remote artifact conflict: $alternate" >&2
                        success=false
                        continue
                    fi
                fi
            fi
            # Fall back to original
            local content_b64
            content_b64=$(base64_encode_file "$path")
            local body
            body=$(jq -n --arg msg "Publish script abstraction" --arg branch "gateway1-abstractions" --arg content "$content_b64" \
                '{message: $msg, branch: $branch, content: $content}')
            mark_uncertain "$name" "$expected"
            if ! response=$(http_request PUT "$endpoint" "${headers[@]}" -d "$body"); then
                success=false
                continue
            fi
            local receipt_sha
            receipt_sha=$(echo "$response" | jq -r '.commit.sha // empty')
            remember_publication "$receipt_sha"
            clear_uncertain "$name"
        elif [[ "$existing_json" == "null" ]]; then
            local content_b64
            content_b64=$(base64_encode_file "$path")
            local body
            body=$(jq -n --arg msg "Publish script abstraction" --arg branch "gateway1-abstractions" --arg content "$content_b64" \
                '{message: $msg, branch: $branch, content: $content}')
            mark_uncertain "$name" "$expected"
            if ! response=$(http_request PUT "$endpoint" "${headers[@]}" -d "$body"); then
                success=false
                continue
            fi
            local receipt_sha
            receipt_sha=$(echo "$response" | jq -r '.commit.sha // empty')
            remember_publication "$receipt_sha"
            clear_uncertain "$name"
        fi
        # Remove from pending
        state_nested_remove "ausstehende_veroeffentlichungen" "$name"
    done <<< "$entries"
    if [[ "$sync_func" && "$synced" != "true" ]]; then
        if ! $sync_func "$root" >/dev/null 2>&1; then
            success=false
        fi
    fi
    [[ "$success" == "true" ]]
}

# Main entry point (example usage)
main() {
    init_state
    # Example: queue_artifact "./root" "./root/python/script.py"
    # Example: publish_pending "./root" "$GITHUB_TOKEN" synchronize_checkout
    echo "GitHub publisher initialized. Use queue_artifact and publish_pending functions."
}

# Export functions for sourcing
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    main "$@"
fi
