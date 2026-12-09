#!/bin/bash
# abstraction-provenance: {"artifact_sha256": "36371c728f8b4a8bf980dcf326e5c916806068c6f41222f2fe2f9f62e6a3c35d", "source_sha256": "78c6b303733834ed5779c14a6e4cfb695efe1c572bc07ebb58f9b654f9916e12", "target_language": "shell"}
# Update-ModelChains.ps1 — portiert nach shell
# Quelle: powershell, OpenClaw@gateway1:abstraction-manager/container/Update-ModelChains.ps1
# Erzeugt: 2026-12-09 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# Run in an administrative shell on the Windows Docker host (via WSL or similar).
# Updates both running containers.

revision='b75cb5653e29c7af7532473274d024e3f095a616'
expected='ee4e993a507eab9251d0daa7855adbaaf24e62a9636abf4dc78b1ccb4cca33ea'
directory="$LOCALAPPDATA/AbstractionManager/model-chains"
mkdir -p "$directory"
updater="$directory/update-model-chains.py"

# Download updater script
curl -sSfL "https://raw.githubusercontent.com/KikiKari/OpenClaw/$revision/abstraction-manager/container/update-model-chains.py" -o "$updater"

# Verify checksum
actual=$(sha256sum "$updater" | cut -d' ' -f1)
if [[ "$actual" != "$expected" ]]; then
    echo "Updater checksum mismatch." >&2
    exit 1
fi

# Helper function to run docker commands
docker_exec() {
    docker "$@"
    if [[ $? -ne 0 ]]; then
        echo "Docker failed: $*" >&2
        exit 1
    fi
}

targets=('openclaw-node' 'abstractions-manager')
declare -A containers_info
declare -A containers_python

# First pass: validate containers and copy updater
for name in "${targets[@]}"; do
    # Check container is running
    state=$(docker_exec inspect --format='{{.State.Running}}' "$name")
    if [[ "$state" != "true" ]]; then
        echo "$name is not running. Start the existing container and rerun." >&2
        exit 1
    fi

    # Find Python interpreter
    python_path=$(docker_exec exec "$name" sh -c 'command -v python3 || command -v python' || true)
    if [[ -z "$python_path" ]]; then
        echo "No Python in $name; nothing has been changed." >&2
        exit 1
    fi
    python_path=$(echo "$python_path" | head -n1 | tr -d '[:space:]')

    # Store info
    containers_info["$name"]=$(docker_exec inspect "$name")
    containers_python["$name"]="$python_path"

    # Copy updater to container
    docker_exec cp "$updater" "${name}:/tmp/update-model-chains.py"

    # Validate container by running updater in check mode
    docker_exec exec --user 0 "$name" "$python_path" /tmp/update-model-chains.py | tee /dev/stderr
done

# Second pass: apply updates
for name in "${targets[@]}"; do
    info="${containers_info[$name]}"
    python="${containers_python[$name]}"

    # Apply updates
    docker_exec exec --user 0 "$name" "$python" /tmp/update-model-chains.py --apply | tee /dev/stderr

    # Copy report back
    report_path="$directory/${name}-models.json"
    docker_exec cp "${name}:/tmp/abstraction-model-update.json" "$report_path"

    # Parse report
    report=$(cat "$report_path")

    # Prepare build directory
    build_dir="$directory/${name}-image"
    mkdir -p "$build_dir"

    # Build Dockerfile
    image_name=$(echo "$info" | jq -r '.[0].Image')
    dockerfile=("FROM $image_name")

    index=0
    while IFS= read -r -d '' file; do
        path=$(echo "$file" | jq -r '.path')
        backup=$(echo "$file" | jq -r '.backup // empty')
        uid=$(echo "$file" | jq -r '.uid')
        gid=$(echo "$file" | jq -r '.gid')
        mode=$(echo "$file" | jq -r '.mode')

        # Backup if present
        if [[ -n "$backup" ]]; then
            docker_exec cp "${name}:${backup}" "$directory/${name}-backup-${index}.py"
        fi

        # Check if path is mounted
        mounted=false
        mounts=$(echo "$info" | jq -r '.[0].Mounts[] | select(.Destination != null) | .Destination')
        while IFS= read -r dest; do
            if [[ "$path" == "$dest" ]] || [[ "$path" == "$dest/"* ]]; then
                mounted=true
                break
            fi
        done <<< "$mounts"

        if [[ "$mounted" == "false" ]]; then
            local_name="model-${index}.py"
            docker_exec cp "${name}:${path}" "$build_dir/$local_name"
            copy_paths_json=$(printf '%s\n%s' "$local_name" "$path" | jq -R -s -c 'split("\n")')
            dockerfile+=("COPY --chown=${uid}:${gid} --chmod=${mode} $copy_paths_json")
        fi

        ((index++)) || true
    done < <(echo "$report" | jq -c '.[]' | tr '\n' '\0')

    # Build image if needed
    if [[ ${#dockerfile[@]} -gt 1 ]]; then
        short_expected="${expected:0:12}"
        image="local/${name}:model-chains-${short_expected}"
        printf '%s\n' "${dockerfile[@]}" > "$build_dir/Dockerfile"
        docker_exec build --pull=false --tag "$image" "$build_dir" | tee /dev/stderr
        echo "Image for future recreation: $image"
        echo "Use this image in the existing Compose/start configuration; current volume contents and container files are already updated."
    fi

    # Recheck before restart
    docker_exec exec --user 0 "$name" "$python" /tmp/update-model-chains.py --idle
    exit_code=$?
    if [[ $exit_code -eq 0 ]]; then
        docker_exec restart --timeout 30 "$name" | tee /dev/stderr
    elif [[ $exit_code -eq 3 ]]; then
        echo "$name has active work; it will load the updated Python modules on its next worker/manager process. No restart performed."
    else
        echo "Could not recheck $name before restart." >&2
        exit 1
    fi

    # Final run to ensure everything is loaded
    docker_exec exec --user 0 "$name" "$python" /tmp/update-model-chains.py | tee /dev/stderr
done

# Third pass: smoke tests
for name in "${targets[@]}"; do
    python="${containers_python[$name]}"
    docker_exec exec --user 0 "$name" "$python" /tmp/update-model-chains.py --smoke | tee /dev/stderr
done

echo "Reports: $directory"
echo 'No model weights were removed. The Windows Companion app was not modified.'
