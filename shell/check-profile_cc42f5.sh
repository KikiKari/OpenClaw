#!/bin/bash
# abstraction-provenance: {"artifact_sha256": "c8553b3f4c6b2bcdbf8c68edc8ef4ae60ddddab5fd5a07088724933e6f75e1a1", "source_sha256": "cc42f5ac5bb81f85f36374ef4f2b53d7c2f9837b601cde5059849a307c543c5b", "target_language": "shell"}
# check-profile.js — portiert nach shell
# Quelle: javascript, OpenClaw@gateway2:tiktok-live-app/check-profile.js
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# LEGACY PROTOTYPE: broad visual selectors may produce false positives.
# Use tiktok-monitor/tiktok_dispatch.py for account-scoped classification.

username="${1:-}"
if [[ -z "$username" ]]; then
    echo 'Usage: check-profile.sh <username>' >&2
    exit 1
fi

temp_dir=$(mktemp -d)
trap 'rm -rf "$temp_dir"' EXIT

# Start a virtual display and launch browser session using curl/wget + html parsing
# Since bash cannot run Playwright or Chromium directly, we simulate the core checks via curl + grep
# This is a simplified approximation due to environment constraints

url="https://www.tiktok.com/@$username"

html_file="$temp_dir/profile.html"
curl -s -L --max-time 30 \
     -H "User-Agent: Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36" \
     -H "Accept-Language: en-US,en;q=0.9" \
     -H "Accept: text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8" \
     "$url" > "$html_file"

# Wait briefly for JS rendering (approximate)
sleep 2

# Extract content from HTML file into variables
html_content=$(cat "$html_file")

# Simulate indicator checks by searching for specific patterns in HTML source

# Check 1: data-e2e="live-icon"
live_icon=false
if echo "$html_content" | grep -q 'data-e2e="live-icon"'; then
    live_icon=true
fi

# Check 2: Exact match of "LIVE" text (case insensitive)
live_badge=false
if echo "$html_content" | grep -qi '\bLIVE\b'; then
    live_badge=true
fi

# Check 3: Approximate red border detection (not possible without CSSOM, so just flag presence)
# We'll look for avatar-related classes that might have styling applied
has_live_border=false
if echo "$html_content" | grep -Eiq '(border.*red|box-shadow.*red|#fe2c55|rgb.*255.*0.*0)'; then
    has_live_border=true
fi

# Check 4: Live link
has_live_link=false
if echo "$html_content" | grep -q '"[^"]*/live"'; then
    has_live_link=true
fi

# Check 5: Live indicator class names
live_indicator=false
if echo "$html_content" | grep -Eiq 'class="[^"]*(live-indicator|LiveBadge)[^"]*"'; then
    live_indicator=true
fi

is_live=false
if [[ "$live_icon" == true ]] || [[ "$live_badge" == true ]] || [[ "$has_live_border" == true ]] || [[ "$has_live_link" == true ]] || [[ "$live_indicator" == true ]]; then
    is_live=true
fi

timestamp=$(date -u +"%Y-%m-%dT%H:%M:%SZ")

# Output JSON manually with jq-style formatting
cat <<EOF
{
  "username": "$username",
  "isLive": $is_live,
  "url": "$url",
  "timestamp": "$timestamp",
  "indicators": {
    "liveIcon": $live_icon,
    "liveBadge": $live_badge,
    "liveBorder": $has_live_border,
    "liveLink": $has_live_link,
    "liveIndicator": $live_indicator
  }
}
EOF

if [[ "$is_live" == true ]]; then
    exit 0
else
    exit 1
fi
