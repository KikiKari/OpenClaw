#!/usr/bin/env bash
# abstraction-provenance: {"artifact_sha256": "5ace3a5329e2b4e72c0511e55da8e9e633943a5d0dfdcb544fc32a5ecd266adb", "source_sha256": "0c549653d85cf2b19a726227a8686244710c20aeda9967f5647915667bbe0712", "target_language": "shell"}
# check-plugin-sdk-exports.mjs — portiert nach shell
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-plugin-sdk-exports.mjs
# Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# Verifies that the root plugin-sdk runtime surface is present in the compiled
# dist output.
#
# Run after `pnpm build` to catch missing root exports or leaked repo-only type
# aliases before release.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DIST_FILE="${SCRIPT_DIR}/../dist/plugin-sdk/index.js"

if [[ ! -f "$DIST_FILE" ]]; then
  echo "ERROR: dist/plugin-sdk/index.js not found. Run \`pnpm build\` first." >&2
  exit 1
fi

CONTENT=$(cat "$DIST_FILE")

# Extract the final export statement from the compiled output.
# tsdown/rolldown emits a single `export { ... }` at the end of the file.
if ! EXPORT_LINE=$(echo "$CONTENT" | grep -E '^export\s*\{[^}]+\}\s*;?\s*$' | tail -n 1); then
  echo "ERROR: Could not find export statement in dist/plugin-sdk/index.js" >&2
  exit 1
fi

# Remove 'export {' prefix and '}' suffix, then split by commas
EXPORT_LINE_CLEAN=$(echo "$EXPORT_LINE" | sed -E 's/^export\s*\{\s*(.*)\s*\}\s*;?\s*$/\1/')
IFS=',' read -ra EXPORTS <<< "$EXPORT_LINE_CLEAN"

EXPORT_SET=()
for exp in "${EXPORTS[@]}"; do
  # Trim whitespace
  trimmed=$(echo "$exp" | xargs)
  # Handle `foo as bar` aliases — the exported name is the `bar` part
  if [[ "$trimmed" =~ [[:space:]]+as[[:space:]]+(.+) ]]; then
    EXPORT_SET+=("${BASH_REMATCH[1]}")
  else
    EXPORT_SET+=("$trimmed")
  fi
done

declare -A EXPORT_MAP
for exp in "${EXPORT_SET[@]}"; do
  EXPORT_MAP["$exp"]=1
done

REQUIRED_RUNTIME_SHIM_ENTRIES=("compat.js" "root-alias.cjs")

# The root plugin-sdk entry intentionally stays tiny. Keep this list aligned
# with src/plugin-sdk/index.ts runtime exports.
REQUIRED_EXPORTS=(
  "emptyPluginConfigSchema"
  "onDiagnosticEvent"
  "registerContextEngine"
  "delegateCompactionToRuntime"
)

MISSING=0

for name in "${REQUIRED_EXPORTS[@]}"; do
  if [[ -z "${EXPORT_MAP[$name]:-}" ]]; then
    echo "MISSING EXPORT: $name" >&2
    ((MISSING++))
  fi
done

# Define pluginSdkSubpaths manually since we can't import from JS
PLUGIN_SDK_SUBPATHS=(
  "context-engine"
  "diagnostic"
  "plugin-config"
  "runtime-delegate"
)

for entry in "${PLUGIN_SDK_SUBPATHS[@]}" "${REQUIRED_RUNTIME_SHIM_ENTRIES[@]}"; do
  JS_PATH="${SCRIPT_DIR}/../dist/plugin-sdk/${entry}.js"
  DTS_PATH="${SCRIPT_DIR}/../dist/plugin-sdk/${entry}.d.ts"
  SHIM_PATH="${SCRIPT_DIR}/../dist/plugin-sdk/$entry"

  if [[ "$entry" == *.js ]] || [[ "$entry" == *.cjs ]]; then
    if [[ ! -f "$SHIM_PATH" ]]; then
      echo "MISSING RUNTIME SHIM: dist/plugin-sdk/$entry" >&2
      ((MISSING++))
    fi
  else
    if [[ ! -f "$JS_PATH" ]]; then
      echo "MISSING SUBPATH JS: dist/plugin-sdk/${entry}.js" >&2
      ((MISSING++))
    fi
    if [[ ! -f "$DTS_PATH" ]]; then
      echo "MISSING SUBPATH DTS: dist/plugin-sdk/${entry}.d.ts" >&2
      ((MISSING++))
    fi
  fi
done

if (( MISSING > 0 )); then
  echo "" >&2
  echo "ERROR: $MISSING required plugin-sdk artifact(s) missing (named exports or subpath files)." >&2
  echo "This will break published plugin-sdk artifacts." >&2
  echo "Check src/plugin-sdk/index.ts, generated d.ts rewrites, subpath entries, and rebuild." >&2
  exit 1
fi

echo "OK: All ${#REQUIRED_EXPORTS[@]} required plugin-sdk exports verified."
