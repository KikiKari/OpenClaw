#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "087c26af260a9c4ebd3d50e5b1557d863f7ecf2f94f76dbb5a9018ce3cf724d7", "source_sha256": "6f37af17fe377136e402f0aac2f480c9111ea1ae62877a98194b7e77c1f4a3e1", "target_language": "ruby"}
# gateway_transport.py — portiert nach ruby
# Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/gateway_transport.py
# Erzeugt: 2026-11-30 durch ABSTRACTIONS_MANAGER.py

# frozen_string_literal: true

# Gateway-authenticated transport with manager-owned attempt records.
#
# An attempt is saved before submission. If its outcome is uncertain, subsequent
# calls only query the same node and attempt; they do not submit it again.

require 'json'
require 'logger'
require 'net/http'
require 'pathname'
require 'securerandom'
require 'uri'

require_relative 'model_phases'

class TransportUnresolved < RuntimeError
end

FAILURE_REASONS = Set.new([
  'provider_billing', 'provider_authentication', 'provider_permission',
  'provider_rate_limit', 'provider_invalid_request', 'provider_model_unavailable', 'provider_server_error',
  'provider_timeout', 'provider_transport', 'provider_invalid_response', 'provider_http_error',
  'provider_response_too_large', 'provider_invalid_json', 'provider_missing_fields',
  'provider_incomplete_finish', 'provider_empty_content', 'provider_usage_limit',
  'worker_failed', 'worker_input_or_system', 'worker_invalid_job', 'worker_node_mismatch',
  'worker_credential_missing', 'worker_invalid_settings', 'worker_response_too_large', 'worker_exit_nonzero',
  'worker_unavailable', 'worker_job_already_admitted', 'worker_capacity', 'node_process_restarted',
  'worker_invalid_response', 'source_correction_unsupported', 'source_correction_source_hash_mismatch',
  'source_correction_corrected_hash_mismatch', 'source_correction_rejected'
]).freeze

def failure_reason(status)
  reason = status.is_a?(Hash) ? status['reason'] : nil
  return reason if reason.is_a?(String) && FAILURE_REASONS.include?(reason)

  'unspecified'
end

def safe_diagnostics(status)
  raw = status.is_a?(Hash) ? status['diagnostics'] : nil
  raw = [] unless raw.is_a?(Array)
  result = []

  raw.first(48).each do |item|
    next unless item.is_a?(Hash)

    model = item['model']
    provider = item['provider']
    reason = item['reason']

    next unless model.is_a?(String) && model.match?(/\A[A-Za-z0-9_.:\/-]{1,160}\z/) &&
                %w[openai openrouter ollama docker].include?(provider) &&
                FAILURE_REASONS.include?(reason)

    detail = { 'model' => model, 'provider' => provider, 'reason' => reason }
    code = item['http_status']
    detail['http_status'] = code if code.is_a?(Integer) && (100..599).cover?(code)
    result << detail
  end

  result
end

def log_diagnostics(node, status)
  return unless %w[node1 node2 node3 node4 node5 node6].include?(node)

  safe_diagnostics(status).each do |item|
    logger = Logger.new($stderr)
    logger.progname = 'abstractions'
    logger.warn("provider_detail node=#{node} model=#{item['model']} provider=#{item['provider']} reason=#{item['reason']} http=#{item.fetch('http_status', 0)}")
  end
end

def gateway_token
  # Use the local Gateway credential without changing its configuration.
  token = ENV['OPENCLAW_GATEWAY_TOKEN']&.strip
  return token if token && !token.empty?

  path_env = ENV['OPENCLAW_CONFIG_PATH']
  path = path_env ? Pathname.new(path_env) : Pathname.new(Dir.home).join('.openclaw', 'openclaw.json')

  begin
    config = JSON.parse(path.read)
    token = config.dig('gateway', 'auth', 'token')
  rescue StandardError
    return ''
  end

  return '' unless token.is_a?(String) && !token.start_with?('${')

  token.strip
end

class GatewayTransport
  def initialize(state, save, url, token, timeout: 3900, interval: 3, opener: nil, clock: nil, sleep: nil)
    @parsed = URI.parse(url)
    raise ArgumentError, 'invalid Gateway URL' unless %w[http https].include?(@parsed.scheme) && @parsed.host

    if @parsed.scheme == 'http' && !%w[127.0.0.1 localhost ::1].include?(@parsed.host)
      raise ArgumentError, 'unencrypted Gateway must use loopback'
    end

    raise ArgumentError, 'Gateway token and positive timeouts required' if token.strip.empty? || timeout <= 0 || interval <= 0

    @state = state
    @save = save
    @url = url
    @token = token.strip
    @timeout = timeout
    @interval = interval
    @opener = opener || method(:default_opener)
    @clock = clock || -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) }
    @sleep = sleep || ->(duration) { Kernel.sleep(duration) }
  end

  def call(job)
    raise ArgumentError, 'missing source identity' unless job['source_sha256'] && job['target_language'] && job['selected_device_id']

    key = "#{job['source_sha256']}:#{job['target_language']}"
    entries = @state['auftraege'] ||= {}
    entry = entries[key]

    # A terminal worker failure may advance to a *different* explicit
    # model phase after release. Unknown/in-flight attempts never do.
    next_phase = can_retry_failed(entry, job['model_phase'])
    if entry.is_a?(Hash) && (entry['status'] == 'rejected' || next_phase)
      _release(entry['job'], entry)
      raise TransportUnresolved, 'previous attempt release is unresolved' unless entry['released']

      previous = entry
      original = job.merge('attempt_id' => SecureRandom.uuid)
      entry = {
        'job' => original,
        'status' => 'submitted',
        'previous_attempts' => (previous['previous_attempts'] || []) + [{
          'job_id' => previous['job']['job_id'],
          'attempt_id' => previous['job']['attempt_id'],
          'selected_node' => previous['job']['selected_node'],
          'status' => previous['status'],
          'model_phase' => previous['job']['model_phase'],
          'validation_error' => previous['validation_error']
        }]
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

    return entry['response'] if entry['response']

    raise TransportUnresolved, 'attempt requires reconciliation' if entry['status'] == 'failed'

    status = nil
    if fresh
      begin
        status = _request(original['selected_node'], { 'operation' => 'execute', 'job' => original }, original['selected_device_id'])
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

      %w[job_id attempt_id selected_node target_language].each do |k|
        raise TransportUnresolved, 'status identity mismatch' if status[k] != original[k]
      end

      state = status['status']
      if state == 'completed'
        response = status['response']
        unless response.is_a?(Hash) && response['status'] == 'ok' &&
               %w[job_id selected_node target_language].all? { |k| response[k] == original[k] } &&
               response['code'].is_a?(String) && !response['code'].strip.empty?
          raise TransportUnresolved, 'invalid translation result'
        end

        entry['response'] = response
        entry['status'] = 'completed'
        @save.call(@state)
        log_diagnostics(original['selected_node'], response)
        _release(original, entry)
        return response
      elsif %w[failed unknown].include?(state)
        entry['status'] = state
        entry['failure_reason'] = failure_reason(status)
        entry['diagnostics'] = safe_diagnostics(status)
        entry['failed_at'] = Time.now.to_f if state == 'failed'
        @save.call(@state)
        log_diagnostics(original['selected_node'], status)
        _release(original, entry) if state == 'failed'
        raise TransportUnresolved, "worker_#{state}:#{entry['failure_reason']}"
      elsif state != 'running' || @clock.call >= deadline
        raise TransportUnresolved, 'attempt is unresolved'
      end

      @sleep.call(@interval)
      status = nil
    end
  end

  def available
    result = _request('node1', { 'operation' => 'availability' })
    raise TransportUnresolved, 'invalid node availability' unless result.is_a?(Hash)

    result
  end

  def release_pending
    (@state['auftraege'] || {}).each_value do |entry|
      if entry.is_a?(Hash) && %w[completed rejected failed].include?(entry['status']) && entry['job'].is_a?(Hash)
        _release(entry['job'], entry)
      end
    end
  end

  def reject(job, reason)
    # Record a completed response rejected by validation, before retrying it.
    key = "#{job['source_sha256']}:#{job['target_language']}"
    entry = @state.dig('auftraege', key)
    return unless entry.is_a?(Hash) && entry['status'] == 'completed'

    raise TransportUnresolved, 'rejected attempt identity mismatch' if entry.dig('job', 'attempt_id') != job['attempt_id']

    entry['status'] = 'rejected'
    entry['validation_error'] = reason.to_s[0, 500]
    @save.call(@state)
  end

  private

  def _request(node, request, device_id = nil)
    payload = {
      'node' => node,
      'device_id' => device_id,
      'request' => request
    }.to_json.force_encoding('UTF-8')

    uri = URI(@url)
    http = Net::HTTP.new(uri.host, uri.port)
    http.use_ssl = uri.scheme == 'https'
    http.open_timeout = 150 if node == 'node4'
    http.open_timeout = 40

    post = Net::HTTP::Post.new(uri.path)
    post.body = payload
    post['Authorization'] = "Bearer #{@token}"
    post['Content-Type'] = 'application/json'

    response = http.request(post)
    raw = response.body

    raise ArgumentError, 'response too large' if raw.bytesize > 4_000_000

    data = JSON.parse(raw)
    raise ArgumentError, 'invalid gateway response' unless data.is_a?(Hash) && data.key?('result')
    raise ArgumentError, 'gateway device identity mismatch' if device_id && data['device_id'] != device_id

    data['result']
  rescue StandardError => e
    raise TransportUnresolved, 'Gateway request failed' do
      e
    end
  end

  def _release(original, entry)
    return if entry['released']

    result = _request(
      original['selected_node'],
      {
        'operation' => 'release',
        'job_id' => original['job_id'],
        'attempt_id' => original['attempt_id']
      },
      original['selected_device_id']
    )

    if result.is_a?(Hash) && result['status'] == 'released' &&
       %w[job_id attempt_id selected_node target_language].all? { |key| result[key] == original[key] }
      entry['released'] = true
      @save.call(@state)
    end
  rescue TransportUnresolved
    # Retry cleanup later; the result is durable in manager state.
  end

  def default_opener(request, timeout:)
    uri = URI(request.uri)
    http = Net::HTTP.new(uri.host, uri.port)
    http.use_ssl = uri.scheme == 'https'
    http.open_timeout = timeout
    http.read_timeout = timeout

    http.request(request)
  end
end
