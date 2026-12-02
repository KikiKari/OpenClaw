#!/usr/bin/env bash
# abstraction-provenance: {"artifact_sha256": "5218b4cb2a4fe5bf987332aaf324df4ecd6ace41c5ece33f065eae99266a6da1", "source_sha256": "38476e9a299fa7e2f81820028a4b70ddb0e2fc16410a97cd30c4d688dca56843", "target_language": "shell"}
# claude-cli.js — portiert nach shell
# Quelle: javascript, OpenClaw@gateway2:tools/claude-cli.js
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
#   CLAUDE_MODEL      - Optional model (default: claude-haiku-4-5)

MODEL="${CLAUDE_MODEL:-claude-haiku-4-5}"

# Check API key
if [[ -z "${ANTHROPIC_API_KEY:-}" ]]; then
  echo "Error: ANTHROPIC_API_KEY environment variable is required" >&2
  exit 1
fi

# Parse arguments
prompt=""
args=("$@")

if [[ " ${args[*]} " =~ " --file " ]] || [[ " ${args[*]} " =~ " -f " ]]; then
  file_index=-1
  for i in "${!args[@]}"; do
    if [[ "${args[i]}" == "--file" ]] || [[ "${args[i]}" == "-f" ]]; then
      file_index=$i
      break
    fi
  done
  
  if [[ $file_index -eq -1 ]] || [[ $((file_index + 1)) -ge ${#args[@]} ]]; then
    echo "Error: No file specified" >&2
    exit 1
  fi
  
  file_path="${args[$((file_index + 1))]}"
  if [[ ! -r "$file_path" ]]; then
    echo "Error: Cannot read file $file_path" >&2
    exit 1
  fi
  
  prompt=$(cat "$file_path")
elif [[ ${#args[@]} -gt 0 ]]; then
  prompt="${args[*]}"
elif [[ ! -t 0 ]]; then
  # Read from stdin
  prompt=$(cat)
fi

if [[ -z "${prompt// }" ]]; then
  echo "Error: No prompt provided" >&2
  echo "Usage: claude-cli \"your question\"" >&2
  exit 1
fi

# Create temporary files for request and response
request_file=$(mktemp)
response_file=$(mktemp)
trap 'rm -f "$request_file" "$response_file"' EXIT

# Create JSON request
cat > "$request_file" <<EOF
{
  "model": "$MODEL",
  "max_tokens": 4096,
  "messages": [
    {
      "role": "user",
      "content": $(printf '%s' "$prompt" | jq -Rs '.')
    }
  ]
}
EOF

# Make API call
if ! curl -s -w "\n%{http_code}" \
  -H "Content-Type: application/json" \
  -H "x-api-key: $ANTHROPIC_API_KEY" \
  -H "anthropic-version: 2023-06-01" \
  -d "@$request_file" \
  "https://api.anthropic.com/v1/messages" > "$response_file"; then
  echo "Error: Failed to connect to API" >&2
  exit 1
fi

# Extract HTTP status code and response body
http_code=$(tail -n1 "$response_file")
response_body=$(head -n -1 "$response_file")

# Check for HTTP errors
if [[ "$http_code" -ge 400 ]]; then
  echo "Error: HTTP $http_code" >&2
  echo "$response_body" >&2
  exit 1
fi

# Extract and print response text
echo "$response_body" | jq -r '.content[] | select(.type=="text") | .text' 2>/dev/null || {
  echo "Error: Failed to parse response" >&2
  echo "$response_body" >&2
  exit 1
}
