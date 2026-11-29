#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "9bc4221eb1a7c489263b90daf0c534596c534cc2f9869a830e57d8234a848ee4", "source_sha256": "45aea0585b505f4595b62dea70da07f9651b9a258792f87151bc4daad2591185", "target_language": "ruby"}
# tiktok_dispatch.py — portiert nach ruby
# Quelle: python, workspace@local:tiktok-monitor/tiktok_dispatch.py
# Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

require 'json'
require 'net/http'
require 'open3'
require 'pathname'
require 'tempfile'
require 'uri'

EXIT_OFFLINE = 1
EXIT_TECHNICAL = 2
EXIT_USAGE = 64
EXIT_OVERLOADED = 75
HANDLE_RE = /^[A-Za-z0-9._]{1,24}$/
URL_RE = %r{https?://[^\s"'<>]+}
MAX_CAPTURE = 1024 * 1024
DEFAULT_MAX_ACTIVE = 1
OFFLINE_RECHECK_DELAY_SECONDS = 8
STREAM_USER_AGENT = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Safari/537.36"

ROOT = File.expand_path(File.dirname(__FILE__) + '/../')
MONITOR = ROOT + '/tiktok-monitor/tt-live.sh'
PW_ENHANCED = ROOT + '/skills/tiktok-live-mon'
PW_BASIC = ROOT + '/skills/tiktok-live/scripts'

begin
  require_relative './tt_live'
rescue LoadError
  TT_LIVE = nil
end

QUALITY_LABELS = {
  "origin" => "Original", "uhd_60" => "1080p60", "hd_60" => "720p60",
  "hd" => "720p", "sd" => "540p", "ld" => "360p", "ao" => "Audio",
}
QUALITY_ORDER = ["origin", "uhd_60", "hd_60", "hd", "sd", "ld"]

Result = Struct.new(:status, :method, :exit_code, :url, :info, :qualities, :room_id, :source_data)

def max_active_dispatchers
  raw = ENV['TIKTOK_DISPATCH_MAX_ACTIVE'] || DEFAULT_MAX_ACTIVE.to_s
  begin
    [1, [raw.to_i, 32].min].max
  rescue ArgumentError
    DEFAULT_MAX_ACTIVE
  end
end

def acquire_dispatch_slot
  lock_root = Pathname.new(ENV['TIKTOK_DISPATCH_LOCK_DIR'] || '/tmp')
  lock_root.mkpath
  (0...max_active_dispatchers).each do |slot|
    lock_file = File.open(lock_root + "openclaw-tiktok-dispatch-#{Process.uid}-#{slot}.lock", 'a+')
    begin
      lock_file.flock(File::LOCK_EX | File::LOCK_NB)
      return lock_file
    rescue Errno::EAGAIN, Errno::EACCES
      lock_file.close
    end
  end
  nil
end

def payload_for(result)
  payload = {
    "status" => result.status,
    "query_session" => ENV['TIKTOK_QUERY_SESSION_ID'],
    "execution" => ENV['TIKTOK_EXECUTION_CONTEXT'] || "auto",
    "node" => ENV['TIKTOK_NODE_ID'],
    "method" => result.method,
    "exit_code" => result.exit_code,
  }
  payload["url"] = result.url if result.url
  payload["info"] = result.info if result.info
  payload["qualities"] = result.qualities if result.qualities
  payload["room_id"] = result.room_id if result.room_id
  payload
end

def normalize_handle(raw)
  value = raw.strip.sub(/^@/, '').downcase
  unless HANDLE_RE.match?(value)
    raise ArgumentError, "invalid TikTok handle; expected 1-24 letters, digits, dots, or underscores"
  end
  value
end

def run_bounded(command, timeout)
  out_file = Tempfile.new('stdout')
  err_file = Tempfile.new('stderr')
  begin
    pid = Process.spawn(*command, out: out_file.path, err: err_file.path, pgroup: true)
  rescue Errno::ENOENT, Errno::EACCES => exc
    return [nil, "", exc.message]
  end
  
  timed_out = false
  begin
    Process.wait(pid, timeout: timeout)
  rescue Timeout::Error
    timed_out = true
    Process.kill('-TERM', pid)
    begin
      Process.wait(pid, timeout: 3)
    rescue Timeout::Error
      Process.kill('-KILL', pid)
      Process.wait(pid)
    end
  end
  
  out_file.rewind
  err_file.rewind
  stdout = out_file.read(MAX_CAPTURE + 1)
  stderr = err_file.read(MAX_CAPTURE + 1)
  truncated = stdout.bytesize > MAX_CAPTURE || stderr.bytesize > MAX_CAPTURE
  out_text = stdout[0, MAX_CAPTURE].force_encoding('UTF-8').scrub('?').strip
  err_text = stderr[0, MAX_CAPTURE].force_encoding('UTF-8').scrub('?').strip
  if truncated
    err_text = "#{err_text}\noutput truncated".strip
  end
  if timed_out
    return [nil, out_text, "timeout after #{timeout}s; #{err_text}".strip]
  end
  [Process.last_status&.exitstatus, out_text, err_text]
ensure
  out_file&.close
  out_file&.unlink
  err_file&.close
  err_file&.unlink
end

def json_object(*texts)
  candidates = []
  texts.each do |text|
    candidates << text
    candidates.concat(text.lines.reverse)
  end
  candidates.each do |candidate|
    candidate = candidate.strip
    next unless candidate.start_with?('{')
    begin
      value = JSON.parse(candidate)
      return value if value.is_a?(Hash)
    rescue JSON::ParserError
      next
    end
  end
  nil
end

def find_url(stdout, data)
  if data
    ['url', 'streamUrl', 'stream_url'].each do |key|
      value = data[key]
      return value if value.is_a?(String) && URL_RE.match?(value)
    end
    streams = data['streams']
    if streams.is_a?(Array)
      streams.each do |stream|
        if stream.is_a?(Hash)
          value = stream['url']
          return value if value.is_a?(String) && URL_RE.match?(value)
        end
      end
    end
  end
  stdout.lines.reverse.each do |line|
    value = line.strip
    return value if URL_RE.match?(value)
  end
  nil
end

def stream_url_is_playable(url, timeout)
  uri = URI(url)
  http = Net::HTTP.new(uri.host, uri.port)
  http.use_ssl = uri.scheme == 'https'
  http.open_timeout = [1, [timeout, 15].min].max
  http.read_timeout = [1, [timeout, 15].min].max
  
  request = Net::HTTP::Get.new(uri.request_uri)
  request['User-Agent'] = STREAM_USER_AGENT
  request['Accept'] = 'application/vnd.apple.mpegurl,application/x-mpegURL,*/*'
  request['Referer'] = 'https://www.tiktok.com/'
  request['Range'] = 'bytes=0-4095'
  
  response = http.request(request)
  sample = response.body[0, 4096]
  status_valid = [200, 206].include?(response.code.to_i)
  content_valid = !sample.nil? && !sample.empty?
  m3u8_valid = !url.downcase.include?('.m3u8') || sample.include?('#EXTM3U')
  status_valid && content_valid && m3u8_valid
rescue StandardError
  false
end

def restriction_text(*texts)
  combined = texts.join(' ').downcase
  markers = [
    "restricted", "age-restricted", "altersbeschränkt", "mature content",
    "login erforderlich", "stream became restricted",
  ]
  markers.any? { |marker| combined.include?(marker) }
end

def dependency_text(*texts)
  combined = texts.join(' ').downcase
  markers = [
    "cannot find module", "not installed", "command not found",
    "no such file", "executable doesn't exist",
  ]
  markers.any? { |marker| combined.include?(marker) }
end

def offline_text(*texts)
  combined = texts.join(' ').downcase
  markers = [
    "not currently live", "is not live", "user is offline", '"islive":false',
  ]
  markers.any? { |marker| combined.include?(marker) }
end

def resolved_quality_from_url(url)
  QUALITY_ORDER.each do |key|
    return key if url.include?("_#{key}.")
  end
  return "uhd_60" if url.include?("_uhd.") || url.include?("_full_hd")
  "unknown"
end

def qualities_from_streams(streams)
  return [] unless streams.is_a?(Array)
  
  merged = {}
  seen = Set.new
  
  streams.each do |stream|
    next unless stream.is_a?(Hash)
    
    url = stream['url']
    next unless url.is_a?(String) && !url.empty?
    
    base = url.split('?', 2).first
    next if seen.include?(base)
    
    seen.add(base)
    key = stream['resolvedQuality'] || resolved_quality_from_url(url)
    container = stream['container'] || (url.include?('.m3u8') ? 'hls' : 'flv')
    
    entry = merged[key] ||= {
      'key' => key,
      'label' => QUALITY_LABELS[key] || key,
      'height' => 0,
      'hls' => nil,
      'flv' => nil,
      'source' => 'playwright',
    }
    
    if ['hls', 'flv'].include?(container) && entry[container].nil?
      entry[container] = url
    end
  end
  
  order = QUALITY_ORDER.each_with_index.to_h
  
  merged.values.sort_by do |entry|
    key = entry['key']
    if key == 'ao'
      [2, 0, key]
    elsif order.key?(key)
      [0, order[key], '']
    else
      [1, 0, key]
    end
  end
end

def merge_qualities(primary, secondary)
  by_key = {}
  ordered_keys = []
  
  (Array(primary) + Array(secondary)).each do |entry|
    next unless entry.is_a?(Hash) && entry['key']
    
    key = entry['key']
    if !by_key.key?(key)
      by_key[key] = entry.dup
      ordered_keys << key
    else
      ['hls', 'flv'].each do |container|
        if by_key[key][container].nil? && entry[container]
          by_key[key][container] = entry[container]
        end
      end
    end
  end
  
  ordered_keys.map { |key| by_key[key] }
end

def record_identity(data)
  return false if TT_LIVE.nil? || !data.is_a?(Hash)
  
  identity = data['identity']
  return false unless identity.is_a?(Hash)
  
  sec_uid = identity['secUid']
  unique_id = identity['uniqueId']
  return false unless sec_uid && unique_id
  
  begin
    store = TT_LIVE::IdentityStore.new(TT_LIVE.resolve_workspace)
    recorded, _ = store.update_from_scrape({
      'sec_uid' => sec_uid,
      'unique_id' => unique_id,
      'nickname' => identity['nickname'],
      'user_id' => identity['userId'],
    })
    !!recorded
  rescue StandardError => exc
    $stderr.puts "# identity record failed: #{exc}"
    false
  end
rescue StandardError
  false
end

def enrich_live_result(result)
  return if TT_LIVE.nil? || result.info
  
  data = result.source_data || {}
  identity = data.is_a?(Hash) ? data['identity'] : nil
  room_id = (identity.is_a?(Hash) ? identity['roomId'] : nil)&.to_s&.strip
  return if !room_id || room_id == '0'
  
  result.room_id = room_id
  
  begin
    room_info = TT_LIVE.fetch_room_info(room_id)
    return unless room_info
    
    info = TT_LIVE.summarize_room_info(room_info)
    result.info = info if info
    
    api_qualities = TT_LIVE.extract_all_qualities(room_info)
    if api_qualities
      result.qualities = merge_qualities(api_qualities, result.qualities || [])
    end
    
    owner = room_info['owner']
    if owner.is_a?(Hash)
      TT_LIVE::IdentityStore.new(TT_LIVE.resolve_workspace).update_from_owner(owner)
    end
  rescue StandardError => exc
    $stderr.puts "# room-info supplement failed: #{exc}"
  end
end

def python_first(operation, handle, timeout)
  command = ['bash', MONITOR.to_s, operation, handle]
  command += ['--verbose', '--json'] if operation == 'url'
  
  code, stdout, stderr = run_bounded(command, timeout)
  data = json_object(stdout, stderr)
  url = find_url(stdout, data)
  
  source = 'python_api'
  match = stderr.match(/# source:\s*([A-Za-z0-9_-]+)/)
  if match
    source = "python_#{match[1].gsub('-', '_')}"
  elsif data.is_a?(Hash) && data['source'].is_a?(String)
    source = "python_#{data['source'].gsub('-', '_')}"
  end
  
  if operation == 'url' && code == 0 && url
    info = data.is_a?(Hash) ? data['info'] : nil
    qualities = data.is_a?(Hash) ? data['qualities'] : nil
    room_id = data.is_a?(Hash) ? data['room_id'] : nil
    
    return Result.new(
      'live', source, 0, url,
      info.is_a?(Hash) && info ? info : nil,
      qualities.is_a?(Array) && qualities ? qualities : nil,
      room_id ? room_id.to_s : nil
    )
  end
  
  if operation == 'check' && data
    live = data['live']
    if live == true && code == 0
      return Result.new('live', 'python_webcast', 0)
    elsif live == false && code == EXIT_OFFLINE
      return Result.new('offline', 'python_webcast', EXIT_OFFLINE)
    end
  end
  
  if code == EXIT_OFFLINE
    return Result.new('offline', source, EXIT_OFFLINE)
  end
  
  status = dependency_text(stdout, stderr) ? 'dependency_missing' : 'technical_error'
  Result.new(status, source, EXIT_TECHNICAL)
end

def direct_media_fallback(handle, timeout)
  candidates = [
    [
      'direct_streamlink',
      [
        'streamlink', '--stream-url',
        "https://www.tiktok.com/@#{handle}/live",
        '720p,best,480p,360p,worst',
      ],
    ],
    [
      'direct_yt_dlp',
      [
        'yt-dlp', '-g', '-f', 'best[height<=720]/best',
        "https://www.tiktok.com/@#{handle}/live",
      ],
    ],
  ]
  
  available = false
  candidates.each do |method, command|
    code, stdout, stderr = run_bounded(command, [timeout, 45].min)
    if code.nil? && dependency_text(stderr)
      next
    end
    
    available = true
    url = find_url(stdout, json_object(stdout, stderr))
    if code == 0 && url && stream_url_is_playable(url, timeout)
      return Result.new('live', method, 0, url)
    end
  end
  
  Result.new(
    available ? 'technical_error' : 'dependency_missing',
    'direct_media_fallbacks',
    EXIT_TECHNICAL,
  )
end

def node_fallback(operation, handle, quality, timeout)
  if operation == 'check'
    candidates = [
      ['playwright_enhanced', PW_ENHANCED + '/tiktok-check-profile.js', [handle]],
      ['playwright_basic', PW_BASIC + '/tiktok-check-profile.js', [handle]],
    ]
  else
    candidates = [
      ['playwright_streamlink_ytdlp', PW_ENHANCED + '/tiktok-get-stream.js', [handle, quality, '--json']],
      ['playwright_network_basic', PW_BASIC + '/tiktok-get-stream.js', [handle, '--json']],
    ]
  end
  
  statuses = []
  candidates.each do |method, script, extra|
    code, stdout, stderr = run_bounded(['node', script.to_s, *extra], timeout)
    data = json_object(stdout, stderr)
    url = find_url(stdout, data)
    
    if restriction_text(stdout, stderr, data ? JSON.generate(data, encoding: Encoding::UTF_8) : '')
      return Result.new('restricted', method, EXIT_OFFLINE, nil, nil, nil, nil, data)
    end
    
    if code == 0 && operation == 'url' && url
      if stream_url_is_playable(url, timeout)
        qualities = data ? qualities_from_streams(data['streams']) : []
        return Result.new(
          'live', method, 0, url,
          nil, qualities.empty? ? nil : qualities,
          nil, data
        )
      end
      statuses << 'technical_error'
      next
    end
    
    if data && data['live'] == false || data&.dig('isLive') == false
      record_identity(data)
      statuses << 'offline'
      next
    end
    
    if code == 0 && operation == 'check' && data
      live = data['live'] || data['isLive']
      if live == true
        return Result.new('live', method, 0, nil, nil, nil, nil, data)
      end
    end
    
    if offline_text(stdout, stderr, data ? JSON.generate(data, encoding: Encoding::UTF_8) : '')
      statuses << 'offline'
      next
    end
    
    statuses << (dependency_text(stdout, stderr) ? 'dependency_missing' : 'technical_error')
  end
  
  if !statuses.empty? && statuses.all? { |s| s == 'offline' }
    return Result.new('offline', 'all_node_fallbacks', EXIT_OFFLINE)
  end
  
  if !statuses.empty? && statuses.all? { |s| s == 'dependency_missing' }
    return Result.new('dependency_missing', 'all_node_fallbacks', EXIT_TECHNICAL)
  end
  
  Result.new('technical_error', 'all_available_methods', EXIT_TECHNICAL)
end

def identity_sync(handle, timeout)
  code, _stdout, _stderr = run_bounded(['bash', MONITOR.to_s, 'check', handle], timeout)
  [0, EXIT_OFFLINE].include?(code)
rescue StandardError
  false
end

def dispatch(args)
  slot = acquire_dispatch_slot
  if slot.nil?
    final = Result.new('overloaded', 'concurrency_preflight', EXIT_OVERLOADED)
  else
    begin
      first = python_first(args.operation, args.handle, args.timeout)
      if args.operation == 'url' && first.status == 'live' && first.url
        final = first
      else
        direct = nil
        if args.operation == 'url' && first.status == 'offline'
          direct = direct_media_fallback(args.handle, args.timeout)
        end
        
        fallback = direct&.status == 'live' ? direct : node_fallback(args.operation, args.handle, args.quality, args.timeout)
        
        if first.status == 'offline' && fallback.status == 'offline'
          sleep(OFFLINE_RECHECK_DELAY_SECONDS)
          recheck = python_first(args.operation, args.handle, args.timeout)
          
          if recheck.status == 'live'
            fallback = recheck
          elsif recheck.status != 'offline'
            fallback = Result.new('technical_error', 'offline_recheck_inconclusive', EXIT_TECHNICAL)
          elsif args.operation == 'url'
            direct_recheck = direct_media_fallback(args.handle, args.timeout)
            fallback = direct_recheck if direct_recheck.status == 'live'
          end
        end
        
        if fallback.status == 'offline' && first.status != 'offline'
          final = Result.new('technical_error', 'source_disagreement', EXIT_TECHNICAL)
        elsif ['live', 'offline', 'restricted'].include?(fallback.status)
          final = fallback
          if !fallback.method.start_with?('python_')
            recorded = record_identity(fallback.source_data)
            if !recorded
              recorded = identity_sync(args.handle, [args.timeout, 20].min)
            end
            
            if !recorded
              $stderr.puts "# identity not recorded for @#{args.handle}: no embedded identity and python check failed"
            end
            
            if fallback.status == 'live'
              enrich_live_result(fallback)
            end
          end
        elsif first.status == 'live'
          final = first
        else
          final = fallback
        end
      end
    ensure
      slot.flock(File::LOCK_UN)
      slot.close
    end
  end
  
  payload = payload_for(final)
  if args.json || args.operation == 'check' || final.status == 'overloaded'
    puts JSON.generate(payload, encoding: Encoding::UTF_8)
  elsif final.url
    puts final.url
  end
  
  if args.json && ['offline', 'restricted'].include?(final.status)
    0
  else
    final.exit_code
  end
end

def parser
  require 'optparse'
  
  options = {}
  OptionParser.new do |opts|
    opts.banner = "Usage: #{$0} [options] operation handle"
    
    opts.on('--json', 'Output JSON format') do
      options[:json] = true
    end
    
    opts.on('--quality QUALITY', 
            %w[ld sd hd hd_60 uhd_60 origin auto 360p 540p 720p 720p60 1080p60 original],
            'Quality preference (default: hd)') do |q|
      options[:quality] = q
    end
    
    opts.on('--timeout TIMEOUT', Integer, 'Timeout in seconds (1-120, default: 45)') do |t|
      options[:timeout] = t
    end
    
    opts.on('-h', '--help', 'Show this message') do
      puts opts
      exit
    end
  end
  
  options[:quality] ||= 'hd'
  options[:timeout] ||= 45
  
  ARGV.options = options
  ARGV
end

if __FILE__ == $0
  args = parser
  operation = args.shift
  handle = args.shift
  
  unless %w[check url].include?(operation)
    $stderr.puts "Invalid operation: #{operation}"
    exit EXIT_USAGE
  end
  
  begin
    normalized_handle = normalize_handle(handle)
  rescue ArgumentError => e
    $stderr.puts e.message
    exit EXIT_USAGE
  end
  
  args_struct = Struct.new(:operation, :handle, :json, :quality, :timeout).new(
    operation, normalized_handle, 
    ARGV.options[:json], ARGV.options[:quality], ARGV.options[:timeout]
  )
  
  exit dispatch(args_struct)
end
