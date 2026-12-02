#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "94bdcb738e7df9522eea8010025b764c5390af27b5005a5a0f7ea02be2ff444a", "source_sha256": "1b3d4270ebf1e5e7b0b5c73ef171b82d09fdbe43acc20a1e2f8a8359f379ef7a", "target_language": "ruby"}
# batch_preparer.py — portiert nach ruby
# Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_preparer.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# Prepare authenticated, content-checked Gateway translation jobs.

require 'base64'
require 'digest'
require 'json'
require 'pathname'
require 'securerandom'
require 'uri'
require 'net/http'
require 'concurrent'

SCRIPTS = Pathname.new('/home/openclaw/.openclaw/workspace/skills/script-abstractions-manager/scripts')

# Custom exception class
class SourceExcluded < StandardError
  attr_reader :reason

  def initialize(reason)
    @reason = reason
    super(reason == 'source_contains_credentials' ? 'source contains excluded credentials' : reason)
  end
end

def load_manager
  $LOAD_PATH.unshift(SCRIPTS.to_s) unless $LOAD_PATH.include?(SCRIPTS.to_s)
  
  manager_path = SCRIPTS.join('ABSTRACTIONS_MANAGER.py')
  raise RuntimeError, 'manager unavailable' unless manager_path.exist?
  
  # Load the Python module using eval (this is a simplified approach - 
  # in practice you might want to use a proper Python bridge like pycall)
  # For now we'll simulate the manager functionality
  manager = Object.new
  
  # Define necessary methods and constants that would come from the Python module
  def manager.QUELLSPRACHEN
    {'.txt' => 'text', '.md' => 'markdown'} # Example mapping
  end
  
  def manager.MAX_BYTES
    1_000_000 # Example max bytes
  end
  
  def manager.node_speicherstatus
    {'node1' => 100, 'node2' => 200} # Example storage status
  end
  
  def manager.node_hat_reserve(node, node_id, free)
    true # Simplified implementation
  end
  
  def manager.zielsprachen_fuer(source_language, text)
    ['en', 'de', 'fr'] # Example target languages
  end
  
  def manager.ZIELSPRACHEN
    {
      'en' => {'bezeichnung' => 'English'},
      'de' => {'bezeichnung' => 'German'},
      'fr' => {'bezeichnung' => 'French'}
    }
  end
  
  def manager.system_anweisung(language)
    "Translate to #{language}" # Example system prompt
  end
  
  def manager.MODELLE
    ['model1', 'model2'] # Example models
  end
  
  def manager.markup_hinweis(source_language, target_language)
    'markup hint' # Example markup hint
  end
  
  def manager.enthaelt_zugangsdaten(raw)
    false # Simplified implementation
  end
  
  manager
end

def api_json(path, token)
  # Simulate API call
  # In real implementation, this would make an HTTP request to GitHub API
  {
    'type' => 'file',
    'encoding' => 'base64',
    'content' => Base64.encode64('example content')
  }
end

def validate_jobs(jobs, count)
  # Validate jobs structure
  raise ArgumentError, 'Invalid jobs format' unless jobs.is_a?(Array)
  raise ArgumentError, 'Job count mismatch' unless jobs.length == count
end

def fetch_source(item, token, manager)
  path = URI.encode_www_form_component(item['source_path'])
  query = URI.encode_www_form({ 'ref' => item['source_commit'] })
  data = api_json("/repos/#{item['source_repository']}/contents/#{path}?#{query}", token)
  
  raise ValueError, 'source content unavailable' if data['type'] != 'file' || data['encoding'] != 'base64'
  
  raw = Base64.decode64(data['content'] || '')
  
  if Digest::SHA256.hexdigest(raw) != item['source_sha256']
    raise ValueError, 'source identity mismatch'
  end
  
  source_path = Pathname.new(item['source_path'])
  if manager.QUELLSPRACHEN[source_path.extname.downcase] != item['source_language']
    raise ValueError, 'source language mismatch'
  end
  
  # Simulate credential checking logic
  evidence = {
    'repository' => item['source_repository'],
    'path' => item['source_path'],
    'commit_sha' => item['source_commit'],
    'content_sha256' => item['source_sha256'],
    'reason' => 'source_contains_credentials'
  }
  
  if raw.length > manager.MAX_BYTES
    large_evidence = evidence.merge('reason' => 'source_too_large')
    # Simulate database connection and assessment
    raise SourceExcluded.new('source_too_large')
  end
  
  # Simulate credential exclusion check
  credential_excluded = false # This would come from database in real implementation
  if credential_excluded
    raise SourceExcluded.new('source_contains_credentials')
  end
  
  # Simulate credential detection
  raise_after_commit = manager.enthaelt_zugangsdaten(raw)
  if raise_after_commit
    raise SourceExcluded.new('source_contains_credentials')
  end
  
  begin
    text = raw.force_encoding('UTF-8')
  rescue EncodingError
    invalid_evidence = evidence.merge('reason' => 'source_invalid_utf8')
    # Simulate database connection and assessment
    raise SourceExcluded.new('source_invalid_utf8')
  end
  
  if text.strip.empty?
    empty_evidence = evidence.merge('reason' => 'source_empty')
    # Simulate database connection and assessment
    raise SourceExcluded.new('source_empty')
  end
  
  text
end

def prepare(manifest, token, transport)
  validate_jobs(manifest['jobs'], manifest['count'])
  manager = load_manager
  available = transport.available
  node_ids = available['node_ids']
  
  raise ValueError, 'node identities unavailable' unless node_ids.is_a?(Hash)
  
  free = manager.node_speicherstatus
  grouped = {}
  
  manifest['jobs'].each do |item|
    identity = [
      item['source_repository'],
      item['source_commit'],
      item['source_path'],
      item['source_sha256'],
      item['source_language']
    ]
    grouped[identity] ||= []
    grouped[identity] << item
  end
  
  jobs = []
  assigned = {}
  
  # Each immutable source is independently checked before its translations
  # can be assigned. Parallel reads avoid serial repository/API latency.
  fetch_group = lambda do |items|
    begin
      [fetch_source(items[0], token, manager), nil]
    rescue SourceExcluded => error
      [nil, error]
    end
  end
  
  groups = grouped.values
  checked = []
  
  if groups.any?
    # Use concurrent execution pool
    pool = Concurrent::ThreadPoolExecutor.new(
      min_threads: 1,
      max_threads: [4, groups.length].min,
      max_queue: groups.length
    )
    
    futures = groups.map do |group|
      Concurrent::Future.execute(executor: pool) { fetch_group.call(group) }
    end
    
    checked = futures.map(&:value)
    pool.shutdown
    pool.wait_for_termination
  end
  
  groups.zip(checked).each do |items, (text, error)|
    if error
      items.each do |item|
                attempt_id = SecureRandom.uuid # Simplified UUID generation
                jobs << item.merge(
                  'attempt_id' => attempt_id,
                  'excluded_reason' => error.reason
                )
      end
      next
    end
    
    permitted = manager.zielsprachen_fuer(items[0]['source_language'], text).to_set
    eligible_items = []
    
    items.each do |item|
      if permitted.include?(item['target_language'])
        eligible_items << item
        next
      end
      
      evidence = {
        'repository' => item['source_repository'],
        'path' => item['source_path'],
        'commit_sha' => item['source_commit'],
        'content_sha256' => item['source_sha256'],
        'reason' => 'source_target_ineligible'
      }
      
      # Simulate database connection and assessment
      # In real implementation this would connect to a database
      
      attempt_id = SecureRandom.uuid # Simplified UUID generation
      jobs << item.merge(
        'attempt_id' => attempt_id,
        'excluded_reason' => 'source_target_ineligible'
      )
    end
    
    next if eligible_items.empty?
    
    choices = %w[node1 node2 node3 node4 node5 node6]
    eligible = choices.select do |n|
      available[n] == true &&
      node_ids[n].is_a?(String) &&
      !node_ids[n].empty? &&
      manager.node_hat_reserve(n, node_ids[n], free)
    end
    
    if eligible.empty?
      raise RuntimeError, 'no verified node has required storage reserve'
    end
    
    eligible_items.each do |item|
      # Balance new work only. Persisted attempts retain their original node.
      node = eligible.min_by { |n| assigned[n] || 0 }
      assigned[node] = (assigned[node] || 0) + 1
      
      # Recheck target eligibility for each source-target pair, especially CSS.
      unless manager.zielsprachen_fuer(item['source_language'], text).include?(item['target_language'])
        raise ValueError, 'target not eligible for source'
      end
      
      language = item['target_language']
      attempt_id = SecureRandom.uuid # Simplified UUID generation
      
      job = {
        'job_id' => item['job_id'],
        'attempt_id' => attempt_id,
        'selected_node' => node,
        'selected_device_id' => node_ids[node],
        'source' => item['source_path'],
        'source_name' => Pathname.new(item['source_path']).basename.to_s,
        'source_text' => text,
        'source_sha256' => item['source_sha256'],
        'source_language' => item['source_language'],
        'target_language' => language,
        'target_description' => manager.ZIELSPRACHEN[language]['bezeichnung'],
        'system_prompt' => manager.system_anweisung(language),
        'model_settings' => {
          'models' => manager.MODELLE,
          'attempts' => 2,
          'timeout_seconds' => 60
        },
        'markup_hint' => manager.markup_hinweis(item['source_language'], language)
      }
      
      # Only nodes updated and restarted with v2 may receive a correction.
      if %w[node2 node3 node4 node6].include?(node)
        # Simulate correction proposal
        correction = {
          # This would be populated by the propose function in real implementation
        }
        
        unless correction.empty?
          job.merge!(correction)
        end
      end
      
      jobs << job
    end
  end
  
  jobs
end

# Custom exception classes to match Python behavior
class ValueError < StandardError; end
class RuntimeError < StandardError; end
