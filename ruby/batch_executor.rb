#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "565a281cce17919d13ad539c6bd725ea9334b14938eb6fe854c4165809ff5a24", "source_sha256": "e586d4db5d99e8557c494f921bc7b731de30fced80a0edf945027fc98bc1cea0", "target_language": "ruby"}
# batch_executor.py — portiert nach ruby
# Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_executor.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# Execute and resume one persisted translation attempt over the Gateway.

require 'digest'
require_relative 'batch_state'
require_relative 'dependabot_monitor'
require_relative 'github_actions_inbox'

LANGUAGES = GithubActionsInbox::LANGUAGES

def release_terminal(run_id, run_attempt, record, transport)
  # Release only after saving the outcome; retry cleanup without resubmitting.
  return record if !%w[completed failed].include?(record['status']) || record['released']

  job = record['job']
  begin
    response = transport._request(job['selected_node'], {
      'operation' => 'release',
      'job_id' => job['job_id'],
      'attempt_id' => job['attempt_id']
    }, job['selected_device_id'])
  rescue StandardError
    return record
  end

  if response.is_a?(Hash) && response['status'] == 'released' &&
     %w[job_id attempt_id selected_node target_language].all? { |key| response[key] == job[key] }

    BatchState.record_release(run_id, run_attempt, job['job_id'], job['attempt_id'])
    return BatchState.get_job(run_id, run_attempt, job['job_id'])
  end

  record
end

def execute_or_resume(run_id, run_attempt, job, transport)
  # Submit once; after an uncertain result query the same node and attempt.
  #
  # A caller must first fetch the commit-pinned source, apply secret/content and
  # CSS checks, and choose a connected node with the required storage reserve.
  # The result is stored on the gateway; publishing it remains the caller's job.

  required = %w[
    job_id attempt_id selected_node selected_device_id
    target_language source_text source_sha256
  ]

  unless job.is_a?(Hash) && required.all? { |k| job.key?(k) && job[k].is_a?(String) && !job[k].empty? }
    raise ArgumentError, 'incomplete translation job'
  end

  unless LANGUAGES.include?(job['target_language'])
    raise ArgumentError, 'unsupported target language'
  end

  if job['source_contract_version'] == 2
    require_relative 'source_contract'
    SourceContract.verify(job)
  elsif Digest::SHA256.hexdigest(job['source_text']) != job['source_sha256']
    raise ArgumentError, 'source hash mismatch'
  end

  BatchState.register_job(run_id, run_attempt, job)
  claimed = BatchState.claim_job(run_id, run_attempt, job['job_id'])
  current = BatchState.get_job(run_id, run_attempt, job['job_id'])

  if %w[completed failed].include?(current['status'])
    return release_terminal(run_id, run_attempt, current, transport)
  end

  original = current['job']
  operation = if claimed
               { 'operation' => 'execute', 'job' => original }
             else
               {
                 'operation' => 'status',
                 'job_id' => original['job_id'],
                 'attempt_id' => original['attempt_id']
               }
             end

  begin
    response = transport._request(original['selected_node'], operation, original['selected_device_id'])
  rescue StandardError
    # The execute request may already have reached the node. Never resend.
    unless current['status'] == 'unknown'
      BatchState.record_outcome(run_id, run_attempt, job['job_id'], original['attempt_id'], 'unknown')
    end
    return BatchState.get_job(run_id, run_attempt, job['job_id'])
  end

  unless response.is_a?(Hash) &&
         %w[job_id attempt_id selected_node target_language].all? { |k| response[k] == original[k] }

    unless current['status'] == 'unknown'
      BatchState.record_outcome(run_id, run_attempt, job['job_id'], original['attempt_id'], 'unknown')
    end
    return BatchState.get_job(run_id, run_attempt, job['job_id'])
  end

  if %w[completed failed].include?(response['status']) &&
     !(response['reason'].to_s.start_with?('source_correction_'))

    contract = response['diagnostic_contract']
    if contract != 'provider-errors-v2'
      state = if contract.is_a?(String) && !contract.empty?
                'worker_installed_diagnostics_mismatch'
              else
                'worker_loaded_diagnostics_unverified'
              end

      begin
        DependabotMonitor.health('gateway_worker_diagnostics', "#{run_id}/#{run_attempt}/#{job['job_id']}", state)
      rescue StandardError
        nil
      end
    end
  end

  if response['status'] == 'completed'
    BatchState.record_outcome(
      run_id,
      run_attempt,
      job['job_id'],
      original['attempt_id'],
      'completed',
      response['response']
    )
  elsif %w[failed unknown].include?(response['status'])
    allowed = %w[
      provider_multiple_failures provider_billing provider_authentication provider_permission provider_rate_limit
      provider_invalid_request provider_model_unavailable provider_server_error
      provider_timeout provider_transport provider_invalid_response provider_http_error
      provider_response_too_large provider_invalid_json provider_missing_fields provider_incomplete_finish provider_empty_content
      worker_failed worker_input_or_system worker_invalid_response worker_spawn_error
      worker_response_too_large worker_exit_nonzero worker_invalid_job worker_node_mismatch
      worker_credential_missing worker_invalid_settings provider_usage_limit
      worker_installed_diagnostics_mismatch worker_loaded_diagnostics_unverified
      source_correction_unsupported source_correction_source_hash_mismatch
      source_correction_corrected_hash_mismatch source_correction_rejected
    ].to_set

    reason = allowed.include?(response['reason']) ? response['reason'] : 'worker_unclassified'
    DependabotMonitor.health('gateway_worker', "#{run_id}/#{run_attempt}/#{job['job_id']}", reason)
    BatchState.record_outcome(run_id, run_attempt, job['job_id'], original['attempt_id'], response['status'])
  end

  current = BatchState.get_job(run_id, run_attempt, job['job_id'])
  release_terminal(run_id, run_attempt, current, transport)
end
