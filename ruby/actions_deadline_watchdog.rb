#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "bc6c1569ad3fb20f1e6e067258323cc864acb71d39d241fe57eae3c999feb155", "source_sha256": "e843cb0fb721d8a2de8f646cc456a47b5220d369db6dfe06d65785cb0eb2f1a2", "target_language": "ruby"}
# actions_deadline_watchdog.py — portiert nach ruby
# Quelle: python, OpenClaw@gateway1:work/abstractions-observer/actions_deadline_watchdog.py
# Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

# frozen_string_literal: true

require 'json'
require 'logger'
require 'net/http'
require 'time'
require 'uri'

BASE = 'https://api.github.com/repos/KikiKari/Projects/actions'
WORKFLOW = 'abstraktionen.yml'
MAX_AGE_SECONDS = 5 * 60 * 60
ACTIVE = %w[queued in_progress waiting pending].freeze
LOG = Logger.new($stdout)
LOG.level = Logger::INFO

def request_json(url, token, method: 'GET')
  uri = URI(url)
  http = Net::HTTP.new(uri.host, uri.port)
  http.use_ssl = true
  http.open_timeout = 20
  http.read_timeout = 20

  request_class = Object.const_get("Net::HTTP::#{method.capitalize}")
  request = request_class.new(uri.request_uri)
  request['Authorization'] = "Bearer #{token}"
  request['Accept'] = 'application/vnd.github+json'
  request['User-Agent'] = 'openclaw-actions-deadline-watchdog'
  request.body = '' if method == 'POST'

  response = http.request(request)
  data = response.body

  raise ValueError, 'response_too_large' if data.length > 2_000_000

  data.empty? ? {} : JSON.parse(data)
rescue JSON::ParserError
  {}
end

def poll(token, now: nil, request: method(:request_json))
  raise 'github_credential_missing' if token.nil? || token.empty?

  now ||= Time.now.utc
  seen = Set.new
  outcomes = []

  require 'set'

  ACTIVE.each do |status|
    (1..100).each do |page|
      url = "#{BASE}/workflows/#{WORKFLOW}/runs?status=#{status}&per_page=100&page=#{page}"
      data = request.call(url, token)
      runs = data.is_a?(Hash) ? data['workflow_runs'] : nil
      raise 'invalid_github_response' unless runs.is_a?(Array)

      runs.each do |run|
        rid = run['id']
        created = run['created_at']
        next unless rid.is_a?(Integer) && created.is_a?(String) && !seen.include?(rid)

        seen.add(rid)

        begin
          started = Time.iso8601(created)
        rescue ArgumentError
          next
        end

        next if started.utc? == false

        age = (now - started).to_f
        if age < MAX_AGE_SECONDS
          if %w[queued waiting pending].include?(status) && age >= 3600
            outcomes << [rid, 'workflow_queue_wait_long']
          end

          if status == 'in_progress'
            begin
              (1..100).each do |job_page|
                job_url = "#{BASE}/runs/#{rid}/jobs?per_page=100&page=#{job_page}"
                response = request.call(job_url, token)
                jobs = response.is_a?(Hash) ? response['jobs'] : nil
                raise 'invalid_github_response' unless jobs.is_a?(Array)

                jobs.each do |job|
                  (job['steps'] || []).each do |step|
                    next unless step['status'] == 'in_progress' && step['started_at']

                    begin
                      when_time = Time.iso8601(step['started_at'])
                    rescue ArgumentError
                      next
                    end

                    next if when_time.utc? == false
                    next if (now - when_time).to_f < 1800

                    case step['name']
                    when 'Gateway-Auftrag vorbereiten'
                      outcomes << [rid, 'workflow_source_preparation_slow']
                    when 'Ergebnis empfangen und pruefen'
                      outcomes << [rid, 'workflow_gateway_result_wait_long']
                    end
                  end
                end

                break if jobs.length < 100
              end
            rescue StandardError
              outcomes << [rid, 'watchdog_job_inspection_unavailable']
            end
          end
          next
        end

        begin
          cancel_url = "#{BASE}/runs/#{rid}/cancel"
          request.call(cancel_url, token, method: 'POST')
          cancel_status = status == 'in_progress' ? 'workflow_run_age_exceeded' : 'workflow_queue_delay_exceeded'
          outcomes << [rid, cancel_status]
        rescue Net::HTTPServerException => e
          if e.response.code == '409'
            outcomes << [rid, 'already_terminal']
          else
            outcomes << [rid, 'cancel_failed']
          end
        rescue StandardError
          outcomes << [rid, 'cancel_failed']
        end
      end

      break if runs.length < 100
    end
  end

  outcomes
end

def main
  LOG.level = Logger::INFO

  token = ENV['GITHUB_TOKEN'] || ENV['GH_TOKEN'] || ENV['GH_ACCESS_TOKEN'] || ''

  begin
    require_relative 'dependabot_monitor'
    poll(token).each do |rid, status|
      LOG.warn("run=#{rid} status=#{status}")
      DependabotMonitor.health('actions_watchdog', rid.to_s, status)
    end

    require_relative 'actions_batch_wakeup'
    LOG.info("batch_wakeup=#{ActionsBatchWakeup.wake(token)}")

    DependabotMonitor.health('actions_watchdog', 'global', 'ok')
  rescue StandardError => exc
    reason = exc.message
    state =
      if reason == 'github_credential_missing' || (exc.is_a?(Net::HTTPServerException) && [401, 403].include?(exc.response.code.to_i))
        'watchdog_github_auth_unavailable'
      elsif reason == 'invalid_github_response'
        'watchdog_github_response_invalid'
      elsif reason == 'pagination_limit'
        'watchdog_pagination_incomplete'
      else
        'watchdog_unavailable'
      end

    LOG.error("watchdog_failed state=#{state} type=#{exc.class.name}")
    begin
      DependabotMonitor.health('actions_watchdog', 'global', state)
    rescue StandardError
      LOG.error('watchdog_health_unavailable')
    end
    return 1
  end

  0
end

exit(main) if __FILE__ == $0
