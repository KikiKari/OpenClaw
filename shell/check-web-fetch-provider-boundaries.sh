#!/usr/bin/env bash
# abstraction-provenance: {"artifact_sha256": "4945da80ec97ee1515fc34a092cc7b038854a0581d179f2fa095ea9457464d16", "source_sha256": "985a6e74b1c93d7da6785e84948f538b4b674666c43573cc204c1a016a1871ba", "target_language": "shell"}
# check-web-fetch-provider-boundaries.mjs — portiert nach shell
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-web-fetch-provider-boundaries.mjs
# Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# Variablen festlegen
repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
scan_roots=("src")
ignored_dir_names=(".artifacts" ".git" ".turbo" "build" "coverage" "dist" "extensions" "node_modules")
allowed_files=(
  "src/agents/tools/web-fetch.test-harness.ts"
  "src/config/legacy-web-fetch.ts"
  "src/config/zod-schema.agent-runtime.ts"
  "src/secrets/target-registry-data.ts"
)
suspicious_patterns=(
  "fetchFirecrawlContent"
  "firecrawl-fetch-provider\.js"
  "createFirecrawlWebFetchProvider"
  'providerId:\s*"firecrawl"'
  'provider:\s*"firecrawl"'
  'id:\s*"firecrawl"'
)

# Funktion zur Überprüfung, ob ein Dateiname in der Liste der erlaubten Dateien ist
is_allowed_file() {
  local file="$1"
  for allowed in "${allowed_files[@]}"; do
    if [[ "$file" == "$allowed" ]]; then
      return 0
    fi
  done
  return 1
}

# Funktion zur Überprüfung, ob ein Verzeichnis ignoriert werden soll
is_ignored_dir() {
  local dir="$1"
  for ignored in "${ignored_dir_names[@]}"; do
    if [[ "$dir" == "$ignored" ]]; then
      return 0
    fi
  done
  return 1
}

# Funktion zum Sammeln aller relevanten Dateien
collect_files() {
  local -a files=()
  for root in "${scan_roots[@]}"; do
    while IFS= read -r -d '' file; do
      local rel_path="${file#$repo_root/}"
      # Ignoriere Testdateien
      if [[ "$rel_path" == *.test.* ]]; then
        continue
      fi
      # Prüfe Dateiendung
      case "$file" in
        *.ts|*.js|*.mjs|*.cjs)
          files+=("$file")
          ;;
      esac
    done < <(find "$repo_root/$root" -type f -print0 2>/dev/null)
  done
  printf '%s\n' "${files[@]}"
}

# Funktion zur Suche nach Verstößen
collect_web_fetch_provider_boundary_violations() {
  local -a violations=()
  local tmp_output
  tmp_output=$(collect_files)

  # Verarbeite jede Datei
  while IFS= read -r file; do
    local rel_file="${file#$repo_root/}"

    # Überspringe erlaubte Dateien
    if is_allowed_file "$rel_file"; then
      continue
    fi

    # Lese die Datei zeilenweise
    local line_num=0
    while IFS= read -r line || [[ -n "$line" ]]; do
      ((line_num++))

      # Überspringe Zeilen ohne "firecrawl" oder "Firecrawl"
      if [[ "$line" != *"firecrawl"* && "$line" != *"Firecrawl"* ]]; then
        continue
      fi

      # Prüfe auf verdächtige Muster
      local found_pattern=false
      for pattern in "${suspicious_patterns[@]}"; do
        if [[ "$line" =~ $pattern ]]; then
          found_pattern=true
          break
        fi
      done

      if [[ "$found_pattern" == true ]]; then
        violations+=("$rel_file:$line_num:core web-fetch runtime/tooling contains Firecrawl-specific fetch logic")
      fi
    done < "$file"
  done <<< "$tmp_output"

  # Sortiere die Verstöße
  if [[ ${#violations[@]} -gt 0 ]]; then
    printf '%s\n' "${violations[@]}" | sort -t ':' -k 1,1 -k 2,2n
  fi
}

# Hauptfunktion
main() {
  local json_flag=false
  for arg in "$@"; do
    if [[ "$arg" == "--json" ]]; then
      json_flag=true
      break
    fi
  done

  local violations
  violations=$(collect_web_fetch_provider_boundary_violations)

  if [[ "$json_flag" == true ]]; then
    if [[ -n "$violations" ]]; then
      echo "[" 
      local first=true
      while IFS= read -r line; do
        if [[ "$first" == false ]]; then
          echo ","
        else
          first=false
        fi
        IFS=':' read -r file line_num reason <<< "$line"
        printf '{"file":"%s","line":%s,"reason":"%s"}' "$file" "$line_num" "$reason"
      done <<< "$violations"
      echo ""
      echo "]"
    else
      echo "[]"
    fi
  elif [[ -n "$violations" ]]; then
    echo "$violations" >&2
    return 1
  fi

  return 0
}

# Skript als eigenständiges Programm ausführen
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
  main "$@"
fi
