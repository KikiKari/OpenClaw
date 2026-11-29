#!/usr/bin/env bash
# abstraction-provenance: {"artifact_sha256": "87a58a941f799bd2971670b47f9c01fdf84b0bb0217f14ed323830eca7f15eef", "source_sha256": "e3a70dc12204181e113d6bd10329e4a0d699a4c3922e73906b5348e1fc3fd07a", "target_language": "shell"}
# check-no-raw-channel-fetch.mjs — portiert nach shell
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-no-raw-channel-fetch.mjs
# Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# This script checks for raw fetch() calls in channel/plugin runtime sources.
# It mimics the behavior of the original JavaScript version using TypeScript AST parsing,
# but implemented with Bash tools and jq for JSON processing.

# Source roots to scan
SOURCE_ROOTS=(
  "src/channels"
  "src/routing"
  "src/line"
  "extensions"
)

# Temporary allowlist for legacy callsites
ALLOWED_RAW_FETCH_CALLSITES=(
  "bluebubbles:src/test-harness.ts:128"
  "bluebubbles:src/types.ts:181"
  "browser:src/browser/cdp.helpers.ts:268"
  "browser:src/browser/client-fetch.ts:192"
  "browser:src/browser/test-fetch.ts:24"
  "browser:src/browser/test-fetch.ts:27"
  "chutes:models.ts:535"
  "chutes:models.ts:542"
  "discord:src/monitor/gateway-plugin.ts:322"
  "discord:src/monitor/gateway-plugin.ts:360"
  "discord:src/voice-message.ts:298"
  "discord:src/voice-message.ts:333"
  "elevenlabs:speech-provider.ts:295"
  "elevenlabs:tts.ts:116"
  "feishu:src/monitor.webhook.test-helpers.ts:25"
  "github-copilot:login.ts:48"
  "github-copilot:login.ts:80"
  "googlechat:src/auth.ts:83"
  "huggingface:models.ts:142"
  "kilocode:provider-models.ts:130"
  "matrix:src/matrix/sdk/transport.ts:112"
  "microsoft-foundry:onboard.ts:479"
  "microsoft:speech-provider.ts:132"
  "minimax:oauth.ts:66"
  "minimax:oauth.ts:107"
  "minimax:tts.ts:52"
  "msteams:src/graph.ts:47"
  "msteams:src/sdk.ts:329"
  "msteams:src/sdk.ts:370"
  "ollama:src/stream.ts:649"
  "openai:tts.ts:133"
  "qa-channel:src/bus-client.ts:41"
  "qa-channel:src/bus-client.ts:221"
  "qa-lab:src/docker-up.runtime.ts:274"
  "qa-lab:src/gateway-child.ts:489"
  "qa-lab:src/suite.ts:330"
  "qa-lab:src/suite.ts:341"
  "qa-lab:web/src/app.ts:15"
  "qa-lab:web/src/app.ts:23"
  "qa-lab:web/src/app.ts:31"
  "qqbot:src/api.ts:102"
  "qqbot:src/api.ts:237"
  "qqbot:src/stt.ts:81"
  "qqbot:src/tools/channel.ts:180"
  "qqbot:src/utils/audio-convert.ts:377"
  "signal:src/install-signal-cli.ts:224"
  "slack:src/monitor/media.ts:96"
  "slack:src/monitor/media.ts:115"
  "slack:src/monitor/media.ts:120"
  "tlon:src/tlon-api.ts:185"
  "tlon:src/tlon-api.ts:235"
  "tlon:src/tlon-api.ts:289"
  "venice:models.ts:552"
  "vercel-ai-gateway:models.ts:181"
  "voice-call:src/providers/twilio/api.ts:23"
)

# Function to check if a callsite is in the allowlist
is_allowed_callsite() {
  local callsite="$1"
  for allowed in "${ALLOWED_RAW_FETCH_CALLSITES[@]}"; do
    if [[ "$allowed" == "$callsite" ]]; then
      return 0
    fi
  done
  return 1
}

# Function to extract raw fetch calls from a file using jq and regex
extract_raw_fetch_calls() {
  local file="$1"
  # Use grep to find lines containing fetch( or globalThis.fetch(
  # Then use sed to format the output as filename:line_number
  grep -n -E '\b(fetch\(|globalThis\.fetch\()' "$file" | \
    sed -E 's/^([0-9]+):.*/'"$file"':\1/' || true
}

# Main scanning logic
scan_files() {
  local found_violations=()
  
  # Find all .ts files in source roots
  local files=()
  for root in "${SOURCE_ROOTS[@]}"; do
    if [[ -d "$root" ]]; then
      while IFS= read -r -d '' file; do
        files+=("$file")
      done < <(find "$root" -name "*.ts" -print0 2>/dev/null || true)
    fi
  done
  
  # Also include test files with specific suffixes
  for root in "${SOURCE_ROOTS[@]}"; do
    if [[ -d "$root" ]]; then
      while IFS= read -r -d '' file; do
        files+=("$file")
      done < <(find "$root" \( -name "*.browser.test.ts" -o -name "*.node.test.ts" \) -print0 2>/dev/null || true)
    fi
  done
  
  # Process each file
  for file in "${files[@]}"; do
    # Extract potential raw fetch calls
    while IFS= read -r line_info; do
      if [[ -n "$line_info" ]]; then
        # Check if this callsite is allowed
        if ! is_allowed_callsite "$line_info"; then
          found_violations+=("$line_info")
        fi
      fi
    done < <(extract_raw_fetch_calls "$file")
  done
  
  # Report violations
  if [[ ${#found_violations[@]} -gt 0 ]]; then
    echo "Found raw fetch() usage in channel/plugin runtime sources outside allowlist:"
    for violation in "${found_violations[@]}"; do
      echo "$violation"
    done
    echo "Use fetchWithSsrFGuard() or existing channel/plugin SDK wrappers for network calls."
    exit 1
  fi
}

# Run the scan
scan_files
