#!/bin/bash
# abstraction-provenance: {"artifact_sha256": "90a58102109508152f5efff1fd04c05e7ac4ab63d87f9489688355350857b235", "source_sha256": "4b9b7d6c4641eeedbd12ccd0f2d9978088f146c6c83d2fc495a29b6f24b2380f", "target_language": "shell"}
# tt_live.py — portiert nach shell
# Quelle: python, workspace@local:tiktok-monitor/tt_live.py
# Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# Constants
FORMAT_CAP="360"
MIN_POLL_MINUTES=10
DEFAULT_DAEMON_HOURS=24
URL_RETENTION_DAYS=3
IDENTITY_RETENTION_DAYS=90
REQUEST_TIMEOUT_SEC=15
TT_AID="1988"

USER_AGENT="Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36"

DEFAULT_WORKSPACE="${HOME}/.openclaw/workspace/tiktok-monitor"
DEFAULT_IDENTITY_DIR="${HOME}/.openclaw/workspace/tiktok-names"

# Functions
resolve_workspace() {
  local env_ws="${TT_LIVE_WORKSPACE:-}"
  if [ -n "$env_ws" ]; then
    echo "${env_ws/#\~/$HOME}"
  else
    echo "$DEFAULT_WORKSPACE"
  fi
}

ensure_dirs() {
  local ws="$1"
  mkdir -p "${ws}/state/tt-live"
}

resolve_identity_dir() {
  local ws="$1"
  local configured="${TT_LIVE_IDENTITY_DIR:-}"
  if [ -n "$configured" ]; then
    echo "${configured/#\~/$HOME}"
  elif [ -n "${TT_LIVE_WORKSPACE:-}" ]; then
    echo "${ws}/tiktok-names"
  else
    echo "$DEFAULT_IDENTITY_DIR"
  fi
}

atomic_json_write() {
  local path="$1"
  local value="$2"
  mkdir -p "${path%/*}"
  local temp_file
  temp_file=$(mktemp --tmpdir="${path%/*}" ".${path##*/}.XXXXXX")
  echo "$value" > "$temp_file"
  mv "$temp_file" "$path"
}

now_iso() {
  date -u +"%Y-%m-%dT%H:%M:%SZ"
}

identity_retention_days() {
  local raw="${TT_LIVE_IDENTITY_RETENTION_DAYS:-}"
  if [ -n "$raw" ]; then
    if [[ "$raw" =~ ^[0-9]+$ ]]; then
      echo "$((raw > 0 ? raw : 0))"
    else
      echo "$IDENTITY_RETENTION_DAYS"
    fi
  else
    echo "$IDENTITY_RETENTION_DAYS"
  fi
}

http_get() {
  local url="$1"
  local timeout="${2:-$REQUEST_TIMEOUT_SEC}"
  local extra_headers="${3:-}"
  local ua="$USER_AGENT"
  local accept="text/html,application/json,*/*"
  local lang="en-US,en;q=0.9"
  local referer="https://www.tiktok.com/"
  curl --silent --fail --max-time "$timeout" \
    --user-agent "$ua" \
    --header "Accept: $accept" \
    --header "Accept-Language: $lang" \
    --header "Referer: $referer" \
    ${extra_headers:+--header "$extra_headers"} \
    "$url"
}

stream_url_is_playable() {
  local url="$1"
  local timeout="${2:-$REQUEST_TIMEOUT_SEC}"
  local ua="$USER_AGENT"
  local accept="application/vnd.apple.mpegurl,application/x-mpegURL,*/*"
  local referer="https://www.tiktok.com/"
  local range="bytes=0-4095"
  local response
  response=$(curl --silent --fail --max-time "$timeout" \
    --user-agent "$ua" \
    --header "Accept: $accept" \
    --header "Referer: $referer" \
    --header "Range: $range" \
    "$url")
  if [ -n "$response" ]; then
    if [[ "$url" =~ \.m3u8$ ]]; then
      grep -q "#EXTM3U" <<< "$response"
    else
      [ -n "$response" ]
    fi
  else
    return 1
  fi
}

parse_sigi_state() {
  local html_bytes="$1"
  local html
  html=$(echo "$html_bytes" | iconv -f UTF-8 -t UTF-8//IGNORE)
  local marker='<script id="SIGI_STATE" type="application/json">'
  local start=${html#*$marker}
  if [ "$start" = "$html" ]; then
    return 1
  fi
  start=${start#*>}
  local end=${start%%</script>*}
  echo "$end"
}

fetch_user_live_page() {
  local username="$1"
  local url="https://www.tiktok.com/@${username}/live"
  local response
  response=$(http_get "$url")
  if [ -n "$response" ]; then
    parse_sigi_state "$response"
  fi
}

is_live_from_sigi() {
  local record="$1"
  local status=$(jq -r '.status' <<< "$record")
  local room_id=$(jq -r '.room_id' <<< "$record")
  if [ "$status" = "2" ]; then
    return 0
  elif [ -n "$room_id" ] && [ "$room_id" != "0" ]; then
    return 0
  else
    return 1
  fi
}

fetch_room_info() {
  local room_id="$1"
  local url="https://webcast.tiktok.com/webcast/room/info/?aid=${TT_AID}&room_id=${room_id}"
  local response
  response=$(http_get "$url")
  if [ -n "$response" ]; then
    jq -r '.data' <<< "$response"
  fi
}

fetch_check_alive() {
  local room_id="$1"
  local url="https://webcast.tiktok.com/webcast/room/check_alive/?aid=${TT_AID}&room_ids=${room_id}"
  local response
  response=$(http_get "$url")
  if [ -n "$response" ]; then
    jq -r '.data[0].alive' <<< "$response"
  fi
}

extract_all_qualities() {
  local room_info="$1"
  local stream_url
  stream_url=$(jq -r '.stream_url' <<< "$room_info")
  if [ -z "$stream_url" ]; then
    return
  fi

  # Layout A
  local sdk_stream_data
  sdk_stream_data=$(jq -r '.live_core_sdk_data.pull_data.stream_data' <<< "$stream_url")
  if [ -n "$sdk_stream_data" ]; then
    jq -r '.data | keys[]' <<< "$sdk_stream_data"
  fi

  # Layout B
  local hls_pull_url_map
  hls_pull_url_map=$(jq -r '.hls_pull_url_map' <<< "$stream_url")
  if [ -n "$hls_pull_url_map" ]; then
    jq -r 'keys[]' <<< "$hls_pull_url_map"
  fi
}

pick_hd_hls() {
  local room_info="$1"
  local qualities
  qualities=$(extract_all_qualities "$room_info")
  if [ -z "$qualities" ]; then
    return
  fi

  # Prefer "hd" (720p) or next best available
  local preferred_order="hd hd_60 uhd_60 origin sd ld ao"
  local best_quality
  for quality in $preferred_order; do
    best_quality=$(grep -m1 "^$quality$" <<< "$qualities")
    if [ -n "$best_quality" ]; then
      break
    fi
  done

  if [ -n "$best_quality" ]; then
    local hls_url
    hls_url=$(jq -r ".stream_url.live_core_sdk_data.pull_data.stream_data.data.${best_quality}.main.hls" <<< "$room_info")
    if [ -z "$hls_url" ]; then
      hls_url=$(jq -r ".stream_url.hls_pull_url_map.${best_quality}" <<< "$room_info")
    fi
    echo "$hls_url"
  fi
}

summarize_room_info() {
  local room_info="$1"
  local summary
  summary=$(jq -r '
    {
      title: .title,
      viewers: .user_count | tonumber,
      total_viewers: .stats.total_user | tonumber,
      likes: (.stats.like_count // .like_count) | tonumber,
      owner_nickname: .owner.nickname,
      owner_handle: .owner.display_id,
      followers: .owner.follow_info.follower_count | tonumber,
      following: .owner.follow_info.following_count | tonumber,
      started_at_epoch: (.create_time // .start_time) | tonumber,
      started_at: (.create_time // .start_time) | tonumber | strftime("%Y-%m-%dT%H:%M:%SZ")
    }
  ' <<< "$room_info")
  echo "$summary"
}

extract_via_ytdlp() {
  local username="$1"
  if command -v yt-dlp &> /dev/null; then
    yt-dlp -g -f "best[height<=720]/best" "https://www.tiktok.com/@${username}/live"
  fi
}

extract_via_streamlink() {
  local username="$1"
  if command -v streamlink &> /dev/null; then
    streamlink --stream-url "https://www.tiktok.com/@${username}/live" "720p,best,480p,360p,worst"
  fi
}

extract_stream_url() {
  local room_id="$1"
  local username="$2"
  local room_info="${3:-}"
  if [ -z "$room_info" ]; then
    room_info=$(fetch_room_info "$room_id")
  fi

  local url
  url=$(pick_hd_hls "$room_info")
  if [ -n "$url" ] && stream_url_is_playable "$url"; then
    echo "$url"
    return
  fi

  url=$(extract_via_ytdlp "$username")
  if [ -n "$url" ] && stream_url_is_playable "$url"; then
    echo "$url"
    return
  fi

  url=$(extract_via_streamlink "$username")
  if [ -n "$url" ] && stream_url_is_playable "$url"; then
    echo "$url"
    return
  fi
}

# Identity store
IdentityStore_load_identity() {
  local sec_uid="$1"
  local ident_path
  ident_path=$(resolve_identity_dir "$(resolve_workspace)")/identities/${sec_uid}.json
  if [ -f "$ident_path" ]; then
    cat "$ident_path"
  fi
}

IdentityStore_save_identity() {
  local sec_uid="$1"
  local record="$2"
  local ident_path
  ident_path=$(resolve_identity_dir "$(resolve_workspace)")/identities/${sec_uid}.json
  atomic_json_write "$ident_path" "$record"
}

IdentityStore_load_pointer() {
  local unique_id="$1"
  local ptr_path
  ptr_path=$(resolve_identity_dir "$(resolve_workspace)")/pointers/${unique_id}.json
  if [ -f "$ptr_path" ]; then
    cat "$ptr_path"
  fi
}

IdentityStore_write_pointer() {
  local unique_id="$1"
  local sec_uid="$2"
  local current="${3:-true}"
  local ptr_path
  ptr_path=$(resolve_identity_dir "$(resolve_workspace)")/pointers/${unique_id}.json
  local record
  record=$(jq -n \
    --arg unique_id "$unique_id" \
    --arg sec_uid "$sec_uid" \
    --argjson current "$current" \
    '{unique_id: $unique_id, sec_uid: $sec_uid, current: $current}')
  atomic_json_write "$ptr_path" "$record"
}

IdentityStore_update_from_scrape() {
  local scrape="$1"
  local sec_uid
  sec_uid=$(jq -r '.sec_uid' <<< "$scrape")
  local unique_id
  unique_id=$(jq -r '.unique_id' <<< "$scrape")
  if [ -z "$sec_uid" ] || [ -z "$unique_id" ]; then
    return
  fi

  local existing
  existing=$(IdentityStore_load_identity "$sec_uid")
  local prev_unique_id
  prev_unique_id=$(jq -r '.unique_id_current' <<< "$existing")
  local rename_detected=false
  if [ "$prev_unique_id" != "$unique_id" ]; then
    rename_detected=true
  fi

  local new_record
  new_record=$(jq -n \
    --arg sec_uid "$sec_uid" \
    --arg unique_id "$unique_id" \
    --argjson rename_detected "$rename_detected" \
    '{sec_uid: $sec_uid, unique_id_current: $unique_id, rename_detected: $rename_detected}')
  IdentityStore_save_identity "$sec_uid" "$new_record"
  IdentityStore_write_pointer "$unique_id" "$sec_uid"
  echo "$sec_uid"
}

# State store
StateStore_read() {
  local sec_uid="$1"
  local state_path
  state_path=$(resolve_workspace)/state/tt-live/${sec_uid}.state.json
  if [ -f "$state_path" ]; then
    cat "$state_path"
  else
    jq -n '{sec_uid: $sec_uid, is_live: false, current_room_id: null, last_check_ts: null, stream_urls: []}' --arg sec_uid "$sec_uid"
  fi
}

StateStore_write() {
  local sec_uid="$1"
  local state="$2"
  local state_path
  state_path=$(resolve_workspace)/state/tt-live/${sec_uid}.state.json
  atomic_json_write "$state_path" "$state"
}

StateStore_add_url() {
  local sec_uid="$1"
  local room_id="$2"
  local url="$3"
  local state
  state=$(StateStore_read "$sec_uid")
  local urls
  urls=$(jq -r '.stream_urls[] | select(.room_id == $room_id and .url == $url)' --arg room_id "$room_id" --arg url "$url" <<< "$state")
  if [ -z "$urls" ]; then
    state=$(jq '.stream_urls += [{room_id: $room_id, url: $url, captured_at: $captured_at}]' --arg room_id "$room_id" --arg url "$url" --arg captured_at "$(now_iso)" <<< "$state")
    StateStore_write "$sec_uid" "$state"
  fi
}

# Event writer
EventWriter_write() {
  local sec_uid="$1"
  local evt="$2"
  shift 2
  local parts=("ts=$(now_iso)" "evt=$evt" "sec_uid=$sec_uid")
  while [ $# -gt 0 ]; do
    parts+=("$1")
    shift
  done
  local line
  line=$(printf "%s " "${parts[@]}")
  line+='\n'
  local event_path
  event_path=$(resolve_workspace)/state/tt-live/${sec_uid}.events
  printf "%s" "$line" >> "$event_path"
}

# Subcommands
cmd_check() {
  local username="$1"
  local room_info_flag="$2"
  local ws
  ws=$(resolve_workspace)
  ensure_dirs "$ws"
  local ids_dir
  ids_dir=$(resolve_identity_dir "$ws")

  local scrape
  scrape=$(fetch_user_live_page "$username")
  if [ -z "$scrape" ]; then
    echo "error: could not fetch /@${username}/live" >&2
    return 2
  fi

  local sec_uid
  sec_uid=$(IdentityStore_update_from_scrape "$scrape")
  if [ -z "$sec_uid" ]; then
    echo "error: identity update failed" >&2
    return 2
  fi

  local live=false
  if is_live_from_sigi "$scrape"; then
    live=true
  fi

  local room_id
  room_id=$(jq -r '.room_id' <<< "$scrape")
  if [ "$live" = false ]; then
    room_id=""
  fi

  local state
  state=$(StateStore_read "$sec_uid")
  state=$(jq '.is_live = $live | .current_room_id = $room_id | .last_check_ts = $last_check_ts' --argjson live "$live" --arg room_id "$room_id" --arg last_check_ts "$(now_iso)" <<< "$state")
  StateStore_write "$sec_uid" "$state"

  local out
  out=$(jq -n \
    --arg sec_uid "$sec_uid" \
    --arg unique_id "$(jq -r '.unique_id' <<< "$scrape")" \
    --arg nickname "$(jq -r '.nickname' <<< "$scrape")" \
    --arg user_id "$(jq -r '.user_id' <<< "$scrape")" \
    --argjson live "$live" \
    --arg room_id "$room_id" \
    --arg title "$(jq -r '.title' <<< "$scrape")" \
    --arg start_time "$(jq -r '.start_time' <<< "$scrape")" \
    '{sec_uid: $sec_uid, unique_id: $unique_id, nickname: $nickname, user_id: $user_id, live: $live, room_id: $room_id, title: $title, start_time: $start_time}')
  if [ "$live" = true ] && [ "$room_info_flag" = true ]; then
    local room_info
    room_info=$(fetch_room_info "$room_id")
    if [ -n "$room_info" ]; then
      out=$(jq '.info = $room_info' --argjson room_info "$room_info" <<< "$out")
    fi
  fi
  echo "$out"
  if [ "$live" = true ]; then
    return 0
  else
    return 1
  fi
}

cmd_url() {
  local username="$1"
  local json_flag="$2"
  local verbose_flag="$3"
  local ws
  ws=$(resolve_workspace)
  ensure_dirs "$ws"

  local scrape
  scrape=$(fetch_user_live_page "$username")
  if [ -z "$scrape" ]; then
    echo "error: could not fetch /@${username}/live" >&2
    return 2
  fi

  local sec_uid
  sec_uid=$(IdentityStore_update_from_scrape "$scrape")
  if [ -z "$sec_uid" ]; then
    echo "error: identity update failed" >&2
    return 2
  fi

  if ! is_live_from_sigi "$scrape"; then
    echo "error: @${username} is not live" >&2
    return 1
  fi

  local room_id
  room_id=$(jq -r '.room_id' <<< "$scrape")
  if [ -z "$room_id" ] || [ "$room_id" = "0" ]; then
    echo "error: no room_id for live user @${username}" >&2
    return 2
  fi

  local url
  url=$(extract_stream_url "$room_id" "$username")
  if [ -z "$url" ]; then
    echo "error: could not extract stream URL" >&2
    return 2
  fi

  StateStore_add_url "$sec_uid" "$room_id" "$url"

  if [ "$json_flag" = true ]; then
    local out
    out=$(jq -n \
      --arg url "$url" \
      --arg source "api" \
      --arg room_id "$room_id" \
      --arg unique_id "$(jq -r '.unique_id' <<< "$scrape")" \
      --arg nickname "$(jq -r '.nickname' <<< "$scrape")" \
      '{url: $url, source: $source, room_id: $room_id, unique_id: $unique_id, nickname: $nickname}')
    echo "$out"
  else
    echo "$url"
  fi

  if [ "$verbose_flag" = true ]; then
    echo "# source: api" >&2
  fi
}

cmd_daemon() {
  local username="$1"
  local hours="$2"
  local poll_min="$3"
  local ws
  ws=$(resolve_workspace)
  ensure_dirs "$ws"

  local first_scrape
  first_scrape=$(fetch_user_live_page "$username")
  if [ -z "$first_scrape" ]; then
    echo "error: could not anchor identity for @${username}" >&2
    return 2
  fi

  local sec_uid
  sec_uid=$(IdentityStore_update_from_scrape "$first_scrape")
  if [ -z "$sec_uid" ]; then
    echo "error: identity update failed" >&2
    return 2
  fi

  local unique_id
  unique_id=$(jq -r '.unique_id' <<< "$first_scrape")

  local deadline=$(( $(date +%s) + hours * 3600 ))
  local transitions=0
  local last_was_live=false

  EventWriter_write "$sec_uid" "daemon_start" "unique_id=$unique_id" "hours=$hours" "poll_sec=$((poll_min * 60))"
  echo "[tt-live] daemon started for @${username} (sec_uid=${sec_uid}, hours=${hours}, poll=${poll_min}min)" >&2

  while [ $(date +%s) -lt $deadline ]; do
    local scrape
    scrape=$(fetch_user_live_page "$username")
    if [ -z "$scrape" ]; then
      EventWriter_write "$sec_uid" "poll_err" "unique_id=$unique_id" "reason=fetch_failed"
      sleep $((poll_min * 60))
      continue
    fi

    local new_sec_uid
    new_sec_uid=$(IdentityStore_update_from_scrape "$scrape")
    if [ "$new_sec_uid" != "$sec_uid" ]; then
      EventWriter_write "$sec_uid" "poll_err" "unique_id=$unique_id" "reason=sec_uid_changed" "new_sec_uid=$new_sec_uid"
      sleep $((poll_min * 60))
      continue
    fi

    local live=false
    if is_live_from_sigi "$scrape"; then
      live=true
    fi

    EventWriter_write "$sec_uid" "poll_ok" "unique_id=$unique_id" "alive=$live"

    if [ "$live" = true ] && [ "$last_was_live" = false ]; then
      local room_id
      room_id=$(jq -r '.room_id' <<< "$scrape")
      local url
      url=$(extract_stream_url "$room_id" "$username")
      StateStore_add_url "$sec_uid" "$room_id" "$url"
      EventWriter_write "$sec_uid" "go_live" "unique_id=$unique_id" "room_id=$room_id" "stream_url=$url"
      transitions=$((transitions + 1))
      last_was_live=true
    elif [ "$live" = false ] && [ "$last_was_live" = true ]; then
      EventWriter_write "$sec_uid" "go_offline" "unique_id=$unique_id"
      transitions=$((transitions + 1))
      last_was_live=false
    fi

    sleep $((poll_min * 60))
  done

  EventWriter_write "$sec_uid" "daemon_end" "unique_id=$unique_id" "reason=timer_expired" "transitions=$transitions"
  echo "[tt-live] daemon ended (timer_expired, transitions=${transitions})" >&2
}

# Main
main() {
  local cmd="$1"
  shift
  case "$cmd" in
    check)
      cmd_check "$@"
      ;;
    url)
      cmd_url "$@"
      ;;
    daemon)
      cmd_daemon "$@"
      ;;
    *)
      echo "error: unknown command" >&2
      return 2
      ;;
  esac
}

main "$@"
