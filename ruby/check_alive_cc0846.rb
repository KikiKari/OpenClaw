#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "da7bad316d6a5bdddd63b9ec77e1b8f30bdd7180f53f4fb83a21f5a9779131e1", "source_sha256": "cc0846b5b7cd039e07cf8556c16bf6203d0b3f74068f6f2da7f81cc273bbf377", "target_language": "ruby"}
# check_alive.py — portiert nach ruby
# Quelle: python, OpenClaw@gateway2:tiktok-monitor/check_alive.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# frozen_string_literal: true

# check_alive.rb — One-shot TikTok room liveness check.
#
# Standalone tool. Ruby port of the browser-console check_alive snippet.
# Takes a numeric room_id, calls webcast/room/check_alive, prints the
# result as a flat JSON object to stdout.
#
# Self-contained: no import of tt_live.rb, no shared helpers.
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
# Constants — match tt_live.rb's values, intentionally duplicated to keep
# this tool standalone. If tt_live.rb's constants change, mirror them here.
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

def now_iso
  # UTC ISO 8601 with trailing Z, second precision.
  Time.now.utc.strftime('%Y-%m-%dT%H:%M:%SZ')
end

def http_get(url)
  # GET a URL via Net::HTTP. Returns [status, body_bytes].
  # Returns [0, ''] on URL/network/timeout errors.

  uri = URI.parse(url)
  http = Net::HTTP.new(uri.host, uri.port)
  http.use_ssl = true
  http.open_timeout = REQUEST_TIMEOUT_SEC
  http.read_timeout = REQUEST_TIMEOUT_SEC

  request = Net::HTTP::Get.new(uri)
  request['User-Agent'] = USER_AGENT
  request['Accept'] = 'text/html,application/json,*/*'
  request['Accept-Language'] = 'en-US,en;q=0.9'
  request['Referer'] = 'https://www.tiktok.com/'

  response = http.request(request)
  [response.code.to_i, response.body]
rescue StandardError
  [0, '']
end

def check_alive(room_id)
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

  url = "https://webcast.tiktok.com/webcast/room/check_alive/?aid=#{TT_AID}&room_ids=#{room_id}"
  status, body = http_get(url)

  return nil if status != 200 || body.nil? || body.empty?

  begin
    envelope = JSON.parse(body)
  rescue JSON::ParserError
    return nil
  end

  items = envelope['data'] || []
  return nil if items.empty?

  first = items[0] || {}
  !!first['alive']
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

raise SystemExit, main(ARGV) if __FILE__ == $0
