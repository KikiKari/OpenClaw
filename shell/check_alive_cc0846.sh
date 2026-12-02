#!/usr/bin/env bash
# abstraction-provenance: {"artifact_sha256": "6671b0ce125ae9476be937c82fc8ef046cf31cfe8edaaf729aed77bdafc8f288", "source_sha256": "cc0846b5b7cd039e07cf8556c16bf6203d0b3f74068f6f2da7f81cc273bbf377", "target_language": "shell"}
# check_alive.py — portiert nach shell
# Quelle: python, OpenClaw@gateway2:tiktok-monitor/check_alive.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# Konstanten — übereinstimmend mit tt_live.py, absichtlich dupliziert,
# um dieses Tool eigenständig zu halten. Falls sich die Konstanten in
# tt_live.py ändern, hier spiegeln.
readonly REQUEST_TIMEOUT_SEC=15
readonly TT_AID="1988"  # TikTok webcast app id

readonly USER_AGENT="Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36"

# ---------------------------------------------------------------------------
# Hilfsfunktionen
# ---------------------------------------------------------------------------

# Gibt aktuelle UTC-Zeit im ISO 8601-Format mit Sekundenpräzision und 'Z' zurück.
now_iso() {
  date -u +"%Y-%m-%dT%H:%M:%SZ"
}

# Führt einen HTTP GET-Request mit curl durch.
# Gibt Statuscode und Antwortkörper auf stdout aus, getrennt durch ein Leerzeichen.
http_get() {
  local url="$1"
  local status
  local body

  # Temporäre Dateien für Header und Body anlegen
  local header_file
  local body_file
  header_file=$(mktemp)
  body_file=$(mktemp)

  # Sicherstellen, dass die Temp-Dateien am Ende gelöscht werden
  trap 'rm -f "$header_file" "$body_file"' EXIT

  # cURL aufrufen mit benutzerdefinierten Headern
  status=$(curl \
    --silent \
    --show-error \
    --fail \
    --include \
    --request GET \
    --location \
    --max-time "$REQUEST_TIMEOUT_SEC" \
    --user-agent "$USER_AGENT" \
    --header "Accept: text/html,application/json,*/*" \
    --header "Accept-Language: en-US,en;q=0.9" \
    --header "Referer: https://www.tiktok.com/" \
    --output "$body_file" \
    --dump-header "$header_file" \
    "$url" 2>/dev/null || echo "0")

  # Wenn curl fehlgeschlagen ist, leeren Body zurückgeben
  if [[ "$status" == "0" ]]; then
    echo "0 "
    return
  fi

  # Statuscode aus dem Header extrahieren
  status=$(head -n1 "$header_file" | cut -d' ' -f2)

  # Body ausgeben
  body=$(cat "$body_file")
  echo "$status $body"
}

# Prüft, ob ein Raum aktiv ist, indem webcast/room/check_alive aufgerufen wird.
# Gibt "true", "false" oder nichts bei Fehler zurück.
check_alive() {
  local room_id="$1"
  local url="https://webcast.tiktok.com/webcast/room/check_alive/?aid=${TT_AID}&room_ids=${room_id}"

  local result
  result=$(http_get "$url")

  local status
  local body
  status=$(echo "$result" | cut -d' ' -f1)
  body=$(echo "$result" | cut -d' ' -f2-)

  # Bei Fehler oder leerem Body abbrechen
  if [[ "$status" != "200" ]] || [[ -z "$body" ]]; then
    return 1
  fi

  # JSON parsen und "alive"-Wert extrahieren
  local alive
  alive=$(echo "$body" | jq -r '.data[0].alive // empty' 2>/dev/null)

  # Wenn alive-Wert nicht gefunden wurde, Fehler
  if [[ -z "$alive" ]]; then
    return 1
  fi

  echo "$alive"
}

# ---------------------------------------------------------------------------
# Hauptprogramm
# ---------------------------------------------------------------------------

main() {
  # Prüfen, ob genau ein Argument übergeben wurde
  if [[ $# -ne 1 ]]; then
    echo "usage: check_alive.sh <room_id>" >&2
    exit 2
  fi

  local room_id="$1"

  # Raum-ID validieren (numerisch und nicht leer)
  if [[ -z "$room_id" ]] || ! [[ "$room_id" =~ ^[0-9]+$ ]]; then
    echo "error: invalid room_id (must be numeric): '$room_id'" >&2
    exit 2
  fi

  # Prüfung durchführen
  local alive
  alive=$(check_alive "$room_id" 2>/dev/null || echo "")

  # Bei Fehlermeldung ausgeben und beenden
  if [[ -z "$alive" ]]; then
    echo "error: failed to check room_id $room_id (HTTP, parse, or empty response)" >&2
    exit 2
  fi

  # Ergebnis als JSON ausgeben
  jq -n \
    --arg room_id "$room_id" \
    --arg alive "$alive" \
    --arg checked_at "$(now_iso)" \
    '{room_id: $room_id, alive: ($alive | test("true")), checked_at: $checked_at}' | jq .

  # Exit-Code basierend auf alive-Wert setzen
  if [[ "$alive" == "true" ]]; then
    exit 0
  else
    exit 1
  fi
}

main "$@"
