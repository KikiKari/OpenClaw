#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "2359c1efcdff349b89a0d3db72ba0d364d5368002fb8c32ae54b39b0fd8a11ef", "source_sha256": "52d6d1d4069d14384532b4ca2506e00e112ec0ca541ea1bfc373d6236bb45acf", "target_language": "ruby"}
# gateway_transport.py — portiert nach ruby
# Quelle: python, workspace@local:skills/script-abstractions-manager/scripts/gateway_transport.py
# Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

# frozen_string_literal: true

require 'json'
require 'logger'
require 'net/http'
require 'pathname'
require 'securerandom'
require 'stringio'
require 'time'
require 'uri'
require_relative 'model_phases'

class TransportUnresolved < RuntimeError
end

FAILURE_REASONS = %w[
  provider_billing provider_authentication provider_permission provider_rate_limit
  provider_invalid_request provider_model_unavailable provider_server_error provider_timeout
  provider_transport provider_invalid_response provider_http_error provider_response_too_large
  provider_invalid_json provider_missing_fields provider_incomplete_finish provider_empty_content
  provider_usage_limit worker_failed worker_input_or_system worker_invalid_job worker_node_mismatch
  worker_credential_missing worker_invalid_settings worker_response_too_large worker_exit_nonzero
  worker_unavailable worker_job_already_admitted worker_capacity node_process_restarted
  worker_invalid_response source_correction_unsupported source_correction_source_hash_mismatch
  source_correction_corrected_hash_mismatch source_correction_rejected
].to_set.freeze

def failure_reason(status)
  reason = status.is_a?(Hash) ? status['reason'] : nil
  reason.is_a?(String) && FAILURE_REASONS.include?(reason) ? reason : 'unspecified'
end

def safe_diagnostics(status)
  raw = status.is_a?(Hash) ? status.fetch('diagnostics', []) : []
  return [] unless raw.is_a?(Array)

  raw.first(48).filter_map do |item|
    next unless item.is_a?(Hash)

    model = item['model']
    provider = item['provider']
    reason = item['reason']
    next unless model.is_a?(String) && /\A[A-Za-z0-9_.:\/-]{1,160}\z/.match?(model)
    next unless %w[openai openrouter ollama docker].include?(provider)
    next unless FAILURE_REASONS.include?(reason)

    detail = { 'model' => model, 'provider' => provider, 'reason' => reason }

    code = item['http_status']
    detail['http_status'] = code if code.is_a?(Integer) && code.between?(100, 599)

    error_code = item['error_code']
    if error_code.is_a?(Integer) && error_code.between?(-2_147_483_648, 2_147_483_647)
      detail['error_code'] = error_code
    elsif error_code.is_a?(String) &&
          /\A[A-Za-z0-9_][A-Za-z0-9_:.-]{0,127}\z/.match?(error_code) &&
          !/\A(?:sk[-_]|gh[pousr]_|github_pat_|tvly-|fc-|xox[baprs]-)/i.match?(error_code)
      detail['error_code'] = error_code
    end

    error_type = item['error_type']
    if error_type.is_a?(String) &&
       /\A[A-Za-z0-9_][A-Za-z0-9_:.-]{0,127}\z/.match?(error_type) &&
       !/\A(?:sk[-_]|gh[pousr]_|github_pat_|tvly-|fc-|xox[baprs]-)/i.match?(error_type)
      detail['error_type'] = error_type
    end

    detail
  end
end

def log_diagnostics(node, status)
  return unless %w[node1 node2 node3 node4 node5 node6].include?(node)

  logger = Logger.new($stderr)
  safe_diagnostics(status).each do |item|
    code = item.fetch('error_code', 'unknown')
    logger.warn(
      format(
        'provider_detail node=%s model=%s provider=%s reason=%s http=%s code=%s error_type=%s code_kind=%s',
        node,
        item['model'],
        item['provider'],
        item['reason'],
        item.fetch('http_status', 0),
        code,
        item.fetch('error_type', 'unknown'),
        code.is_a?(Integer) ? 'integer' : 'string'
      )
    )
  end
end

def gateway_token
  token = ENV.fetch('OPENCLAW_GATEWAY_TOKEN', '').strip
  return token unless token.empty?

  config_path = ENV['OPENCLAW_CONFIG_PATH']
  path = config_path && !config_path.empty? ? Pathname.new(config_path) : Pathname.new(Dir.home).join('.openclaw/openclaw.json')

  begin
    config = JSON.parse(path.read(encoding: 'UTF-8'))
    token = config.dig('gateway', 'auth', 'token')
  rescue SystemCallError, IOError, JSON::ParserError, TypeError, NoMethodError
    return ''
  end

  token.is_a?(String) && !token.start_with?('${') ? token.strip : ''
end

GatewayRequest = Struct.new(:url, :data, :headers, keyword_init: true)

class GatewayTransport
  def initialize(state, save, url, token, timeout: 3900, interval: 3, opener: nil,
                 clock: nil, sleep: nil)
    parsed = URI.parse(url)
    unless %w[http https].include?(parsed.scheme) && parsed.hostname
      raise ArgumentError, 'invalid Gateway URL'
    end
    if parsed.scheme == 'http' && !%w[127.0.0.1 localhost ::1].include?(parsed.hostname)
      raise ArgumentError, 'unencrypted Gateway must use loopback'
    end
    if token.strip.empty? || timeout <= 0 || interval <= 0
      raise ArgumentError, 'Gateway token and positive timeouts required'
    end

    @state = state
    @save = save
    @url = url
    @token = token.strip
    @timeout = timeout
    @interval = interval
    @opener = opener || method(:http_open)
    @clock = clock || -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) }
    @sleep = sleep || ->(duration) { Kernel.sleep(duration) }
  end

  def _request(node, request, device_id = nil)
    payload = JSON.generate(
      'node' => node,
      'device_id' => device_id,
      'request' => request
    )
    req = GatewayRequest.new(
      url: @url,
      data: payload.encode(Encoding::UTF_8),
      headers: {
        'Authorization' => "Bearer #{@token}",
        'Content-Type' => 'application/json'
      }
    )

    begin
      result = @opener.call(req, node == 'node4' ? 150 : 40)
      raw = result.respond_to?(:read) ? result.read(4_000_001) : result.to_s.byteslice(0, 4_000_001)
      raise ArgumentError, 'response too large' if raw.bytesize > 4_000_000

      data = JSON.parse(raw)
      raise ArgumentError, 'invalid gateway response' unless data.is_a?(Hash) && data.key?('result')
      if !device_id.nil? && data['device_id'] != device_id
        raise ArgumentError, 'gateway device identity mismatch'
      end

      data['result']
    rescue SystemCallError, IOError, URI::Error, JSON::ParserError, ArgumentError, TypeError
      raise TransportUnresolved, 'Gateway request failed'
    end
  end

  def available
    result = _request('node1', { 'operation' => 'availability' })
    raise TransportUnresolved, 'invalid node availability' unless result.is_a?(Hash)

    result
  end

  def _release(original, entry)
    return if entry['released']

    begin
      result = _request(
        original['selected_node'],
        {
          'operation' => 'release',
          'job_id' => original['job_id'],
          'attempt_id' => original['attempt_id']
        },
        original['selected_device_id']
      )
    rescue TransportUnresolved
      return # Retry cleanup later; the result is durable in manager state.
    end

    if result.is_a?(Hash) && result['status'] == 'released' &&
       %w[job_id attempt_id selected_node target_language].all? { |key| result[key] == original[key] }
      entry['released'] = true
      @save.call(@state)
    end
  end

  def reconcile_node(node, device, budget = 8)
    require 'digest'

    candidates = []
    (@state.fetch('auftraege', {}) || {}).each do |key, entry|
      next unless entry.is_a?(Hash) && !entry['released']

      job = entry['job'] || {}
      if job['selected_node'] == node && job['selected_device_id'] == device &&
         %w[submitted unknown completed failed rejected].include?(entry['status'])
        candidates << [key, entry, job]
      end
    end

    # Prefer current work, rotate older attempts without blocking dispatch.
    candidates.reverse!
    # A retry reuses an existing dictionary key. Its insertion order can be years old.
    current = (@state['modellzyklus'] || {})['start']
    unless current.nil?
      candidates = candidates.each_with_index.sort_by { |row, _index| [row[0][2]['model_cycle'] != current ? 1 : 0, row[1]] }.map(&:first)
    end

    @cursor ||= {}
    old = candidates.drop(4)
    start = @cursor.fetch(node, 0) % [1, old.length].max
    @cursor[node] = start + [1, budget - 4].max
    busy = 0
    selected = (candidates.first(4) + old.drop(start) + old.first(start)).first(budget)

    selected.each do |key, entry, job|
      required = %w[source_sha256 target_language attempt_id job_id selected_node]
      next unless required.all? { |field| job[field] }
      next unless key == "#{job['source_sha256']}:#{job['target_language']}"

      src = job['original_source_text'] || job['source_text']
      next unless src.is_a?(String) && Digest::SHA256.hexdigest(src) == job['source_sha256']

      begin
        status = _request(
          node,
          { 'operation' => 'status', 'job_id' => job['job_id'], 'attempt_id' => job['attempt_id'] },
          device
        )
      rescue TransportUnresolved
        return 4
      end

      next unless status.is_a?(Hash) && required.drop(1).all? { |field| status[field] == job[field] }

      worker_state = status['status']
      if worker_state == 'running'
        busy += 1
        next
      end
      if worker_state == 'released'
        if %w[completed failed unknown rejected].include?(entry['status'])
          entry['released'] = true
          @save.call(@state)
        end
        next
      end
      if worker_state == 'unknown' && status['reason'] != 'node_process_restarted'
        busy += 1
        next
      end
      next unless %w[completed failed unknown].include?(worker_state)

      if %w[submitted unknown].include?(entry['status'])
        begin
          _consume_terminal(job, entry, status)
        rescue TransportUnresolved
          next unless entry['status'] != worker_state
        end
        if worker_state == 'unknown'
          entry['reconciliation'] = {
            'worker_status' => 'unknown',
            'reason' => 'node_process_restarted',
            'observed_at' => Time.now.to_f
          }
          @save.call(@state)
        end
      end

      if entry['status'] == worker_state || (worker_state == 'completed' && entry['status'] == 'rejected')
        _release(job, entry)
      end
    end

    busy
  end

  def release_pending
    (@state.fetch('auftraege', {}) || {}).each_value do |entry|
      if entry.is_a?(Hash) && %w[completed rejected failed].include?(entry['status']) && entry['job'].is_a?(Hash)
        _release(entry['job'], entry)
      end
    end
  end

  def reject(job, reason)
    # Record a completed response rejected by validation, before retrying it.
    key = "#{job['source_sha256']}:#{job['target_language']}"
    entry = (@state.fetch('auftraege', {}) || {})[key]
    return unless entry.is_a?(Hash) && entry['status'] == 'completed'
    unless (entry['job'] || {})['attempt_id'] == job['attempt_id']
      raise TransportUnresolved, 'rejected attempt identity mismatch'
    end

    entry['status'] = 'rejected'
    entry['validation_error'] = reason.to_s[0, 500]
    @save.call(@state)
  end

  def call(job)
    unless job['source_sha256'] && job['target_language'] && job['selected_device_id']
      raise ArgumentError, 'missing source identity'
    end

    key = "#{job['source_sha256']}:#{job['target_language']}"
    entries = (@state['auftraege'] ||= {})
    entry = entries[key]

    # A terminal worker failure may advance to a different explicit
    # model phase after release. Unknown/in-flight attempts never do.
    next_phase = can_retry_failed(entry, job['model_phase'])
    authorized_missing = entry.is_a?(Hash) && entry['status'] == 'retry_authorized_missing'

    if entry.is_a?(Hash) && (entry['status'] == 'rejected' || next_phase || authorized_missing)
      unless authorized_missing
        _release(entry['job'], entry)
        raise TransportUnresolved, 'previous attempt release is unresolved' unless entry['released']
      end

      previous = entry
      original = job.merge('attempt_id' => SecureRandom.uuid)
      entry = {
        'job' => original,
        'status' => 'submitted',
        'previous_attempts' => (previous['previous_attempts'] || []) + [
          {
            'job_id' => (previous['job'] || {})['job_id'],
            'attempt_id' => (previous['job'] || {})['attempt_id'],
            'selected_node' => (previous['job'] || {})['selected_node'],
            'status' => previous['status'],
            'model_phase' => (previous['job'] || {})['model_phase'],
            'validation_error' => previous['validation_error'],
            'reconciliation' => previous['reconciliation']
          }
        ]
      }
      entries[key] = entry
      @save.call(@state)
      fresh = true
    else
      fresh = entry.nil?
    end

    if entry.nil?
      original = job.merge('attempt_id' => SecureRandom.uuid)
      entry = { 'job' => original, 'status' => 'submitted' }
      entries[key] = entry
      # If this write fails there must be no remote submission.
      @save.call(@state)
    end

    original = entry['job']
    # The dispatcher verifies the job object after transport returns.
    job.update(original)
    if entry['released'] && entry['status'] == 'unknown'
      raise TransportUnresolved, 'attempt requires reconciliation'
    end
    unless entry['response'].nil?
      _release(original, entry)
      return entry['response']
    end
    if entry['status'] == 'failed'
      raise TransportUnresolved, 'attempt requires reconciliation'
    end

    status = nil
    if fresh
      begin
        status = _request(
          original['selected_node'],
          { 'operation' => 'execute', 'job' => original },
          original['selected_device_id']
        )
      rescue TransportUnresolved
        # The request may have been accepted. Query, never resend.
      end
    end

    deadline = @clock.call + @timeout
    loop do
      if status.nil?
        status = _request(
          original['selected_node'],
          {
            'operation' => 'status',
            'job_id' => original['job_id'],
            'attempt_id' => original['attempt_id']
          },
          original['selected_device_id']
        )
      end

      raise TransportUnresolved, 'attempt is not known by the node' unless status.is_a?(Hash)
      unless %w[job_id attempt_id selected_node target_language].all? { |field| status[field] == original[field] }
        raise TransportUnresolved, 'status identity mismatch'
      end

      worker_state = status['status']
      return _consume_terminal(original, entry, status) if %w[completed failed unknown].include?(worker_state)
      unless worker_state == 'running' && @clock.call < deadline
        raise TransportUnresolved, 'attempt is unresolved'
      end

      @sleep.call(@interval)
      status = nil
    end
  end

  def _consume_terminal(original, entry, status)
    worker_state = status.fetch('status')

    if worker_state == 'completed'
      response = status['response']
      unless response.is_a?(Hash) && response['status'] == 'ok' &&
             %w[job_id selected_node target_language].all? { |field| response[field] == original[field] } &&
             response['code'].is_a?(String) && !response['code'].strip.empty?
        raise TransportUnresolved, 'invalid translation result'
      end

      entry['response'] = response
      entry['status'] = 'completed'
      @save.call(@state)
      log_diagnostics(original['selected_node'], response)
      _release(original, entry)
      return response
    end

    if %w[failed unknown].include?(worker_state)
      entry['status'] = worker_state
      entry['failure_reason'] = failure_reason(status)
      entry['diagnostics'] = safe_diagnostics(status)
      entry['failed_at'] = Time.now.to_f if worker_state == 'failed'
      @save.call(@state)
      log_diagnostics(original['selected_node'], status)
      _release(original, entry) if worker_state == 'failed'
      raise TransportUnresolved, "worker_#{worker_state}:#{entry['failure_reason']}"
    end
  end

  private

  def http_open(request, timeout)
    uri = URI.parse(request.url)
    http_request = Net::HTTP::Post.new(uri.request_uri)
    request.headers.each { |name, value| http_request[name] = value }
    http_request.body = request.data

    response = Net::HTTP.start(
      uri.hostname,
      uri.port,
      use_ssl: uri.scheme == 'https',
      open_timeout: timeout,
      read_timeout: timeout
    ) do |http|
      http.request(http_request)
    end

    raise IOError, "HTTP request failed with status #{response.code}" unless response.is_a?(Net::HTTPSuccess)

    StringIO.new(response.body.to_s)
  end
end
