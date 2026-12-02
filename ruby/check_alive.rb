#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "1e68c8fc35f891a1f2f6280f547e81af2f34cc80db6242fa1d51a7b062622047", "source_sha256": "b2b002bec47846f7cfa5b0d63d41193bca1173b893884b0339d8263cd9abbc6a", "target_language": "ruby"}
# check_alive.py — portiert nach ruby
# Quelle: python, OpenClaw@gateway1:tiktok-monitor/check_alive.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# frozen_string_literal: true

# check_alive.rb — One-shot TikTok room liveness check.
#
# Part of the separate browser-free tiktok-monitor component.
# Standalone tool. Python port of the browser-console check_alive snippet.
# Takes a numeric room_id, calls webcast/room/check_alive, prints the
# result as a flat JSON object to stdout.
#
# Self-contained: no import of tt_live.py, no shared helpers.
#
# Usage:
#   check_alive.rb <room_id>
#
# Exit codes:
#   0  room is alive
#   1  room is NOT alive (offline / ended)
#   2  error: usage, validation, HTTP fetch, or parse failure
#
# stdout: one JSON object with these fields:
#   room_id     (string, as passed in)
#   alive       (bool)
#   checked_at  (UTC ISO 8601, second precision)

require 'json'
require 'net/http'
require 'uri'
require 'time'

# ---------------------------------------------------------------------------
# Constants — match tt_live.py's values, intentionally duplicated to keep
# this tool standalone. If tt_live.py's constants change, mirror them here.
# ---------------------------------------------------------------------------

REQUEST_TIMEOUT_SEC = 15
TT_AID = '1988' # TikTok webcast app id

USER_AGENT = [
  'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 ',
  '(KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36'
].join

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

# UTC ISO 8601 with trailing Z, second precision.
def now_iso
  Time.now.utc.strftime('%Y-%m-%dT%H:%M:%SZ')
end

# GET a URL via Net::HTTP. Returns [status, body_bytes].
# Returns [0, ''] on URL/network/timeout errors.
def http_get(url)
  uri = URI(url)
  req = Net::HTTP::Get.new(uri)
  req['User-Agent'] = USER_AGENT
  req['Accept'] = 'text/html,application/json,*/*'
  req['Accept-Language'] = 'en-US,en;q=0.9'
  req['Referer'] = 'https://www.tiktok.com/'

  res = Net::HTTP.start(
    uri.hostname,
    uri.port,
    use_ssl: uri.scheme == 'https',
    open_timeout: REQUEST_TIMEOUT_SEC,
    read_timeout: REQUEST_TIMEOUT_SEC
  ) { |http| http.request(req) }

  [res.code.to_i, res.body]
rescue StandardError
  [0, '']
end

# Call webcast/room/check_alive for a single room_id.
#
# Endpoint:
#   https://webcast.tiktok.com/webcast/room/check_alive/?aid=1988&room_ids=<id>
#
# Response shape:
#   { "data": [ { "alive": bool, "room_id": int } ], "status_code": 0, ... }
#
# Returns:
#   true   if data[0].alive is truthy
#   false  if data[0] exists and alive is falsy
#   nil    on any failure (non-200, JSON decode error, empty data array)
def check_alive(room_id)
  url = "https://webcast.tiktok.com/webcast/room/check_alive/?aid=#{TT_AID}&room_ids=#{room_id}"
  status, body = http_get(url)
  return nil if status != 200 || body.empty?

  envelope = JSON.parse(body, symbolize_names: false)
  items = envelope['data'] || []
  return nil if items.empty?

  first = items[0] || {}
  !!first['alive']
rescue JSON::ParserError
  nil
end

# ---------------------------------------------------------------------------
# main
# ---------------------------------------------------------------------------

def main(argv)
  if argv.length != 2
    $stderr.puts 'usage: check_alive.rb <room_id>'
    return 2
  end

  room_id = argv[1].strip
  unless room_id.match?(/\A\d+\z/)
    $stderr.puts "error: invalid room_id (must be numeric): #{argv[1].inspect}"
    return 2
  end

  alive = check_alive(room_id)
  if alive.nil?
    $stderr.puts "error: failed to check room_id #{room_id} (HTTP, parse, or empty response)"
    return 2
  end

  out = {
    'room_id' => room_id,
    'alive' => alive,
    'checked_at' => now_iso
  }
  puts JSON.pretty_generate(out)
  alive ? 0 : 1
end

raise SystemExit, main(ARGV) if $PROGRAM_NAME == __FILE__
