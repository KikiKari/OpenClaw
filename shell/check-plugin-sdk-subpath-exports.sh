#!/usr/bin/env bash
# abstraction-provenance: {"artifact_sha256": "814da6c48ea6c464f78fb47dfb56c00ad62f30a8d0d2b1fe6622eae107a89469", "source_sha256": "85597ef1ef098f52d77d29971a1d5a46413acf4626a4082cb0d9737d56a44733", "target_language": "shell"}
# check-plugin-sdk-subpath-exports.mjs — portiert nach shell
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-plugin-sdk-subpath-exports.mjs
# Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# Helper function to get the directory of this script
get_script_dir() {
  local source="${BASH_SOURCE[0]}"
  while [[ -h "$source" ]]; do
    local dir="$(cd -P "$(dirname "$source")" && pwd)"
    source="$(readlink "$source")"
    [[ $source != /* ]] && source="$dir/$source"
  done
  cd -P "$(dirname "$source")" && pwd
}

repo_root=$(get_script_dir)/..
scan_roots=("$repo_root/src" "$repo_root/extensions" "$repo_root/scripts" "$repo_root/test")

# Read package exports from package.json
read_package_exports() {
  local package_json="$repo_root/package.json"
  if [[ ! -f "$package_json" ]]; then
    echo "Error: $package_json not found." >&2
    exit 1
  fi

  # Use jq to extract keys starting with ./plugin-sdk/ and remove prefix
  jq -r '.exports | keys[] | select(startswith("./plugin-sdk/")) | .[13:]' "$package_json" 2>/dev/null || true
}

# Read entrypoints from plugin-sdk-entrypoints.json
read_entrypoints() {
  local entrypoints_file="$repo_root/scripts/lib/plugin-sdk-entrypoints.json"
  if [[ ! -f "$entrypoints_file" ]]; then
    echo "Error: $entrypoints_file not found." >&2
    exit 1
  fi

  # Filter out "index" entries
  jq -r '.[] | select(. != "index")' "$entrypoints_file" 2>/dev/null || true
}

# Normalize repo path relative to repo root
normalize_repo_path() {
  local full_path="$1"
  realpath --relative-to="$repo_root" "$full_path"
}

# Parse plugin SDK subpath from specifier
parse_plugin_sdk_subpath() {
  local specifier="$1"
  if [[ $specifier == openclaw/plugin-sdk/* ]]; then
    local subpath="${specifier#openclaw/plugin-sdk/}"
    if [[ -n $subpath ]]; then
      echo "$subpath"
    else
      echo "null"
    fi
  else
    echo "null"
  fi
}

# Collect TypeScript files recursively from scan roots
collect_typescript_files() {
  local include_tests="$1"
  local files=()

  for root in "${scan_roots[@]}"; do
    if [[ -d "$root" ]]; then
      while IFS= read -r -d '' file; do
        files+=("$file")
      done < <(find "$root" -name "*.ts" -type f -print0)
      
      if [[ "$include_tests" == "true" ]]; then
        while IFS= read -r -d '' file; do
          files+=("$file")
        done < <(find "$root" -name "*.tsx" -type f -print0)
      fi
    fi
  done

  # Sort files by normalized repo path
  printf '%s\n' "${files[@]}" | sort -t$'\0' -z | while IFS= read -r -d '' file; do
    echo "$(normalize_repo_path "$file"):$file"
  done | sort | cut -d: -f2
}

# Extract import/export specifiers using grep and sed
extract_specifiers() {
  local file="$1"
  # Match import/export statements that reference openclaw/plugin-sdk/
  grep -E "(import|export).*['\"]openclaw/plugin-sdk/" "$file" | \
    sed -E "s/.*['\"](openclaw\/plugin-sdk\/[^'\"]*)['\"].*/\1/" | \
    grep -v "^$" || true
}

# Get line number of a specifier in a file
get_line_number() {
  local file="$1"
  local specifier="$2"
  grep -n "$specifier" "$file" | head -n1 | cut -d: -f1 || echo "1"
}

# Compare violations for sorting
compare_violations() {
  local left_file="$1"
  local left_line="$2"
  local left_kind="$3"
  local left_specifier="$4"
  local left_subpath="$5"
  local right_file="$6"
  local right_line="$7"
  local right_kind="$8"
  local right_specifier="$9"
  local right_subpath="${10}"

  if [[ "$left_file" != "$right_file" ]]; then
    if [[ "$left_file" < "$right_file" ]]; then
      return 0
    else
      return 1
    fi
  elif [[ "$left_line" -ne "$right_line" ]]; then
    if [[ "$left_line" -lt "$right_line" ]]; then
      return 0
    else
      return 1
    fi
  elif [[ "$left_kind" != "$right_kind" ]]; then
    if [[ "$left_kind" < "$right_kind" ]]; then
      return 0
    else
      return 1
    fi
  elif [[ "$left_specifier" != "$right_specifier" ]]; then
    if [[ "$left_specifier" < "$right_specifier" ]]; then
      return 0
    else
      return 1
    fi
  elif [[ "$left_subpath" < "$right_subpath" ]]; then
    return 0
  else
    return 1
  fi
}

# Main collection logic
collect_violations() {
  local entrypoints_str
  entrypoints_str=$(read_entrypoints)
  local exports_str
  exports_str=$(read_package_exports)

  # Convert to arrays
  mapfile -t entrypoints <<<"$entrypoints_str"
  mapfile -t exports <<<"$exports_str"

  # Create associative arrays for faster lookup
  declare -A entrypoints_map
  declare -A exports_map
  
  for e in "${entrypoints[@]}"; do
    entrypoints_map["$e"]=1
  done
  
  for e in "${exports[@]}"; do
    exports_map["$e"]=1
  done

  local files
  files=$(collect_typescript_files true)
  
  local violations=()
  
  while IFS= read -r file; do
    if [[ -z "$file" ]]; then
      continue
    fi
    
    # Extract all specifiers from the file
    local specifiers
    specifiers=$(extract_specifiers "$file" 2>/dev/null || true)
    
    while IFS= read -r specifier; do
      if [[ -z "$specifier" ]]; then
        continue
      fi
      
      local subpath
      subpath=$(parse_plugin_sdk_subpath "$specifier")
      
      if [[ "$subpath" == "null" ]]; then
        continue
      fi
      
      local missing_from=()
      
      if [[ -z "${entrypoints_map[$subpath]:-}" ]]; then
        missing_from+=("scripts/lib/plugin-sdk-entrypoints.json")
      fi
      
      if [[ -z "${exports_map[$subpath]:-}" ]]; then
        missing_from+=("package.json exports")
      fi
      
      if [[ ${#missing_from[@]} -eq 0 ]]; then
        continue
      fi
      
      local line
      line=$(get_line_number "$file" "$specifier")
      
      local normalized_file
      normalized_file=$(normalize_repo_path "$file")
      
      violations+=("$normalized_file:$line:import:$specifier:$subpath:${missing_from[*]}")
    done <<<"$specifiers"
  done <<<"$files"
  
  # Sort violations
  printf '%s\n' "${violations[@]}" | sort -t: -k1,1 -k2,2n -k3,3 -k4,4 -k5,5
}

# Main function
main() {
  local violations
  violations=$(collect_violations)
  
  if [[ -z "$violations" ]]; then
    echo "OK: all referenced openclaw/plugin-sdk/<subpath> imports are exported."
    return
  fi
  
  echo "Rule: every referenced openclaw/plugin-sdk/<subpath> must exist in the public package exports." >&2
  
  while IFS=: read -r file line kind specifier subpath missing_parts; do
    echo "- $file:$line [$kind] $specifier missing from $missing_parts" >&2
  done <<<"$violations"
  
  exit 1
}

main "$@"
