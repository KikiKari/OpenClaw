#!/usr/bin/env bash
# abstraction-provenance: {"artifact_sha256": "d8732618bfa3a561e510e6b1e97b98014a9adb8f3516b151e5c2d00750b36a55", "source_sha256": "a2bb6cadad0221dc458ec39d8757c24436eae2b030a5fe4dab46372ffa53b9fb", "target_language": "shell"}
# check-test-helper-extension-import-boundary.mjs — portiert nach shell
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-test-helper-extension-import-boundary.mjs
# Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# This script checks that test helpers do not import bundled plugin files directly.
# It mimics the behavior of the original JavaScript version.

# Configuration
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
SCAN_ROOTS=("$REPO_ROOT/test/helpers")

# Constants
BUNDLED_PLUGIN_PATH_PREFIX="packages/vscode-js-profile-core/src"

# Cache for inventory
declare -a CACHED_INVENTORY=()

# Function to normalize a path relative to repo root
normalize_repo_path() {
  local repo_root="$1"
  local file_path="$2"
  echo "${file_path#$repo_root/}"
}

# Function to resolve a specifier relative to a file
resolve_repo_specifier() {
  local repo_root="$1"
  local specifier="$2"
  local file_path="$3"

  # If it's a relative path, resolve it relative to the current file
  if [[ "$specifier" == ./* || "$specifier" == ../* ]]; then
    local base_dir
    base_dir="$(dirname "$file_path")"
    echo "$(realpath -m "$base_dir/$specifier")"
  elif [[ "$specifier" == /* ]]; then
    # Absolute path within repo
    echo "$repo_root$specifier"
  else
    # Node module or other specifier - we don't resolve these
    echo ""
  fi
}

# Function to check if a resolved path starts with bundled plugin prefix
is_bundled_plugin_import() {
  local resolved_path="$1"
  [[ "$resolved_path" == "$BUNDLED_PLUGIN_PATH_PREFIX"* ]]
}

# Function to classify the reason for import
classify_resolved_extension_reason() {
  local kind="$1"
  case "$kind" in
    export)
      echo "re-exports bundled plugin file from test helper boundary"
      ;;
    dynamic-import)
      echo "dynamically imports bundled plugin file from test helper boundary"
      ;;
    *)
      echo "imports bundled plugin file from test helper boundary"
      ;;
  esac
}

# Function to scan for import boundary violations in a TypeScript file
scan_import_boundary_violations() {
  local file_path="$1"
  local relative_file
  relative_file="$(normalize_repo_path "$REPO_ROOT" "$file_path")"

  # Use grep and sed to find import-like statements
  # This is a simplified parser compared to TypeScript AST traversal
  while IFS= read -r line; do
    local line_number
    line_number=$(echo "$line" | cut -d':' -f1)

    # Match import statements
    if [[ "$line" =~ (import|from)[[:space:]]+[\"'](\.\.?/.*)[\"'] ]]; then
      local specifier="${BASH_REMATCH[2]}"
      local resolved_path
      resolved_path="$(resolve_repo_specifier "$REPO_ROOT" "$specifier" "$file_path")"

      if is_bundled_plugin_import "$resolved_path"; then
        local reason
        reason=$(classify_resolved_extension_reason "import")
        echo "$relative_file:$line_number:import:$specifier:$resolved_path:$reason"
      fi
    fi

    # Match export statements
    if [[ "$line" =~ export[[:space:]]+.*[[:space:]]+from[[:space:]]+[\"'](\.\.?/.*)[\"'] ]]; then
      local specifier="${BASH_REMATCH[1]}"
      local resolved_path
      resolved_path="$(resolve_repo_specifier "$REPO_ROOT" "$specifier" "$file_path")"

      if is_bundled_plugin_import "$resolved_path"; then
        local reason
        reason=$(classify_resolved_extension_reason "export")
        echo "$relative_file:$line_number:export:$specifier:$resolved_path:$reason"
      fi
    fi

    # Match dynamic imports
    if [[ "$line" =~ import\([\"'](\.\.?/.*)[\"']\) ]]; then
      local specifier="${BASH_REMATCH[1]}"
      local resolved_path
      resolved_path="$(resolve_repo_specifier "$REPO_ROOT" "$specifier" "$file_path")"

      if is_bundled_plugin_import "$resolved_path"; then
        local reason
        reason=$(classify_resolved_extension_reason "dynamic-import")
        echo "$relative_file:$line_number:dynamic-import:$specifier:$resolved_path:$reason"
      fi
    fi
  done < <(grep -n "import\|export" "$file_path")
}

# Function to collect all TypeScript files from roots
collect_typescript_files_from_roots() {
  local roots=("$@")
  find "${roots[@]}" -name "*.ts" -o -name "*.tsx" | sort
}

# Function to format inventory in human-readable form
format_inventory_human() {
  local inventory=("$@")
  
  if [ ${#inventory[@]} -eq 0 ]; then
    echo "Rule: test/helpers/** must not import bundled plugin files directly"
    echo "No test-helper import boundary violations found."
    return
  fi

  echo "Rule: test/helpers/** must not import bundled plugin files directly"
  echo "Test-helper extension import boundary inventory:"
  
  local last_file=""
  for entry in "${inventory[@]}"; do
    IFS=':' read -r file line kind specifier resolved_path reason <<< "$entry"
    
    if [[ "$file" != "$last_file" ]]; then
      echo "$file"
      last_file="$file"
    fi
    
    echo "  - line $line [$kind] $reason"
    echo "    specifier: $specifier"
    echo "    resolved: $resolved_path"
  done
}

# Main function
main() {
  local json=false
  
  # Parse arguments
  while [[ $# -gt 0 ]]; do
    case $1 in
      --json)
        json=true
        shift
        ;;
      *)
        shift
        ;;
    esac
  done

  # Collect TypeScript files
  mapfile -t files < <(collect_typescript_files_from_roots "${SCAN_ROOTS[@]}")

  # Scan each file for violations
  declare -a inventory=()
  for file in "${files[@]}"; do
    while IFS= read -r violation; do
      if [[ -n "$violation" ]]; then
        inventory+=("$violation")
      fi
    done < <(scan_import_boundary_violations "$file")
  done

  # Sort inventory by file name
  if [ ${#inventory[@]} -gt 0 ]; then
    printf '%s\n' "${inventory[@]}" | sort > /tmp/inventory_sorted.txt
    mapfile -t inventory < /tmp/inventory_sorted.txt
    rm /tmp/inventory_sorted.txt
  fi

  # Output results
  if $json; then
    echo "["
    local first=true
    for entry in "${inventory[@]}"; do
      if ! $first; then
        echo ","
      fi
      first=false
      
      IFS=':' read -r file line kind specifier resolved_path reason <<< "$entry"
      cat <<EOF
  {
    "file": "$file",
    "line": $line,
    "kind": "$kind",
    "specifier": "$specifier",
    "resolvedPath": "$resolved_path",
    "reason": "$reason"
  }
EOF
    done
    echo "]"
  else
    format_inventory_human "${inventory[@]}"
    if [ ${#inventory[@]} -eq 0 ]; then
      echo "Boundary is clean."
      exit 0
    else
      echo "Boundary has violations."
      exit 1
    fi
  fi
}

# Run main function with all arguments
main "$@"
