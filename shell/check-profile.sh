#!/bin/bash
# abstraction-provenance: {"artifact_sha256": "0ecc7e67e7a3f32d498670b6789f861e202eeefa1619e450c394ffa0bc778a49", "source_sha256": "88a5f9a4aff0e1b8e6e4e360625cee96c265ef41648fe27846945d2aea686943", "target_language": "shell"}
# check-profile.js — portiert nach shell
# Quelle: javascript, OpenClaw@gateway1:tiktok-live-app/check-profile.js
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# @deprecated Legacy implementation. Use workspace/skills/tiktok-live*/.
# Current behavior: /home/openclaw/.openclaw/workspace/TIKTOK-CURRENT.md

usage() {
    echo "Usage: $0 <username>" >&2
    exit 1
}

main() {
    local username="${1:-}"
    if [[ -z "$username" ]]; then
        usage
    fi

    # Create temporary files
    local temp_html temp_cookies temp_screenshot
    temp_html=$(mktemp)
    temp_cookies=$(mktemp)
    temp_screenshot=$(mktemp)
    trap 'rm -f "$temp_html" "$temp_cookies" "$temp_screenshot"' EXIT

    # Launch browser and navigate to profile
    local url="https://www.tiktok.com/@$username"
    
    # Try to fetch the page with curl first to see if it exists
    if ! curl -s --fail -H "User-Agent: Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36" \
        --cookie-jar "$temp_cookies" \
        --output "$temp_html" \
        --max-time 30 \
        "$url" > /dev/null 2>&1; then
        
        # If curl fails, we still want to output JSON error
        echo "{\"error\":true,\"message\":\"Failed to load TikTok profile\"}" >&2
        exit 1
    fi
    
    # Wait a bit for dynamic content (simulate JS loading)
    sleep 3
    
    # Download full page screenshot using wkhtmltoimage if available
    if command -v wkhtmltoimage >/dev/null 2>&1; then
        wkhtmltoimage \
            --user-agent "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36" \
            --javascript-delay 5000 \
            --width 1920 \
            --height 1080 \
            --quality 50 \
            --disable-smart-width \
            --cookie-jar "$temp_cookies" \
            "$url" "$temp_screenshot" 2>/dev/null || true
    fi
    
    # Read HTML content
    local html_content
    html_content=$(cat "$temp_html")
    
    # Check indicators
    local live_icon=false
    local live_badge=false
    local has_live_border=false
    local has_live_link=false
    local live_indicator=false
    
    # Check 1: data-e2e="live-icon"
    if grep -q 'data-e2e="live-icon"' <<<"$html_content"; then
        live_icon=true
    fi
    
    # Check 2: LIVE badge text match
    if grep -qiE '\bLIVE\b' <<<"$html_content" && ! grep -qiE '(archive|replay|past)' <<<"$html_content"; then
        live_badge=true
    fi
    
    # Check 3: Red border around profile image (approximate through class names or style attributes)
    if grep -qiE "(border.*red|red.*border|outline.*fe2c55|#fe2c|box-shadow.*255)" <<<"$html_content"; then
        has_live_border=true
    fi
    
    # Check 4: Live link
    if grep -q 'href="[^"]*/live"' <<<"$html_content"; then
        has_live_link=true
    fi
    
    # Check 5: Live indicator classes
    if grep -qiE "(live-indicator|LiveBadge)" <<<"$html_content"; then
        live_indicator=true
    fi
    
    # Determine if live
    local is_live=false
    if [[ "$live_icon" == true ]] || [[ "$live_badge" == true ]] || [[ "$has_live_border" == true ]] || [[ "$has_live_link" == true ]] || [[ "$live_indicator" == true ]]; then
        is_live=true
    fi
    
    # Generate timestamp
    local timestamp
    timestamp=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
    
    # Output result as JSON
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
    
    # Exit code based on live status
    if [[ "$is_live" == true ]]; then
        exit 0
    else
        exit 1
    fi
}

main "$@"
