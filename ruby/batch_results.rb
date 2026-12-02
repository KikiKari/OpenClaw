#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "cf600f4f2b2f9727cff0f3259c58cdf21acdd3191d0aad47f785dd8dc8299af3", "source_sha256": "f33feebe4dabe04351b324235b781146d07d5be8d440981249c7bee83dc6d768", "target_language": "ruby"}
# batch_results.py — portiert nach ruby
# Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_results.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# Versioned, run-bound result envelopes for the Projects runner.

require 'digest'
require 'json'

# Assuming validate_jobs is available from github_actions_inbox
# If not, you'll need to implement or require it separately
# require_relative 'github_actions_inbox'

def _canonical(value)
  JSON.generate(value, { :sort_keys => true, :space => '', :separator => '', :array_separator => '' }).force_encoding('UTF-8')
end

def build(manifest, records)
  # Serialize terminal results; incomplete batches must stay pending.
  validate_jobs(manifest['jobs'], manifest['count'])
  raise ArgumentError, 'batch result count mismatch' unless records.length == manifest['jobs'].length
  
  outputs = []
  manifest['jobs'].zip(records) do |request, record|
    unless record.is_a?(Hash) && %w[completed failed].include?(record['status'])
      raise ArgumentError, 'batch has unresolved jobs'
    end
    
    unless record['released'] == true
      raise ArgumentError, 'batch has unconfirmed releases'
    end
    
    job = record['job'] || {}
    %w[job_id source_sha256 source_language target_language].each do |key|
      if job[key] != request[key]
        raise ArgumentError, 'result does not match request'
      end
    end
    
    entry = {
      'job_id' => request['job_id'],
      'source_sha256' => request['source_sha256'],
      'target_language' => request['target_language'],
      'status' => record['status']
    }
    
    if record['status'] == 'completed'
      result = record['result'] || {}
      code = result['code']
      
      if result['status'] != 'ok' || !code.is_a?(String) || code.strip.empty? ||
         %w[job_id target_language selected_node].any? { |key| result[key] != job[key] }
        raise ArgumentError, 'invalid node result'
      end
      
      entry.update({
        'code' => code,
        'code_sha256' => Digest::SHA256.hexdigest(code),
        'selected_node' => job['selected_node'],
        'attempt_id' => job['attempt_id']
      })
    end
    
    outputs.push(entry)
  end
  
  value = {
    'version' => 1,
    'run_id' => manifest['run_id'],
    'run_attempt' => manifest['run_attempt'],
    'workflow_sha' => manifest['workflow_sha'],
    'results' => outputs
  }
  
  _canonical(value)
end

def verify(data, manifest)
  # Check run, job identity and content hashes before runner validation.
  unless data.is_a?(String) && data.bytesize <= 100 * 1024 * 1024
    raise ArgumentError, 'invalid result envelope size'
  end
  
  validate_jobs(manifest['jobs'], manifest['count'])
  
  begin
    value = JSON.parse(data)
  rescue JSON::ParserError
    raise ArgumentError, 'invalid result envelope'
  end
  
  unless value.is_a?(Hash) && value.keys.sort == %w[version run_id run_attempt workflow_sha results].sort
    raise ArgumentError, 'invalid result envelope'
  end
  
  if value['version'] != 1 || %w[run_id run_attempt workflow_sha].any? { |key| value[key] != manifest[key] }
    raise ArgumentError, 'result run mismatch'
  end
  
  results = value['results']
  unless results.is_a?(Array) && results.length == manifest['jobs'].length
    raise ArgumentError, 'result count mismatch'
  end
  
  manifest['jobs'].zip(results) do |expected, actual|
    unless actual.is_a?(Hash) && %w[job_id source_sha256 target_language].all? { |key| actual[key] == expected[key] }
      raise ArgumentError, 'result identity mismatch'
    end
    
    case actual['status']
    when 'failed'
      unless actual.keys.sort == %w[job_id source_sha256 target_language status].sort
        raise ArgumentError, 'invalid failed result'
      end
    when 'completed'
      required_keys = %w[job_id source_sha256 target_language status code code_sha256 selected_node attempt_id]
      unless actual.keys.sort == required_keys.sort
        raise ArgumentError, 'invalid completed result'
      end
      
      code = actual['code']
      if !code.is_a?(String) || code.strip.empty? ||
         Digest::SHA256.hexdigest(code) != actual['code_sha256'] ||
         !actual['selected_node'].is_a?(String) || actual['selected_node'].empty? ||
         !actual['attempt_id'].is_a?(String) || actual['attempt_id'].empty?
        raise ArgumentError, 'invalid result content'
      end
    else
      raise ArgumentError, 'nonterminal result'
    end
  end
  
  value
end
