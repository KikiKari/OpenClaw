#!/usr/bin/env bash
# abstraction-provenance: {"artifact_sha256": "ae0902e9c59ec9e2ab69e8db33e2dfcbb27b008312c81a746d9446c0cb819f6c", "source_sha256": "43893da7a369d263cc790a04340e3ed1d70cb88ee6d81cdd172ddcdedb8ac1d2", "target_language": "shell"}
# check-src-extension-import-boundary.mjs — portiert nach shell
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-src-extension-import-boundary.mjs
# Erzeugt: 2026-12-03 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# Resolve repository root
repo_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../" && pwd)

# Define bundled plugin path prefix
bundled_plugin_prefix="src/bundled-plugins"

# Function to normalize repository path
normalize_repo_path() {
  local file="$1"
  local normalized=$(realpath "$file" | sed "s|$repo_root/||")
  echo "$normalized"
}

# Function to skip test files
should_skip_file() {
  local file="$1"
  [[ "$file" == *".test.ts" || "$file" == *".test.tsx" || "$file" == *".e2e.test.ts" || "$file" == *".e2e.test.tsx" ]]
}

# Function to check if file should be parsed
should_parse_source() {
  local file="$1"
  [[ "$file" == *"$bundled_plugin_prefix"* ]]
}

# Function to scan import boundary violations
scan_import_boundary_violations() {
  local file="$1"
  local entries=()

  # Simulate visiting module specifiers (simplified)
  # In a real scenario, this would parse TypeScript files
  while IFS= read -r line; do
    if [[ "$line" =~ ^import\s+['"]([^'"]+)['"] ]]; then
      local specifier="${BASH_REMATCH[1]}"
      local resolved_path="$repo_root/$specifier"
      
      if [[ "$resolved_path" == "$repo_root/$bundled_plugin_prefix"* ]]; then
        local relative_file=$(normalize_repo_path "$file")
        local line_number=$(grep -n "$line" "$file" | cut -d: -f1)
        
        entries+=(
          "file:$relative_file"
          "line:$line_number"
          "kind:import"
          "specifier:$specifier"
          "resolvedPath:$resolved_path"
          "reason:imports bundled plugin file from src boundary"
        )
      fi
    fi
  done < "$file"

  echo "${entries[@]}"
}

# Main function
main() {
  local json=false
  local args=("${@:-$@}")

  if [[ " ${args[*]} " == *" --json "* ]]; then
    json=true
  fi

  # Collect TypeScript files from source roots
  local source_roots=("$repo_root/src")
  local files=()
  for root in "${source_roots[@]}"; do
    files+=($(find "$root" -type f -name "*.ts" -o -name "*.tsx"))
  done

  # Filter out test files
  local filtered_files=()
  for file in "${files[@]}"; do
    if ! should_skip_file "$(normalize_repo_path "$file")"; then
      filtered_files+=("$file")
    fi
  done

  # Process each file
  local inventory=()
  for file in "${filtered_files[@]}"; do
    local violations=($(scan_import_boundary_violations "$file"))
    for entry in "${violations[@]}"; do
      inventory+=("$entry")
    done
  done

  # Format output
  if $json; then
    echo "{ \"inventory\": [$(printf ",\n" "${inventory[@]}")]}"
  else
    if [ "${#inventory[@]}" -eq 0 ]; then
      echo "Rule: production src/** must not import bundled plugin files"
      echo "No src import boundary violations found."
      echo "Boundary is clean."
    else
      echo "Rule: production src/** must not import bundled plugin files"
      echo "Src extension import boundary inventory:"
      local active_file=""
      for entry in "${inventory[@]}"; do
        local key="${entry%%:*}"
        local value="${entry#*:}"
        
        if [ "$key" == "file" ]; then
          active_file="$value"
          echo "$active_file"
        fi
        
        case "$key" in
          "line") echo "  - line $value [${entry#*:}] ${entry#*:}" ;;
          "specifier") echo "    specifier: $value" ;;
          "resolvedPath") echo "    resolved: $value" ;;
        esac
      done
      echo "Boundary has violations."
    fi
  fi

  return [ "${#inventory[@]}" -eq 0 ] && echo 0 || echo 1
}

# Run main function
main "$@"
