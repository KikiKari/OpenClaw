#!/usr/bin/env bash
# abstraction-provenance: {"artifact_sha256": "55009e813be057d392716d82f2761db37cd88ced1a71f9242f1800a7c18490be", "source_sha256": "a14498ce13cd2173723c59f53c62b8fee2daa9a666a53d60c43897e117dd9cf8", "target_language": "shell"}
# claude-cli.js — portiert nach shell
# Quelle: javascript, OpenClaw@gateway1:network/claude-cli.js
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# claude-cli.sh - Command-line interface for Claude AI agent
# 
# Usage:
#   ./claude-cli.sh "Your question here"
#   echo "Your question" | ./claude-cli.sh
#   ./claude-cli.sh --file prompt.txt
# 
# Environment:
#   ANTHROPIC_API_KEY - Required API key
#   CLAUDE_MODEL      - Optional model (default: claude-fable-5)

MODEL="${CLAUDE_MODEL:-claude-fable-5}"

# Check API key
if [[ -z "${ANTHROPIC_API_KEY:-}" ]]; then
    echo "Error: ANTHROPIC_API_KEY environment variable is required" >&2
    exit 1
fi

# Parse arguments
prompt=""
args=("$@")

for i in "${!args[@]}"; do
    if [[ "${args[i]}" == "--file" ]] || [[ "${args[i]}" == "-f" ]]; then
        if [[ $((i + 1)) -ge ${#args[@]} ]]; then
            echo "Error: No file specified" >&2
            exit 1
        fi
        file_path="${args[$((i + 1))]}"
        if [[ ! -f "$file_path" ]]; then
            echo "Error: File '$file_path' not found" >&2
            exit 1
        fi
        prompt=$(cat "$file_path")
        break
    fi
done

# If no --file was processed, check other cases
if [[ -z "$prompt" ]]; then
    if [[ ${#args[@]} -gt 0 ]]; then
        prompt="${args[*]}"
    elif [[ ! -t 0 ]]; then
        # Read from stdin
        prompt=$(cat)
    fi
fi

if [[ -z "${prompt// }" ]]; then
    echo "Error: No prompt provided" >&2
    echo "Usage: claude-cli \"your question\"" >&2
    exit 1
fi

# Create temporary files for request/response
temp_request=$(mktemp)
temp_response=$(mktemp)
temp_headers=$(mktemp)

# Cleanup on exit
trap 'rm -f "$temp_request" "$temp_response" "$temp_headers"' EXIT

# Create JSON request body
cat > "$temp_request" <<EOF
{
  "model": "$MODEL",
  "max_tokens": 4096,
  "messages": [
    {
      "role": "user",
      "content": $(printf '%s' "$prompt" | jq -Rs .)
    }
  ]
}
EOF

# Make API call
if ! curl -s -w "%{http_code}" \
    -H "x-api-key: $ANTHROPIC_API_KEY" \
    -H "Content-Type: application/json" \
    -H "anthropic-version: 2023-06-01" \
    -d "@$temp_request" \
    -o "$temp_response" \
    "https://api.anthropic.com/v1/messages" > "$temp_headers"; then
    echo "Error: Failed to connect to API" >&2
    exit 1
fi

# Check HTTP status code
http_status=$(tail -n1 "$temp_headers")
if [[ "$http_status" != "200" ]]; then
    echo "Error: API returned status $http_status" >&2
    if [[ -f "$temp_response" ]]; then
        error_msg=$(jq -r '.error.message // .message // "Unknown error"' "$temp_response" 2>/dev/null || echo "HTTP $http_status")
        echo "Error: $error_msg" >&2
    fi
    exit 1
fi

# Extract and print response text
if ! jq -r '.content[] | select(.type == "text") | .text' "$temp_response" 2>/dev/null; then
    echo "Error: Failed to parse API response" >&2
    exit 1
fi
