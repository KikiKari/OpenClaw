#!/usr/bin/env bash
# abstraction-provenance: {"artifact_sha256": "3c5549b0cec4f97274c86e14f51945e98d07fbd1e2cb583a14e48a9809991b9b", "source_sha256": "b2b002bec47846f7cfa5b0d63d41193bca1173b893884b0339d8263cd9abbc6a", "target_language": "shell"}
# check_alive.py — portiert nach shell
# Quelle: python, OpenClaw@gateway1:tiktok-monitor/check_alive.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# Konstanten — entsprechen den Werten in tt_live.py, absichtlich dupliziert,
# um dieses Tool eigenständig zu halten. Wenn sich die Konstanten in
# tt_live.py ändern, sollten sie hier gespiegelt werden.
readonly REQUEST_TIMEOUT_SEC=15
readonly TT_AID="1988"  # TikTok webcast app id

readonly USER_AGENT="Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36"

# ---------------------------------------------------------------------------
# Hilfsfunktionen
# ---------------------------------------------------------------------------

now_iso() {
    # UTC ISO 8601 mit abschließendem Z, Sekundengenauigkeit.
    date -u +"%Y-%m-%dT%H:%M:%SZ"
}

http_get() {
    local url="$1"
    local status=0
    local body=""

    # Temporäre Dateien für Header und Body
    local header_file
    local body_file
    header_file=$(mktemp)
    body_file=$(mktemp)
    
    # Sicherstellen, dass die temporären Dateien gelöscht werden
    trap 'rm -f "$header_file" "$body_file"' EXIT

    # cURL mit benutzerdefinierten Headern aufrufen
    if curl -s -w "%{http_code}" \
           -H "User-Agent: $USER_AGENT" \
           -H "Accept: text/html,application/json,*/*" \
           -H "Accept-Language: en-US,en;q=0.9" \
           -H "Referer: https://www.tiktok.com/" \
           --max-time "$REQUEST_TIMEOUT_SEC" \
           --output "$body_file" \
           --dump-header "$header_file" \
           "$url" > /dev/null; then
        status=$(tail -n 1 "$header_file")
        body=$(cat "$body_file")
    else
        status=0
        body=""
    fi

    echo "$status"
    echo "$body"
}

check_alive() {
    local room_id="$1"
    local url="https://webcast.tiktok.com/webcast/room/check_alive/?aid=${TT_AID}&room_ids=${room_id}"
    local response
    local status
    local body

    # Antwort von http_get abrufen
    response=$(http_get "$url")
    status=$(echo "$response" | head -n 1)
    body=$(echo "$response" | tail -n +2)

    # Überprüfen, ob der Status 200 ist und der Body nicht leer ist
    if [[ "$status" != "200" ]] || [[ -z "$body" ]]; then
        echo "null"
        return
    fi

    # JSON parsen und alive-Wert extrahieren
    local alive
    alive=$(echo "$body" | jq -r '.data[0].alive // null')

    # Überprüfen, ob alive ein gültiger Wert ist
    if [[ "$alive" == "true" ]]; then
        echo "true"
    elif [[ "$alive" == "false" ]]; then
        echo "false"
    else
        echo "null"
    fi
}

# ---------------------------------------------------------------------------
# Hauptprogramm
# ---------------------------------------------------------------------------

main() {
    local argv=("$@")

    if [[ ${#argv[@]} -ne 2 ]]; then
        echo "usage: check_alive.sh <room_id>" >&2
        exit 2
    fi

    local room_id="${argv[1]}"
    if [[ -z "$room_id" ]] || ! [[ "$room_id" =~ ^[0-9]+$ ]]; then
        echo "error: invalid room_id (must be numeric): '$room_id'" >&2
        exit 2
    fi

    local alive
    alive=$(check_alive "$room_id")

    if [[ "$alive" == "null" ]]; then
        echo "error: failed to check room_id $room_id (HTTP, parse, or empty response)" >&2
        exit 2
    fi

    local checked_at
    checked_at=$(now_iso)

    # JSON-Ausgabe erstellen
    jq -n --arg room_id "$room_id" \
          --argjson alive "$alive" \
          --arg checked_at "$checked_at" \
          '{room_id: $room_id, alive: $alive, checked_at: $checked_at}' | \
    jq .

    if [[ "$alive" == "true" ]]; then
        exit 0
    else
        exit 1
    fi
}

# Skript starten
main "$@"
