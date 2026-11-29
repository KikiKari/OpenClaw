#!/bin/bash
# abstraction-provenance: {"artifact_sha256": "49ef6387733a55c65effbff3b25c5037247854b0315a46b58b31ee09bf4383fb", "source_sha256": "03602fb41765aad7878e52af85d1c4c5a8d1d8a752b53a46602deb38e8783f73", "target_language": "shell"}
# check-pairing-account-scope.mjs — portiert nach shell
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-pairing-account-scope.mjs
# Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# This script is a bash translation of the original JavaScript file.
# It checks for unscoped pairing-store calls in TypeScript files.

# Since bash doesn't have native TypeScript parsing capabilities,
# we'll use grep/sed/awk to approximate the logic.

# Find the repository root (assuming this script is in a subdirectory)
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(git -C "$SCRIPT_DIR" rev-parse --show-toplevel 2>/dev/null || echo "$SCRIPT_DIR")"

# Define source roots (this would normally come from context)
SOURCE_ROOTS=("$REPO_ROOT/src")

# Function to check for violations in a file
check_file_violations() {
    local file="$1"
    local violations=()
    
    # Check for readChannelAllowFromStore calls without 3rd argument or with undefined/null 3rd argument
    while IFS= read -r line_num; do
        if [ -n "$line_num" ]; then
            violations+=("$file:$line_num:readChannelAllowFromStore call must pass explicit accountId as 3rd arg")
        fi
    done < <(grep -n "readChannelAllowFromStore(" "$file" | grep -v "readChannelAllowFromStore([^,]*,[^,]*,[^,]*)" | cut -d: -f1)

    # Check for legacy functions
    while IFS= read -r line_num; do
        if [ -n "$line_num" ]; then
            violations+=("$file:$line_num:readLegacyChannelAllowFromStore is legacy-only; use account-scoped readChannelAllowFromStore* APIs")
        fi
    done < <(grep -n "readLegacyChannelAllowFromStore(" "$file" | cut -d: -f1)

    while IFS= read -r line_num; do
        if [ -n "$line_num" ]; then
            violations+=("$file:$line_num:readLegacyChannelAllowFromStoreSync is legacy-only; use account-scoped readChannelAllowFromStore* APIs")
        fi
    done < <(grep -n "readLegacyChannelAllowFromStoreSync(" "$file" | cut -d: -f1)

    # Check upsertChannelPairingRequest calls that don't include accountId
    while IFS= read -r line; do
        if [ -n "$line" ]; then
            line_num=$(echo "$line" | cut -d: -f1)
            line_content=$(echo "$line" | cut -d: -f2-)
            
            # Check if accountId is missing or explicitly set to undefined/null
            if ! echo "$line_content" | grep -q "accountId" || \
               echo "$line_content" | grep -q "accountId\s*:\s*undefined\|accountId\s*:\s*null"; then
                violations+=("$file:$line_num:upsertChannelPairingRequest call must include accountId in params")
            fi
        fi
    done < <(grep -n "upsertChannelPairingRequest(" "$file")
    
    # Print violations for this file
    for violation in "${violations[@]}"; do
        echo "$violation"
    done
}

# Main execution
main() {
    local all_violations=()
    
    # Process each source root
    for source_root in "${SOURCE_ROOTS[@]}"; do
        # Find all .ts and .tsx files
        while IFS= read -r file; do
            if [ -f "$file" ]; then
                # Get violations for this file
                while IFS= read -r violation; do
                    if [ -n "$violation" ]; then
                        all_violations+=("$violation")
                    fi
                done < <(check_file_violations "$file")
            fi
        done < <(find "$source_root" -type f \( -name "*.ts" -o -name "*.tsx" \) 2>/dev/null || true)
    done
    
    # If there are violations, print them and exit with error
    if [ ${#all_violations[@]} -gt 0 ]; then
        echo "Found unscoped pairing-store calls:" >&2
        for violation in "${all_violations[@]}"; do
            echo "- $violation" >&2
        done
        exit 1
    fi
}

# Run main function
main "$@"
