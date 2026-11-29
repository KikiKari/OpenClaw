#!/bin/bash
# abstraction-provenance: {"artifact_sha256": "11539c1bb1e890de14f5f919259602ec8189bbce8e5e00f9546cc4f66fe3b963", "source_sha256": "c47ace2bc6f762788a05d3adebd1d6a0eab97a57ad4d2b2994bb12d1c4c07dd0", "target_language": "shell"}
# check-web-search-provider-boundaries.mjs — portiert nach shell
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-web-search-provider-boundaries.mjs
# Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# Configuration
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(realpath "$SCRIPT_DIR/..")"
BASELINE_PATH="$REPO_ROOT/test/fixtures/web-search-provider-boundary-inventory.json"

scan_roots=("src")
scan_extensions=(".ts" ".js" ".mjs" ".cjs")
ignored_dir_names=(".artifacts" ".git" ".turbo" "build" "coverage" "dist" "extensions" "node_modules")

declare -A bundled_provider_plugin_to_search_provider=(
  ["brave"]="brave"
  ["firecrawl"]="firecrawl"
  ["google"]="gemini"
  ["moonshot"]="kimi"
  ["perplexity"]="perplexity"
  ["xai"]="grok"
)

provider_ids=("brave" "firecrawl" "gemini" "grok" "kimi" "perplexity" "shared")

allowed_generic_files=(
  "src/agents/tools/web-search.ts"
  "src/commands/onboard-search.ts"
  "src/plugins/bundled-web-search-registry.ts"
  "src/secrets/runtime-web-tools.ts"
  "src/web-search/runtime.ts"
)

ignored_files=(
  "src/config/config.web-search-provider.test.ts"
  "src/plugins/contracts/loader.contract.test.ts"
  "src/plugins/contracts/registry.contract.test.ts"
  "src/plugins/web-search-providers.test.ts"
  "src/secrets/runtime-web-tools.test.ts"
)

# Global variables
declare -a inventory_entries=()
web_search_provider_inventory_collected=false

# Utility functions
contains_element() {
  local element="$1"
  shift
  local array=("$@")
  for item in "${array[@]}"; do
    [[ "$item" == "$element" ]] && return 0
  done
  return 1
}

file_in_ignored_files() {
  local file="$1"
  contains_element "$file" "${ignored_files[@]}"
}

is_test_file() {
  [[ "$1" == *.test.* ]]
}

has_valid_extension() {
  local file="$1"
  for ext in "${scan_extensions[@]}"; do
    if [[ "$file" == *"$ext" ]]; then
      return 0
    fi
  done
  return 1
}

get_relative_path() {
  local full_path="$1"
  realpath --relative-to="$REPO_ROOT" "$full_path"
}

# Inventory management
push_entry() {
  local provider="$1"
  local file="$2"
  local line="$3"
  local reason="$4"

  # Validate provider ID
  if ! contains_element "$provider" "${provider_ids[@]}"; then
    echo "Error: Unknown provider id in boundary inventory: $provider" >&2
    exit 1
  fi

  inventory_entries+=("$provider|$file|$line|$reason")
}

sort_inventory() {
  printf '%s\n' "${inventory_entries[@]}" | sort -t'|' -k1,1 -k2,2 -k3,3n -k4,4
}

# Scanning logic
scan_web_search_provider_registry() {
  local file="$1"
  local relative_file="$2"
  local line_num=0

  while IFS= read -r line || [[ -n "$line" ]]; do
    ((line_num++))

    if [[ "$line" == *"firecrawl-search-provider.js"* ]]; then
      push_entry "shared" "$relative_file" "$line_num" "imports extension web search provider implementation into core registry"
    fi

    if [[ "$line" == *"web-search-plugin-factory.js"* ]]; then
      push_entry "shared" "$relative_file" "$line_num" "imports shared web search provider registration helper into core registry"
    fi

    if [[ "$line" =~ pluginId:\ *\"([^\"]+)\" ]]; then
      local plugin_id="${BASH_REMATCH[1]}"
      if [[ -n "${bundled_provider_plugin_to_search_provider[$plugin_id]:-}" ]]; then
        local provider="${bundled_provider_plugin_to_search_provider[$plugin_id]}"
        push_entry "$provider" "$relative_file" "$line_num" "hardcodes bundled web search plugin ownership in core registry"
      fi
    fi

    if [[ "$line" =~ id:\ *\"(brave|firecrawl|gemini|grok|kimi|perplexity)\" ]]; then
      local provider_id="${BASH_REMATCH[1]}"
      push_entry "$provider_id" "$relative_file" "$line_num" "hardcodes bundled web search provider id in core registry"
    fi
  done < "$file"
}

scan_generic_core_imports() {
  local file="$1"
  local relative_file="$2"
  
  # Check if this is an allowed generic file
  if contains_element "$relative_file" "${allowed_generic_files[@]}"; then
    return
  fi
  
  local line_num=0
  while IFS= read -r line || [[ -n "$line" ]]; do
    ((line_num++))
    
    if [[ "$line" == *"web-search-providers.js"* ]]; then
      push_entry "shared" "$relative_file" "$line_num" "imports bundled web search registry outside allowed generic plumbing"
    fi
    
    if [[ "$line" == *"web-search-plugin-factory.js"* ]]; then
      push_entry "shared" "$relative_file" "$line_num" "imports web search provider registration helper outside extensions"
    fi
  done < "$file"
}

collect_source_files() {
  local temp_file
  temp_file=$(mktemp)
  trap 'rm -f "$temp_file"' EXIT

  for root in "${scan_roots[@]}"; do
    find "$REPO_ROOT/$root" -type f \( "${scan_extensions[@]/#/-name }" \) | while read -r file; do
      local dir
      dir=$(dirname "$file")
      local skip=false
      
      # Check if any parent directory is in ignored list
      while [[ "$dir" != "$REPO_ROOT" ]] && [[ "$dir" != "/" ]]; do
        local basename_dir
        basename_dir=$(basename "$dir")
        if contains_element "$basename_dir" "${ignored_dir_names[@]}"; then
          skip=true
          break
        fi
        dir=$(dirname "$dir")
      done
      
      if ! $skip; then
        echo "$file"
      fi
    done
  done > "$temp_file"
  
  cat "$temp_file"
}

collect_web_search_provider_boundary_inventory() {
  if ! $web_search_provider_inventory_collected; then
    inventory_entries=()
    
    local files
    mapfile -t files < <(collect_source_files)
    
    for file in "${files[@]}"; do
      local relative_file
      relative_file=$(get_relative_path "$file")
      
      if file_in_ignored_files "$relative_file" || is_test_file "$relative_file"; then
        continue
      fi
      
      if [[ "$relative_file" == "src/plugins/web-search-providers.ts" ]]; then
        scan_web_search_provider_registry "$file" "$relative_file"
        continue
      fi
      
      scan_generic_core_imports "$file" "$relative_file"
    done
    
    # Sort the inventory
    mapfile -t inventory_entries < <(sort_inventory)
    web_search_provider_inventory_collected=true
  fi
  
  printf '%s\n' "${inventory_entries[@]}"
}

read_expected_inventory() {
  if [[ -f "$BASELINE_PATH" ]]; then
    cat "$BASELINE_PATH"
  else
    echo "[]"
  fi
}

diff_inventory() {
  local expected="$1"
  local actual="$2"
  
  local expected_file
  local actual_file
  expected_file=$(mktemp)
  actual_file=$(mktemp)
  trap 'rm -f "$expected_file" "$actual_file"' EXIT
  
  echo "$expected" > "$expected_file"
  echo "$actual" > "$actual_file"
  
  # Compare using jq if available
  if command -v jq >/dev/null 2>&1; then
    local only_in_expected
    local only_in_actual
    
    only_in_expected=$(jq -s --argfile a "$expected_file" --argfile b "$actual_file" -n '$a - ($a - $b)' 2>/dev/null || true)
    only_in_actual=$(jq -s --argfile a "$actual_file" --argfile b "$expected_file" -n '$a - ($a - $b)' 2>/dev/null || true)
    
    if [[ "$(echo "$only_in_expected" | jq length)" -gt 0 ]]; then
      echo "Only in expected:"
      echo "$only_in_expected" | jq .
    fi
    
    if [[ "$(echo "$only_in_actual" | jq length)" -gt 0 ]]; then
      echo "Only in actual:"
      echo "$only_in_actual" | jq .
    fi
    
    if [[ "$(echo "$only_in_expected" | jq length)" -eq 0 && "$(echo "$only_in_actual" | jq length)" -eq 0 ]]; then
      echo "No differences found."
    fi
  else
    # Fallback to basic diff
    diff -u "$expected_file" "$actual_file" || true
  fi
}

format_inventory_human() {
  local inventory_data="$1"
  
  if [[ -z "$inventory_data" ]]; then
    echo "No web search provider boundary inventory entries found."
    return
  fi
  
  echo "Web search provider boundary inventory:"
  
  local last_provider=""
  while IFS='|' read -r provider file line reason; do
    if [[ "$provider" != "$last_provider" ]]; then
      echo "$provider:"
      last_provider="$provider"
    fi
    echo "  - $file:$line $reason"
  done <<< "$inventory_data"
}

format_entry() {
  local entry="$1"
  echo "$entry" | tr '|' ' '
}

run_baseline_inventory_check() {
  local update_mode=false
  
  # Parse arguments
  while [[ $# -gt 0 ]]; do
    case $1 in
      --update)
        update_mode=true
        shift
        ;;
      *)
        shift
        ;;
    esac
  done
  
  local actual_inventory
  actual_inventory=$(collect_web_search_provider_boundary_inventory)
  
  if $update_mode; then
    echo "$actual_inventory" | jq -R . | jq -s . > "$BASELINE_PATH"
    echo "Updated baseline inventory at $BASELINE_PATH"
    return 0
  fi
  
  local expected_inventory
  expected_inventory=$(read_expected_inventory)
  
  # Convert to comparable format
  local expected_formatted
  local actual_formatted
  
  if command -v jq >/dev/null 2>&1; then
    expected_formatted=$(echo "$expected_inventory" | jq -c '.[]' 2>/dev/null | sort)
    actual_formatted=$(echo "$actual_inventory" | tr '\n' '\0' | xargs -0 -I {} echo "{}" | sort)
  else
    expected_formatted=$(echo "$expected_inventory" | grep -o '"[^"]*": "[^"]*"' | sort)
    actual_formatted=$(echo "$actual_inventory" | sort)
  fi
  
  if [[ "$expected_formatted" != "$actual_formatted" ]]; then
    echo "Differences found between expected and actual inventory:"
    diff_inventory "$expected_inventory" "$actual_inventory"
    return 1
  else
    echo "Inventory check passed."
    return 0
  fi
}

main() {
  local update_mode=false
  
  # Parse arguments
  while [[ $# -gt 0 ]]; do
    case $1 in
      --update)
        update_mode=true
        shift
        ;;
      *)
        shift
        ;;
    esac
  done
  
  if $update_mode; then
    run_baseline_inventory_check --update
  else
    run_baseline_inventory_check
  fi
}

# Run script if executed directly
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
  main "$@"
fi
