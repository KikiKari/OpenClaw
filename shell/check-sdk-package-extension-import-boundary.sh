#!/usr/bin/env bash
# abstraction-provenance: {"artifact_sha256": "b68e961c2555662664d9c2167b2650c4d82d9902bc2ad6f21e8acdf84a9e544d", "source_sha256": "36769f4d9068a7dcc3e9eadc13797e636b9ff8e95177f59ed474f4c15952f4db", "target_language": "shell"}
# check-sdk-package-extension-import-boundary.mjs — portiert nach shell
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-sdk-package-extension-import-boundary.mjs
# Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# Konstanten
BUNDLED_PLUGIN_PATH_PREFIX="bundled-plugins://"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"

# Globale Variablen
declare -a scan_roots=("src/plugin-sdk" "packages")
declare -a cached_inventory=()
cached_inventory_loaded=false

# Funktionen
function join_by {
  local IFS="$1"
  shift
  echo "$*"
}

function normalize_repo_path {
  local repo_root="$1"
  local file_path="$2"
  realpath --relative-to="$repo_root" "$file_path" 2>/dev/null || echo "$file_path"
}

function resolve_repo_specifier {
  local repo_root="$1"
  local specifier="$2"
  local file_path="$3"
  
  # Wenn es ein relativer Import ist
  if [[ "$specifier" == .* ]]; then
    local dir_path
    dir_path=$(dirname "$file_path")
    local resolved_path
    resolved_path=$(realpath -m "$dir_path/$specifier" 2>/dev/null || echo "")
    if [[ -n "$resolved_path" && -f "$resolved_path" ]]; then
      normalize_repo_path "$repo_root" "$resolved_path"
    else
      echo ""
    fi
  else
    # Absolute Imports werden nicht unterstützt
    echo ""
  fi
}

function starts_with {
  local string="$1"
  local prefix="$2"
  [[ "$string" == "$prefix"* ]]
}

function contains_string {
  local haystack="$1"
  local needle="$2"
  [[ "$haystack" == *"$needle"* ]]
}

function ends_with {
  local string="$1"
  local suffix="$2"
  [[ "$string" == *"$suffix" ]]
}

function get_line_number {
  local file="$1"
  local pattern="$2"
  grep -n "$pattern" "$file" | head -n1 | cut -d: -f1
}

function compare_entries {
  # Vereinfachte Sortierung nach Dateiname
  sort -t$'\t' -k1,1 -k2,2n
}

function classify_resolved_extension_reason {
  local kind="$1"
  case "$kind" in
    export)
      echo "re-exports bundled plugin file from sdk/package boundary"
      ;;
    dynamic-import)
      echo "dynamically imports bundled plugin file from sdk/package boundary"
      ;;
    *)
      echo "imports bundled plugin file from sdk/package boundary"
      ;;
  esac
}

function should_skip_file {
  local file_path="$1"
  local relative_file
  relative_file=$(normalize_repo_path "$REPO_ROOT" "$file_path")
  starts_with "$relative_file" "packages/plugin-sdk/dist/"
}

function should_parse_source {
  local source_file="$1"
  contains_string "$source_file" "$BUNDLED_PLUGIN_PATH_PREFIX"
}

function find_typescript_files {
  local roots=("$@")
  local files=()
  
  for root in "${roots[@]}"; do
    while IFS= read -r -d '' file; do
      files+=("$file")
    done < <(find "$REPO_ROOT/$root" -name "*.ts" -type f -print0 2>/dev/null || true)
  done
  
  printf '%s\n' "${files[@]}" | sort
}

function extract_imports_and_exports {
  local file="$1"
  local temp_entries=()
  
  # Extrahiere statische Imports/Exports
  while IFS= read -r line; do
    if [[ $line =~ (import|export).*from\ [\'\"](.*)[\'\"] ]]; then
      local kind="${BASH_REMATCH[1]}"
      local specifier="${BASH_REMATCH[2]}"
      
      # Bestimme Zeilennummer
      local line_num
      line_num=$(get_line_number "$file" "$line")
      
      # Prüfe ob es ein bundled plugin Pfad ist
      if starts_with "$specifier" "$BUNDLED_PLUGIN_PATH_PREFIX"; then
        temp_entries+=("$file|$line_num|$kind|$specifier|$specifier")
      fi
    fi
  done < <(grep -E "(import|export).*from" "$file" 2>/dev/null || true)
  
  # Extrahiere dynamische Imports
  while IFS= read -r line; do
    if [[ $line =~ import\([\'\"](.*)[\'\"]\) ]]; then
      local specifier="${BASH_REMATCH[1]}"
      
      # Bestimme Zeilennummer
      local line_num
      line_num=$(get_line_number "$file" "$line")
      
      # Prüfe ob es ein bundled plugin Pfad ist
      if starts_with "$specifier" "$BUNDLED_PLUGIN_PATH_PREFIX"; then
        temp_entries+=("$file|$line_num|dynamic-import|$specifier|$specifier")
      fi
    fi
  done < <(grep -E "import\(" "$file" 2>/dev/null || true)
  
  printf '%s\n' "${temp_entries[@]}"
}

function scan_import_boundary_violations {
  local file_path="$1"
  local entries=()
  
  local relative_file
  relative_file=$(normalize_repo_path "$REPO_ROOT" "$file_path")
  
  # Lese den Inhalt der Datei
  local content
  content=$(cat "$file_path" 2>/dev/null || echo "")
  
  # Extrahiere alle relevanten Statements
  local raw_entries
  raw_entries=$(extract_imports_and_exports "$file_path")
  
  while IFS='|' read -r file line kind specifier resolved_path; do
    if [[ -n "$file" ]]; then
      local reason
      reason=$(classify_resolved_extension_reason "$kind")
      entries+=("$relative_file|$line|$kind|$specifier|$resolved_path|$reason")
    fi
  done <<< "$raw_entries"
  
  printf '%s\n' "${entries[@]}"
}

function collect_sdk_package_extension_import_boundary_inventory {
  if $cached_inventory_loaded; then
    printf '%s\n' "${cached_inventory[@]}"
    return
  fi
  
  # Finde alle TypeScript Dateien
  local all_files=()
  mapfile -t all_files < <(find_typescript_files "${scan_roots[@]}")
  
  # Filtere Dateien
  local filtered_files=()
  for file in "${all_files[@]}"; do
    if ! should_skip_file "$file"; then
      filtered_files+=("$file")
    fi
  done
  
  # Normalisiere Pfade für Sortierung
  local normalized_entries=()
  for file in "${filtered_files[@]}"; do
    local norm_path
    norm_path=$(normalize_repo_path "$REPO_ROOT" "$file")
    normalized_entries+=("$norm_path|$file")
  done
  
  # Sortiere nach normalisierten Pfaden
  local sorted_files=()
  IFS=$'\n' sorted_entries=($(sort -t'|' -k1,1 <<<"${normalized_entries[*]}"))
  for entry in "${sorted_entries[@]}"; do
    sorted_files+=("${entry#*|}")
  done
  
  # Sammle Einträge
  local collected_entries=()
  for file in "${sorted_files[@]}"; do
    # Lese den Inhalt der Datei
    local content
    content=$(cat "$file" 2>/dev/null || echo "")
    
    if should_parse_source "$content"; then
      local violations
      violations=$(scan_import_boundary_violations "$file")
      if [[ -n "$violations" ]]; then
        while IFS= read -r violation; do
          if [[ -n "$violation" ]]; then
            collected_entries+=("$violation")
          fi
        done <<< "$violations"
      fi
    fi
  done
  
  # Speichere im Cache
  cached_inventory=("${collected_entries[@]}")
  cached_inventory_loaded=true
  
  printf '%s\n' "${collected_entries[@]}"
}

function format_inventory_human {
  local inventory_lines=("$@")
  
  if [[ ${#inventory_lines[@]} -eq 0 ]]; then
    cat <<EOF
Rule: src/plugin-sdk/** and packages/** must not import bundled plugin files
No sdk/package import boundary violations found.
EOF
    return
  fi
  
  cat <<EOF
Rule: src/plugin-sdk/** and packages/** must not import bundled plugin files
SDK/package extension import boundary inventory:
EOF

  local active_file=""
  for entry in "${inventory_lines[@]}"; do
    IFS='|' read -r file line kind specifier resolved_path reason <<< "$entry"
    
    if [[ "$file" != "$active_file" ]]; then
      active_file="$file"
      echo "$active_file"
    fi
    
    echo "  - line $line [$kind] $reason"
    echo "    specifier: $specifier"
    echo "    resolved: $resolved_path"
  done
}

function main {
  local json_flag=false
  
  # Parse Argumente
  for arg in "$@"; do
    if [[ "$arg" == "--json" ]]; then
      json_flag=true
    fi
  done
  
  # Hole Inventar
  local inventory_lines=()
  mapfile -t inventory_lines < <(collect_sdk_package_extension_import_boundary_inventory)
  
  if $json_flag; then
    # JSON Format
    if [[ ${#inventory_lines[@]} -eq 0 ]]; then
      echo "[]"
    else
      echo "["
      local first=true
      for entry in "${inventory_lines[@]}"; do
        IFS='|' read -r file line kind specifier resolved_path reason <<< "$entry"
        
        if ! $first; then
          echo ","
        fi
        first=false
        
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
    fi
  else
    # Human readable Format
    format_inventory_human "${inventory_lines[@]}"
    
    if [[ ${#inventory_lines[@]} -eq 0 ]]; then
      echo "Boundary is clean."
    else
      echo "Boundary has violations."
    fi
  fi
  
  # Return Code basierend auf Violations
  if [[ ${#inventory_lines[@]} -eq 0 ]]; then
    return 0
  else
    return 1
  fi
}

# Skript als Hauptprogramm ausführen
main "$@"
