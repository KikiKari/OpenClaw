#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "24573841b025b66c9dca57eaffb43c8beeb7d4b03a8c973f63add27368926292", "source_sha256": "dee073b71ed62ff77e8afb8d91e3d2effd830203f22544571f4242b1d3f226ff", "target_language": "ruby"}
# gateway_transport.py — portiert nach ruby
# Quelle: python, workspace@local:skills/script-abstractions-manager/scripts/gateway_transport.py
# Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

# frozen_string_literal: true

require 'json'
require 'uri'
require 'net/http'
require 'time'
require 'securerandom'
require 'digest'
require 'logger'

# Gateway-authenticated transport with manager-owned attempt records.
#
# An attempt is saved before submission. If its outcome is uncertain, subsequent
# calls only query the same node and attempt; they do not submit it again.

class TransportUnresolved < RuntimeError
end

FAILURE_REASONS = %w[
  provider_billing provider_authentication provider_permission
  provider_rate_limit provider_invalid_request provider_model_unavailable provider_server_error
  provider_timeout provider_transport provider_invalid_response provider_http_error
  provider_response_too_large provider_invalid_json provider_missing_fields
  provider_incomplete_finish provider_empty_content provider_usage_limit
  worker_failed worker_input_or_system worker_invalid_job worker_node_mismatch
  worker_credential_missing worker_invalid_settings worker_response_too_large worker_exit_nonzero
  worker_unavailable worker_job_already_admitted worker_capacity node_process_restarted
  worker_invalid_response source_correction_unsupported source_correction_source_hash_mismatch
  source_correction_corrected_hash_mismatch source_correction_rejected
].freeze

def failure_reason(status)
  reason = if status.is_a?(Hash) then status['reason'] else nil end
  reason.is_a?(String) && FAILURE_REASONS.include?(reason) ? reason : 'unspecified'
end

def safe_diagnostics(status)
  raw = if status.is_a?(Hash) then status['diagnostics'] || [] else [] end
  return [] unless raw.is_a?(Array)
  result = []
  raw.first(48).each do |item|
    next unless item.is_a?(Hash)
    model = item['model']
    provider = item['provider']
    reason = item['reason']
    next unless model.is_a?(String) && model.match?(/\A[A-Za-z0-9_.:\/-]{1,160}\z/)
    next unless ['openai', 'openrouter', 'ollama', 'docker'].include?(provider)
    next unless FAILURE_REASONS.include?(reason)
    detail = { 'model' => model, 'provider' => provider, 'reason' => reason }
    code = item['http_status']
    if code.is_a?(Integer) && (100..599).include?(code)
      detail['http_status'] = code
    end
    error_code = item['error_code']
    if error_code.is_a?(Integer) && (-2_147_483_648..2_147_483_647).include?(error_code)
      detail['error_code'] = error_code
    elsif error_code.is_a?(String) && error_code.match?(/\A[A-Za-z0-9_][A-Za-z0-9_:.-]{0,127}\z/) &&
          !error_code.match?(/^(sk[-_]|gh[pousr]_|github_pat_|tvly-|fc-|xox[baprs]-)/i)
      detail['error_code'] = error_code
    end
    error_type = item['error_type']
    if error_type.is_a?(String) && error_type.match?(/\A[A-Za-z0-9_][A-Za-z0-9_:.-]{0,127}\z/) &&
       !error_type.match?(/^(sk[-_]|gh[pousr]_|github_pat_|tvly-|fc-|xox[baprs]-)/i)
      detail['error_type'] = error_type
    end
    result << detail
  end
  result
end

def log_diagnostics(node, status)
  return unless %w[node1 node2 node3 node4 node5 node6].include?(node)
  safe_diagnostics(status).each do |item|
    logger = Logger('abstractions')
    logger.warn("provider_detail node=%s model=%s provider=%s reason=%s http=%s code=%s error_type=%s code_kind=%s",
                node, item['model'], item['provider'], item['reason'],
                item.fetch('http_status', 0), item.fetch('error_code', 'unknown'),
                item.fetch('error_type', 'unknown'),
                item['error_code'].is_a?(Integer) ? 'integer' : 'string')
  end
end

def gateway_token
  token = ENV['OPENCLAW_GATEWAY_TOKEN']&.strip || ''
  return token unless token.empty?
  path = ENV['OPENCLAW_CONFIG_PATH'] ? Pathname.new(ENV['OPENCLAW_CONFIG_PATH']) : Pathname.new(File.expand_path('~/.openclaw/openclaw.json'))
  begin
    config = JSON.parse(path.read_text(encoding: 'UTF-8'))
    token = config.dig('gateway', 'auth', 'token')
  rescue StandardError
    return ''
  end
  token.is_a?(String) && !token.start_with?('${') ? token.strip : ''
end

class GatewayTransport
  def initialize(state, save, url, token, timeout: 3900, interval: 3,
                 opener: nil, clock: nil, sleep: nil)
    parsed = URI(url)
    unless %w[http https].include?(parsed.scheme) && parsed.hostname
      raise ArgumentError, 'invalid Gateway URL'
    end
    if parsed.scheme == 'http' && !%w[127.0.0.1 localhost ::1].include?(parsed.hostname)
      raise ArgumentError, 'unencrypted Gateway must use loopback'
    end
    unless token.strip && timeout > 0 && interval > 0
      raise ArgumentError, 'Gateway token and positive timeouts required'
    end
    @state = state
    @save = save
    @url = url
    @token = token.strip
    @timeout = timeout
    @interval = interval
    @opener = opener || ->(req, timeout) { Net::HTTP.start(req.uri.host, req.uri.port, use_ssl: req.uri.scheme == 'https') { |http| http.request(req) } }
    @clock = clock || -> { Time.now.to_f }
    @sleep = sleep || ->(t) { sleep(t) }
  end

  def _request(node, request, device_id = nil)
    payload = JSON.generate({ 'node' => node, 'device_id' => device_id, 'request' => request }, ensure_ascii: false).encode('UTF-8')
    uri = URI(@url)
    req = Net::HTTP::Post.new(uri.path)
    req['Authorization'] = "Bearer #{@token}"
    req['Content-Type'] = 'application/json'
    req.body = payload
    begin
      response = @opener.call(req, node == 'node4' ? 150 : 40)
      raw = response.read_body(4_000_001)
      if raw.bytesize > 4_000_000
        raise 'response too large'
      end
      data = JSON.parse(raw)
      unless data.is_a?(Hash) && data.key?('result')
        raise 'invalid gateway response'
      end
      if device_id && data['device_id'] != device_id
        raise 'gateway device identity mismatch'
      end
      data['result']
    rescue StandardError => e
      raise TransportUnresolved, 'Gateway request failed', e.backtrace
    end
  end

  def available
    result = _request('node1', { 'operation' => 'availability' })
    unless result.is_a?(Hash)
      raise TransportUnresolved, 'invalid node availability'
    end
    result
  end

  def _release(original, entry)
    return if entry['released']
    begin
      result = _request(original['selected_node'],
                        { 'operation' => 'release',
                          'job_id' => original['job_id'],
                          'attempt_id' => original['attempt_id'] },
                        original['selected_device_id'])
    rescue TransportUnresolved
      return # Retry cleanup later; the result is durable in manager state.
    end
    if result.is_a?(Hash) && result['status'] == 'released' &&
       result.values_at('job_id', 'attempt_id', 'selected_node', 'target_language') ==
         original.values_at('job_id', 'attempt_id', 'selected_node', 'target_language')
      entry['released'] = true
      @save.call(@state)
    end
  end

  def reconcile_node(node, device, budget = 8)
    candidates = []
    @state['auftraege']&.each do |key, entry|
      next unless entry.is_a?(Hash) && !entry['released']
      job = entry['job'] || {}
      next unless job['selected_node'] == node &&
                  job['selected_device_id'] == device &&
                  %w[submitted unknown completed failed rejected].include?(entry['status'])
      candidates << [key, entry, job]
    end
    candidates.reverse!
    cursor = @cursor || {}
    @cursor = cursor
    old = candidates[4..-1] || []
    start = (cursor[node] || 0) % [1, old.length].max
    cursor[node] = start + [1, budget - 4].max
    busy = 0
    (candidates.first(4) + old[start..-1] + old[0...start]).first(budget).each do |key, entry, job|
      required = %w[source_sha256 target_language attempt_id job_id selected_node]
      next unless required.all? { |k| job[k] }
      next unless key == "#{job['source_sha256']}:#{job['target_language']}"
      src = job['original_source_text'] || job['source_text']
      next unless src.is_a?(String) && Digest::SHA256.hexdigest(src.encode('UTF-8')) == job['source_sha256']
      begin
        status = _request(node, { 'operation' => 'status',
                                  'job_id' => job['job_id'],
                                  'attempt_id' => job['attempt_id'] },
                          device)
      rescue TransportUnresolved
        return 4
      end
      next unless status.is_a?(Hash) &&
                  status.values_at(*required[1..-1]) == job.values_at(*required[1..-1])
      state = status['status']
      if state == 'running'
        busy += 1
        next
      end
      if state == 'released'
        if %w[completed failed unknown rejected].include?(entry['status'])
          entry['released'] = true
          @save.call(@state)
        end
        next
      end
      if state == 'unknown' && status['reason'] != 'node_process_restarted'
        busy += 1
        next
      end
      next unless %w[completed failed unknown].include?(state)
      if %w[submitted unknown].include?(entry['status'])
        begin
          _consume_terminal(job, entry, status)
        rescue TransportUnresolved
          next unless entry['status'] == state
        end
        if state == 'unknown'
          entry['reconciliation'] = { 'worker_status' => 'unknown',
                                      'reason' => 'node_process_restarted',
                                      'observed_at' => Time.now.to_f }
          @save.call(@state)
        end
      end
      if entry['status'] == state || (state == 'completed' && entry['status'] == 'rejected')
        _release(job, entry)
      end
    end
    busy
  end

  def release_pending
    @state['auftraege']&.values.each do |entry|
      next unless entry.is_a?(Hash) &&
                  %w[completed rejected failed].include?(entry['status']) &&
                  entry['job'].is_a?(Hash)
      _release(entry['job'], entry)
    end
  end

  def reject(job, reason)
    key = "#{job['source_sha256']}:#{job['target_language']}"
    entry = @state['auftraege']&.dig(key)
    unless entry.is_a?(Hash) && entry['status'] == 'completed'
      return
    end
    unless entry['job']&.dig('attempt_id') == job['attempt_id']
      raise TransportUnresolved, 'rejected attempt identity mismatch'
    end
    entry['status'] = 'rejected'
    entry['validation_error'] = reason.to_s.first(500)
    @save.call(@state)
  end

  def call(job)
    unless job['source_sha256'] && job['target_language'] && job['selected_device_id']
      raise ArgumentError, 'missing source identity'
    end
    key = "#{job['source_sha256']}:#{job['target_language']}"
    entries = @state.setdefault('auftraege', {})
    entry = entries[key]
    # A terminal worker failure may advance to a *different* explicit
    # model phase after release. Unknown/in-flight attempts never do.
    next_phase = can_retry_failed(entry, job['model_phase'])
    authorized_missing = entry.is_a?(Hash) && entry['status'] == 'retry_authorized_missing'
    if entry.is_a?(Hash) && (entry['status'] == 'rejected' || next_phase || authorized_missing)
      unless authorized_missing
        _release(entry['job'], entry)
        raise TransportUnresolved, 'previous attempt release is unresolved' unless entry['released']
      end
      previous = entry
      original = job.dup
      original['attempt_id'] = SecureRandom.uuid
      entry = {
        'job' => original,
        'status' => 'submitted',
        'previous_attempts' => (previous['previous_attempts'] || []) + [{
          'job_id' => previous['job']['job_id'],
          'attempt_id' => previous['job']['attempt_id'],
          'selected_node' => previous['job']['selected_node'],
          'status' => previous['status'],
          'model_phase' => previous['job']['model_phase'],
          'validation_error' => previous['validation_error'],
          'reconciliation' => previous['reconciliation']
        }]
      }
      entries[key] = entry
      @save.call(@state)
      fresh = true
    else
      fresh = entry.nil?
    end
    if entry.nil?
      original = job.dup
      original['attempt_id'] = SecureRandom.uuid
      entry = { 'job' => original, 'status' => 'submitted' }
      entries[key] = entry
      @save.call(@state)
    end
    original = entry['job']
    job.update(original)
    if entry['released'] && entry['status'] == 'unknown'
      raise TransportUnresolved, 'attempt requires reconciliation'
    end
    if entry['response']
      _release(original, entry)
      return entry['response']
    end
    if entry['status'] == 'failed'
      raise TransportUnresolved, 'attempt requires reconciliation'
    end
    status = nil
    if fresh
      begin
        status = _request(original['selected_node'],
                          { 'operation' => 'execute', 'job' => original },
                          original['selected_device_id'])
      rescue TransportUnresolved
        # The request may have been accepted. Query, never resend.
      end
    end
    deadline = @clock.call + @timeout
    loop do
      if status.nil?
        status = _request(original['selected_node'],
                          { 'operation' => 'status',
                            'job_id' => original['job_id'],
                            'attempt_id' => original['attempt_id'] },
                          original['selected_device_id'])
      end
      unless status.is_a?(Hash)
        raise TransportUnresolved, 'attempt is not known by the node'
      end
      unless status.values_at('job_id', 'attempt_id', 'selected_node', 'target_language') ==
             original.values_at('job_id', 'attempt_id', 'selected_node', 'target_language')
        raise TransportUnresolved, 'status identity mismatch'
      end
      state = status['status']
      if %w[completed failed unknown].include?(state)
        return _consume_terminal(original, entry, status)
      end
      if state != 'running' || @clock.call >= deadline
        raise TransportUnresolved, 'attempt is unresolved'
      end
      @sleep.call(@interval)
      status = nil
    end
  end

  def _consume_terminal(original, entry, status)
    state = status['status']
    if state == 'completed'
      response = status['response']
      unless response.is_a?(Hash) && response['status'] == 'ok' &&
             response.values_at('job_id', 'selected_node', 'target_language') ==
               original.values_at('job_id', 'selected_node', 'target_language') &&
             response['code'].is_a?(String) && response['code'].strip
        raise TransportUnresolved, 'invalid translation result'
      end
      entry['response'] = response
      entry['status'] = 'completed'
      @save.call(@state)
      log_diagnostics(original['selected_node'], response)
      _release(original, entry)
      return response
    end
    if %w[failed unknown].include?(state)
      entry['status'] = state
      entry['failure_reason'] = failure_reason(status)
      entry['diagnostics'] = safe_diagnostics(status)
      entry['failed_at'] = Time.now.to_f if state == 'failed'
      @save.call(@state)
      log_diagnostics(original['selected_node'], status)
      _release(original, entry) if state == 'failed'
      raise TransportUnresolved, "worker_#{state}:#{entry['failure_reason']}"
    end
  end
end
