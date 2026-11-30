#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "568011bae2a41d8f38b396748c2da0ee1524e16cd350042744eb158c86ef6aa5", "source_sha256": "923bf738b8c9f14c94d67aa34e68042fd1e5d1a5fac0b6c318ef83a0b6dbeb0d", "target_language": "ruby"}
# github_publisher.py — portiert nach ruby
# Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/github_publisher.py
# Erzeugt: 2026-11-30 durch ABSTRACTIONS_MANAGER.py

# Publish queued, provenance-checked artifacts without staging unrelated files.

require 'base64'
require 'digest'
require 'json'
require 'net/http'
require 'pathname'
require 'securerandom'
require 'tempfile'
require 'uri'

LANGUAGES = %w[perl5 powershell perl6 tcl javascript ruby python lua shell go java c cpp php fsharp css].freeze

def flush_observer_outbox(state, save)
  # Replay commit receipts without exposing provider credentials or logs.
  pending = state['observer_commit_outbox'] ||= []
  return true if pending.empty?

  unless pending.is_a?(Array)
    raise ArgumentError, 'invalid observer outbox'
  end

  begin
    module_path = Pathname.new(__FILE__).realpath.parent.parent.parent.parent + 'work/abstractions-observer/observation_queue.rb'
    load module_path.to_s unless defined?(AbstractionsObservationQueue)

    while pending.any?
      AbstractionsObservationQueue.enqueue('KikiKari/OpenClaw', pending.first, 'gateway1-abstractions')
      pending.shift
      save.call(state)
    end
    true
  rescue StandardError
    false
  end
end

def remember_publication(response, state, save)
  commit = response&.dig('commit')
  sha = commit&.dig('sha')
  unless sha.is_a?(String) && sha.match?(/\A[0-9a-f]{40}\z/)
    raise ArgumentError, 'missing publication commit'
  end

  pending = state['observer_commit_outbox'] ||= []
  unless pending.include?(sha)
    pending << sha
    save.call(state)
  end
  flush_observer_outbox(state, save)
end

def reconcile_uncertain(state, save, headers, http_client)
  # Recover commit identity after an interrupted Contents API response.
  pending = state['observer_uncertain_publications'] ||= {}
  return unless pending.is_a?(Hash)

  base_uri = URI('https://api.github.com/repos/KikiKari/OpenClaw/')
  
  pending.dup.each do |name, digest|
    begin
      params = { sha: 'gateway1-abstractions', path: name, per_page: 1 }
      uri = URI(base_uri.to_s + 'commits?' + URI.encode_www_form(params))
      request = Net::HTTP::Get.new(uri)
      headers.each { |k, v| request[k] = v }

      response = http_client.request(request)
      commits = JSON.parse(response.body)
      
      if commits.empty?
        # The write may not have reached GitHub. Keep its receipt for
        # a later attempt; ordinary publication retry remains enabled.
        next
      end
      
      sha = commits.first&.dig('sha') || ''
      next unless sha.match?(/\A[0-9a-f]{40}\z/)
      
      encoded_name = URI.encode_www_form_component(name).gsub('+', '%20')
      uri = URI("#{base_uri}contents/#{encoded_name}?ref=#{sha}")
      request = Net::HTTP::Get.new(uri)
      headers.each { |k, v| request[k] = v }
      
      response = http_client.request(request)
      item = JSON.parse(response.body)
      
      next unless item['encoding'] == 'base64'
      
      data = Base64.decode64(item['content'])
      next unless Digest::SHA256.hexdigest(data) == digest
      
      remember_publication({ 'commit' => { 'sha' => sha } }, state, save)
      pending.delete(name)
      save.call(state)
    rescue StandardError
      next
    end
  end
end

def mark_uncertain(name, digest, state, save)
  markers = state['observer_uncertain_publications'] ||= {}
  if markers.key?(name) && markers[name] != digest
    raise ArgumentError, 'previous publication result remains unknown'
  end
  markers[name] = digest
  save.call(state)
end

def clear_uncertain(name, state, save)
  state['observer_uncertain_publications']&.delete(name)
  save.call(state)
end

def synchronize_checkout(root, remote: 'https://github.com/KikiKari/OpenClaw.git', branch: 'gateway1-abstractions')
  # Reconcile a remote snapshot into the checkout without changing its Git history.
  root_path = Pathname.new(root).realpath
  
  Dir.mktmpdir('abstractions-snapshot-') do |tmp|
    snapshot = Pathname.new(tmp) / 'repo'
    
    system('git', 'clone', '--quiet', '--depth=1', '--single-branch',
           '--branch', branch, '--', remote, snapshot.to_s,
           out: '/dev/null', err: '/dev/null')
    
    revision = `git -C #{snapshot} rev-parse HEAD`.strip
    
    counts = {}
    LANGUAGES.sort.each do |language|
      source = snapshot / language
      target = root_path / language
      
      if source.symlink? || target.symlink?
        raise ArgumentError, 'language directory is a symlink'
      end
      
      if source.exist? && !source.directory?
        raise ArgumentError, 'invalid remote language directory'
      end
      
      target.mkpath unless target.exist?
      
      known = target.children.select(&:file?).map { |p| Digest::SHA256.hexdigest(p.read) }.to_set
      
      files = source.exist? ? source.children : []
      if files.any? { |p| p.symlink? || !p.file? }
        raise ArgumentError, 'invalid remote abstraction'
      end
      
      counts[language] = files.size
      
      files.each do |item|
        data = item.read
        digest = Digest::SHA256.hexdigest(data)
        next if known.include?(digest)
        
        destination = target / item.basename
        if destination.exist? || destination.symlink?
          destination = target / "#{item.stem}__pool_#{digest}#{item.extname}"
        end
        
        begin
          destination.open('wb') { |f| f.write(data) }
        rescue Errno::EEXIST
          if destination.symlink? || !destination.file? || destination.read != data
            raise ArgumentError, 'local abstraction conflict'
          end
        end
        
        known.add(digest)
      end
    end
    
    [revision, counts]
  end
end

def update_status_counts(path, revision, counts)
  text = File.read(path, encoding: 'UTF-8')
  rows = [
    '## Bestand',
    '',
    "GitHub-Stand: `#{revision}`",
    '',
    '| Zielsprache | Dateien |',
    '|---|---:|'
  ]
  rows.concat(LANGUAGES.sort.map { |lang| "| #{lang} | #{counts[lang]} |" })
  rows.concat([
    "| **gesamt** | **#{counts.values.sum}** |",
    '',
    ''
  ])
  
  pattern = /^## Bestand\n.*?(?=^## (?:Geladene )?Quellen\n)/m
  updated = text.gsub(pattern) { |_match| rows.join("\n") }
  
  unless text.gsub(pattern) { |_match| 'REPLACEMENT' } != text
    raise ArgumentError, 'status inventory section missing'
  end
  
  File.write(path, updated, encoding: 'UTF-8')
end

def queue_artifact(state, root, path)
  root_path = Pathname.new(root).realpath
  artifact_path = Pathname.new(path)
  
  if artifact_path.symlink?
    raise ArgumentError, 'artifact must not be a symlink'
  end
  
  relative = artifact_path.realpath.relative_path_from(root_path).to_s
  unless relative == 'STATUS.md' || (!relative.empty? && LANGUAGES.include?(relative.split('/').first))
    raise ArgumentError, 'artifact is outside a language directory'
  end
  
  state['ausstehende_veroeffentlichungen'] ||= {}
  state['ausstehende_veroeffentlichungen'][relative] = Digest::SHA256.hexdigest(artifact_path.read)
end

def publish_pending(root, state, save, token, opener: nil, sync: nil)
  flush_observer_outbox(state, save)
  
  pending = state['ausstehende_veroeffentlichungen'] ||= {}
  unless pending.is_a?(Hash)
    raise ArgumentError, 'invalid publication queue'
  end
  
  if pending.empty? && sync.nil? && !state['observer_uncertain_publications']&.any?
    return true
  end
  
  return false if !token || token.strip.empty?
  
  root_path = Pathname.new(root).realpath
  headers = {
    'Authorization' => "Bearer #{token.strip}",
    'Accept' => 'application/vnd.github+json',
    'X-GitHub-Api-Version' => '2022-11-28',
    'User-Agent' => 'abstractions-manager'
  }
  
  http_client = Net::HTTP.new('api.github.com', 443)
  http_client.use_ssl = true
  
  reconcile_uncertain(state, save, headers, http_client)
  
  success = true
  entries = pending.sort_by { |name, _| name == 'STATUS.md' ? 0 : 1 }
  synced = false
  
  entries.each do |name, expected|
    begin
      path = root_path / name
      if path.symlink? || path.realpath.relative_path_from(root_path).to_s != name
        raise ArgumentError, 'invalid queued path'
      end
      
      data = path.read
      if Digest::SHA256.hexdigest(data) != expected
        raise ArgumentError, 'queued artifact changed'
      end
      
      if name == 'STATUS.md' && sync
        if !success
          raise ArgumentError, 'artifact publication incomplete'
        end
        
        revision, counts = sync.call(root_path)
        synced = true
        update_status_counts(path, revision, counts)
        data = path.read
        expected = Digest::SHA256.hexdigest(data)
        pending[name] = expected
        save.call(state)
      end
      
      lookup = lambda do |remote_name|
        encoded_name = URI.encode_www_form_component(remote_name).gsub('+', '%20')
        endpoint = "https://api.github.com/repos/KikiKari/OpenClaw/contents/#{encoded_name}"
        uri = URI("#{endpoint}?ref=gateway1-abstractions")
        request = Net::HTTP::Get.new(uri)
        headers.each { |k, v| request[k] = v }
        
        begin
          response = http_client.request(request)
          [endpoint, JSON.parse(response.body)]
        rescue Net::HTTPError => e
          if e.response.code.to_i == 404
            [endpoint, nil]
          else
            raise
          end
        end
      end
      
      same = lambda do |existing|
        existing.is_a?(Hash) &&
          existing['encoding'] == 'base64' &&
          Base64.decode64(existing['content']) == data
      end
      
      endpoint, existing = lookup.call(name)
      
      if name == 'STATUS.md' && existing && !same.call(existing)
        sha = existing['sha']
        unless sha.is_a?(String) && !sha.empty?
          raise ArgumentError, 'missing remote status version'
        end
        
        body = {
          message: 'Update abstraction status',
          branch: 'gateway1-abstractions',
          content: Base64.strict_encode64(data),
          sha: sha
        }.to_json
        
        uri = URI(endpoint)
        request = Net::HTTP::Put.new(uri)
        headers.each { |k, v| request[k] = v }
        request.body = body
        
        mark_uncertain(name, expected, state, save)
        response = http_client.request(request)
        receipt = JSON.parse(response.body)
        remember_publication(receipt, state, save)
        clear_uncertain(name, state, save)
      elsif existing && !same.call(existing)
        # Independent managers can derive different results for one
        # source. Preserve both without overwriting the remote file.
        candidate = Pathname.new(name)
        alternate = (candidate.dirname / "#{candidate.basename('.*')}_#{expected[0..11]}#{candidate.extname}").to_s
        endpoint, existing = lookup.call(alternate)
        if existing && !same.call(existing)
          raise ArgumentError, 'remote artifact conflict'
        end
      end
      
      if existing.nil?
        published_name = URI.decode_www_form_component(endpoint.split('/contents/', 2).last)
        body = {
          message: 'Publish script abstraction',
          branch: 'gateway1-abstractions',
          content: Base64.strict_encode64(data)
        }.to_json
        
        uri = URI(endpoint)
        request = Net::HTTP::Put.new(uri)
        headers.each { |k, v| request[k] = v }
        request.body = body
        
        mark_uncertain(published_name, expected, state, save)
        response = http_client.request(request)
        receipt = JSON.parse(response.body)
        remember_publication(receipt, state, save)
        clear_uncertain(published_name, state, save)
      end
      
      pending.delete(name)
      save.call(state)
    rescue StandardError
      success = false
    end
  end
  
  if sync && !synced
    begin
      sync.call(root_path)
    rescue StandardError
      success = false
    end
  end
  
  success
end
