#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "f9f05aa85e22804ba44c610a77989e7a79336ee1896fc9950214e85be1f4f910", "source_sha256": "0b3b4e977484499686a551fd17362105a07e941ccf1ee3c89f3678f47a91415e", "target_language": "ruby"}
# github_publisher.py — portiert nach ruby
# Quelle: python, workspace@local:skills/script-abstractions-manager/scripts/github_publisher.py
# Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

# frozen_string_literal: true

require 'base64'
require 'digest'
require 'json'
require 'logger'
require 'open-uri'
require 'tempfile'
require 'uri'
require 'fileutils'
require 'pathname'

LANGUAGES = %w[perl5 powershell perl6 tcl javascript ruby python lua shell go java c cpp php fsharp css].freeze

logger = Logger.new(STDERR)

def flush_observer_outbox(state, save)
  pending = state.setdefault("observer_commit_outbox", [])
  raise ArgumentError, "invalid observer outbox" unless pending.is_a?(Array)
  return true if pending.empty?

  module_path = Pathname.new(__dir__).join(%w[.. .. .. work abstractions-observer observation_queue.rb])
  begin
    require_relative module_path.to_s
    while pending.any?
      Abstractions::ObservationQueue.enqueue("KikiKari/OpenClaw", pending.shift, "gateway1-abstractions")
      save(state)
    end
    true
  rescue StandardError
    false
  end
end

def remember_publication(response, state, save)
  commit = response.is_a?(Hash) ? response["commit"] : nil
  sha = commit.is_a?(Hash) ? commit["sha"] : nil
  raise ArgumentError, "missing publication commit" unless sha.is_a?(String) && sha.match?(/\A[0-9a-f]{40}\z/)

  pending = state.setdefault("observer_commit_outbox", [])
  pending << sha unless pending.include?(sha)
  save(state)
  flush_observer_outbox(state, save)
end

def reconcile_uncertain(state, save, headers, opener)
  pending = state.setdefault("observer_uncertain_publications", {})
  raise ArgumentError, "invalid uncertain publications" unless pending.is_a?(Hash)

  base = "https://api.github.com/repos/KikiKari/OpenClaw/"
  pending.dup.each do |name, digest|
    begin
      query = URI.encode_www_form({ sha: "gateway1-abstractions", path: name, per_page: 1 })
      url = URI(base + "commits?" + query)
      request = Net::HTTP::Get.new(url)
      headers.each { |k, v| request[k] = v }
      response = opener.call(URI(url), request, timeout: 60)
      commits = JSON.parse(response.read_body)

      next unless commits.is_a?(Array) && commits.any?

      sha = commits.dig(0, "sha")
      next unless sha.is_a?(String) && sha.match?(/\A[0-9a-f]{40}\z/)

      url = URI(base + "contents/" + URI.encode_www_form_component(name, safe: "/") + "?ref=" + sha)
      request = Net::HTTP::Get.new(url)
      headers.each { |k, v| request[k] = v }
      response = opener.call(URI(url), request, timeout: 60)
      item = JSON.parse(response.read_body)

      next unless item["encoding"] == "base64"

      data = Base64.decode64(item["content"] || "")
      next unless Digest::SHA256.hexdigest(data) == digest

      remember_publication({ "commit" => { "sha" => sha } }, state, save)
      pending.delete(name)
      save(state)
    rescue StandardError
      next
    end
  end
end

def mark_uncertain(name, digest, state, save)
  markers = state.setdefault("observer_uncertain_publications", {})
  if markers.key?(name) && markers[name] != digest
    raise ArgumentError, "previous publication result remains unknown"
  end
  markers[name] = digest
  save(state)
end

def clear_uncertain(name, state, save)
  state.setdefault("observer_uncertain_publications", {}).delete(name)
  save(state)
end

def synchronize_checkout(root, remote: "https://github.com/KikiKari/OpenClaw.git",
                         branch: "gateway1-abstractions")
  root = Pathname.new(root).expand_path
  Tempfile.create("abstractions-snapshot-") do |tmp|
    snapshot = Pathname.new(tmp.path) / "repo"
    system("git", "clone", "--quiet", "--depth=1", "--single-branch",
           "--branch", branch, "--", remote, snapshot.to_s, exception: true, stdout: File::NULL, stderr: File::NULL)
    revision = `git -C #{snapshot} rev-parse HEAD`.strip
    counts = {}
    LANGUAGES.sort.each do |language|
      source = snapshot / language
      target = root / language

      raise ArgumentError, "language directory is a symlink" if source.symlink? || target.symlink?
      raise ArgumentError, "invalid remote language directory" if source.exist? && !source.directory?

      target.mkdir(parents: true, exist_ok: true)
      known = target.each_child.select { |p| p.file? && !p.symlink? }.map { |p| Digest::SHA256.hexdigest(p.read_bytes) }.to_set
      files = source.directory? ? source.children.select { |p| p.file? && !p.symlink? } : []
      raise ArgumentError, "invalid remote abstraction" if files.any? { |p| p.symlink? || !p.file? }

      counts[language] = files.length
      files.each do |item|
        data = item.read_bytes
        digest = Digest::SHA256.hexdigest(data)
        next if known.include?(digest)

        destination = target / item.basename
        if destination.exist? || destination.symlink?
          destination = target / "#{item.basename.to_s.sub(/\.[^.]*\z/, "")}__pool_#{digest}#{item.extname}"
        end

        begin
          destination.open("xb") { |f| f.write(data) }
        rescue Errno::EEXIST
          raise ArgumentError, "local abstraction conflict" if destination.symlink? || !destination.file? || destination.read_bytes != data
        end
        known.add(digest)
      end
    end
    [revision, counts]
  end
end

def update_status_counts(path, revision, counts)
  text = File.read(path, encoding: "UTF-8")
  rows = [
    "## Bestand",
    "",
    "GitHub-Stand: `#{revision}`",
    "",
    "| Zielsprache | Dateien |",
    "|---|---:|"
  ]
  rows.concat(LANGUAGES.sort.map { |language| "| #{language} | #{counts[language]} |" })
  rows.concat([
    "| **gesamt** | **#{counts.values.sum}** |",
    "",
    ""
  ])
  updated, count = text.sub!(/(?m)^## Bestand\n.*?(?=^## (?:Geladene )?Quellen\n)/) { rows.join("\n") }
  raise ArgumentError, "status inventory section missing" unless count == 1
  File.write(path, updated, encoding: "UTF-8")
end

def preserve_status_model_section(local_data, remote_data)
  local = local_data.force_encoding("UTF-8")
  remote = remote_data.force_encoding("UTF-8")
  pattern = /(?m)^## Modellphasen und Node-Zuordnung\s*\n.*?(?=^## |\Z)/
  section = remote.match(pattern)
  return local_data unless section

  updated, count = local.sub!(pattern) { section[0] }
  updated = local.rstrip + "\n\n" + section[0] if count == 0
  updated.encode("UTF-8")
end

def queue_artifact(state, root, path)
  root = Pathname.new(root).expand_path
  path = Pathname.new(path).expand_path
  raise ArgumentError, "artifact must not be a symlink" if path.symlink?
  relative = path.expand_path.relative_path_from(root)
  raise ArgumentError, "artifact is outside a language directory" unless relative.to_s == "STATUS.md" || relative.to_s.start_with?(*LANGUAGES.map { |l| "#{l}/" })
  state.setdefault("ausstehende_veroeffentlichungen", {})[relative.to_s] = Digest::SHA256.hexdigest(path.read_bytes)
end

def publish_pending(root, state, save, token, opener: ->(uri, req, timeout: 60) { Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https") { |http| http.request(req) } }, sync: nil)
  flush_observer_outbox(state, save)
  pending = state["ausstehende_veroeffentlichungen"]
  raise ArgumentError, "invalid publication queue" unless pending.is_a?(Hash)

  return true if pending.empty? && sync.nil? && state["observer_uncertain_publications"].to_a.empty?
  return false if token.nil? || token.strip.empty?

  root = Pathname.new(root).expand_path
  headers = {
    "Authorization" => "Bearer #{token.strip}",
    "Accept" => "application/vnd.github+json",
    "X-GitHub-Api-Version" => "2022-11-28",
    "User-Agent" => "abstractions-manager"
  }

  reconcile_uncertain(state, save, headers, opener)

  success = true
  entries = pending.sort_by { |name, _| name == "STATUS.md" ? 0 : 1 }
  synced = false

  entries.each do |name, expected|
    begin
      path = root / name
      raise ArgumentError, "invalid queued path" if path.symlink? || path.expand_path.relative_path_from(root).to_s != name

      data = path.read_bytes
      raise ArgumentError, "queued artifact changed" unless Digest::SHA256.hexdigest(data) == expected

      if name == "STATUS.md" && !sync.nil?
        raise ArgumentError, "artifact publication incomplete" unless success
        revision, counts = sync.call(root)
        synced = true
        update_status_counts(path, revision, counts)
        data = path.read_bytes
        expected = Digest::SHA256.hexdigest(data)
        pending[name] = expected
        save.call(state)
      end

      endpoint = "https://api.github.com/repos/KikiKari/OpenClaw/contents/" + URI.encode_www_form_component(name, safe: "/")
      url = URI(endpoint + "?ref=gateway1-abstractions")
      request = Net::HTTP::Get.new(url)
      headers.each { |k, v| request[k] = v }
      response = opener.call(url, request, timeout: 60)
      existing = JSON.parse(response.read_body)

      if name == "STATUS.md" && existing.is_a?(Hash) && existing["encoding"] == "base64"
        merged = preserve_status_model_section(data, Base64.decode64(existing["content"] || ""))
        if merged != data
          path.binmode.write(merged)
          data = merged
          expected = Digest::SHA256.hexdigest(data)
          pending[name] = expected
          save.call(state)
        end
      end

      same = ->(existing) {
        existing.is_a?(Hash) && existing["encoding"] == "base64" &&
          Base64.decode64(existing["content"] || "") == data
      }

      if name == "STATUS.md" && existing && !same.call(existing)
        sha = existing["sha"]
        raise ArgumentError, "missing remote status version" unless sha.is_a?(String) && !sha.empty?

        body = JSON.dump({
          message: "Update abstraction status",
          branch: "gateway1-abstractions",
          content: Base64.encode64(data).gsub(/\n/, ""),
          sha: sha
        })
        request = Net::HTTP::Put.new(url)
        headers.each { |k, v| request[k] = v }
        request.body = body
        mark_uncertain(name, expected, state, save)
        response = opener.call(url, request, timeout: 60)
        receipt = JSON.parse(response.read_body)
        remember_publication(receipt, state, save)
        clear_uncertain(name, state, save)
      elsif existing && !same.call(existing)
        candidate = Pathname(name)
        alternate = (candidate.dirname / "#{candidate.basename.to_s.sub(/\.[^.]*\z/, "")}_#{expected[0, 12]}#{candidate.extname}").to_s
        url = URI(endpoint + "?ref=gateway1-abstractions")
        request = Net::HTTP::Get.new(url)
        headers.each { |k, v| request[k] = v }
        response = opener.call(url, request, timeout: 60)
        existing = JSON.parse(response.read_body)

        raise ArgumentError, "remote artifact conflict" if existing && !same.call(existing)
      end

      if existing.nil?
        body = JSON.dump({
          message: "Publish script abstraction",
          branch: "gateway1-abstractions",
          content: Base64.encode64(data).gsub(/\n/, "")
        })
        request = Net::HTTP::Put.new(url)
        headers.each { |k, v| request[k] = v }
        request.body = body
        mark_uncertain(name, expected, state, save)
        response = opener.call(url, request, timeout: 60)
        receipt = JSON.parse(response.read_body)
        remember_publication(receipt, state, save)
        clear_uncertain(name, state, save)
      end

      pending.delete(name)
      save.call(state)
    rescue StandardError => e
      logger.warning("Publication failed for #{name} (#{e.class.name})")
      success = false
    end
  end

  if sync && !synced
    begin
      sync.call(root)
    rescue StandardError
      success = false
    end
  end

  success
end
