#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "7994afe2ea8ae282f0b541a9523fa9250a65f9df6a35e0c39b00aa7328885acf", "source_sha256": "42646f32f72b1ca4e041673cd4a65a4b6611379252e110d53df9fb001a5ba6de", "target_language": "ruby"}
# git_source_inventory.py — portiert nach ruby
# Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/git_source_inventory.py
# Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

# Git tree inventory and batched selected-blob loading.

require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'pathname'
require 'securerandom'
require 'thread'

class GitSourceInventory
  def self.write_private(path, data)
    File.open(path, File::CREAT | File::EXCL | File::WRONLY, 0o600) do |file|
      file.write(data)
    end
  end

  def self.snapshot(manager, run_id, run_attempt, workflow_sha)
    repository_index = lambda do |source|
      name = source['repo'].to_s
      mirror = manager.QUELLEN_DIR / "#{name}.git"

      git = lambda do |*args|
        stdin, stdout, stderr, wait_thr = Open3.popen3('git', '-C', mirror.to_s, *args)
        stdin.close_write
        result = stdout.read
        stdout.close
        stderr.close
        unless wait_thr.value.success?
          raise "Git command failed: #{args.join(' ')}"
        end
        result
      end

      refs_output = git.call('for-each-ref', '--format=%(refname:strip=2)%00%(objectname)', 'refs/heads')
      refs = refs_output.split("\n")
      selected = []
      
      refs.each do |line|
        branch_bytes, commit = line.split("\0", 2)
        branch = branch_bytes.force_encoding('UTF-8')
        if source['branches'] == 'alle' || source['branches'].include?(branch)
          selected.push([branch, commit.chomp])
        end
      end

      branch_index = lambda do |item|
        branch, commit = item
        paths = []
        output = git.call('ls-tree', '-r', '-z', '--full-tree', commit)
        output.split("\0").each do |entry|
          next if entry.empty?
          meta, path = entry.split("\t", 2)
          text = path.force_encoding('UTF-8')
          if meta.split(' ')[1] == 'blob' && manager.QUELLSPRACHEN.include?(Pathname.new(text).extname.downcase)
            paths.push(text)
          end
        end
        [branch, {'commit' => commit, 'paths' => paths}]
      end

      threads = []
      results = {}
      selected.each do |item|
        threads << Thread.new do
          result = branch_index.call(item)
          results[result[0]] = result[1]
        end
      end
      threads.each(&:join)

      if results.empty? || (source['branches'] != 'alle' && results.keys.to_set != source['branches'].to_set)
        raise ValueError.new('incomplete source branches')
      end
      
      [name, results]
    end

    threads = []
    results = {}
    manager.QUELLEN.first(3).each do |source|
      threads << Thread.new do
        result = repository_index.call(source)
        results[result[0]] = result[1]
      end
    end
    threads.each(&:join)

    {
      'version' => 1,
      'run_id' => run_id,
      'run_attempt' => run_attempt,
      'workflow_sha' => workflow_sha,
      'repositories' => results
    }
  end

  def self.prepare_git_sources(manager, directory, state, priority, count, run_id, run_attempt, workflow_sha)
    # Index pinned Git trees and materialize only selected source blobs.

    git = lambda do |mirror, *args, data: nil|
      stdin, stdout, stderr, wait_thr = Open3.popen3('git', '-C', mirror.to_s, *args)
      if data
        stdin.write(data)
      end
      stdin.close_write
      result = stdout.read
      stdout.close
      stderr.close
      unless wait_thr.value.success?
        raise "Git command failed: #{args.join(' ')}"
      end
      result
    end

    FileUtils.mkdir_p(manager.QUELLEN_DIR, mode: 0o755)

    update = lambda do |source|
      repo = source['repo'].to_s
      mirror = manager.QUELLEN_DIR / "#{repo}.git"
      if File.exist?(mirror)
        result = manager._git('remote', 'update', '--prune', verzeichnis: mirror)
      else
        url = "https://github.com/#{manager.GITHUB_BENUTZER}/#{repo}.git"
        result = manager._git('clone', '--mirror', '--filter=blob:none', url, mirror.to_s)
      end
      unless result.success?
        raise "Quellspiegel nicht verfuegbar: #{repo}"
      end
    end

    threads = []
    manager.QUELLEN.first(3).each do |source|
      threads << Thread.new { update.call(source) }
    end
    threads.each(&:join)

    index = snapshot(manager, run_id, run_attempt, workflow_sha)
    sources = []

    list_branch = lambda do |item|
      repo, branch, commit = item
      mirror = manager.QUELLEN_DIR / "#{repo}.git"
      records = []
      output = git.call(mirror, 'ls-tree', '-r', '-z', '--full-tree', commit)
      output.split("\0").each do |item_data|
        next if item_data.empty?
        metadata, raw_path = item_data.split("\t", 2)
        mode, kind, oid = metadata.split(' ', 3)
        next unless kind == 'blob' && ['100644', '100755'].include?(mode)
        path = raw_path.gsub('\\\\', '/').force_encoding('UTF-8')
        language = manager.QUELLSPRACHEN[Pathname.new(path).extname.downcase]
        next if language.nil? || manager.AUSSCHLUSS.any? { |pattern| "/#{path}".include?(pattern) }
        unless oid.match?(/^[0-9a-f]{40}$/)
          raise ArgumentError.new('invalid Git blob identity')
        end
        records.push([repo, branch, commit, path, language, oid])
      end
      records
    end

    branches = []
    index['repositories'].each do |repo, details|
      details.each do |branch, data|
        branches.push([repo, branch, data['commit']])
      end
    end

    threads = []
    branch_results = Queue.new
    branches.each do |branch_item|
      threads << Thread.new do
        result = list_branch.call(branch_item)
        branch_results.push(result)
      end
    end
    threads.each(&:join)

    until branch_results.empty?
      records = branch_results.pop
      sources.concat(records)
    end

    grouped = {}
    sources.each do |repo, branch, commit, path, language, oid|
      origin = "#{repo}@#{branch}:#{path}"
      item = grouped[oid]
      if item.nil?
        item = {
          'blob' => oid,
          'repo' => repo,
          'commit' => commit,
          'path' => path,
          'sprache' => language,
          'herkunft' => [],
          'prioritaet' => manager._prioritaet(path, language)
        }
        grouped[oid] = item
      end
      item['herkunft'].push(origin)
    end

    rank = {'high' => 0, 'medium' => 1, 'low' => 2}
    candidates = grouped.values.select do |item|
      priority == 'alle' || item['prioritaet'] == priority
    end.sort_by do |item|
      [rank[item['prioritaet']], Pathname.new(item['path']).basename.to_s]
    end

    cursor = state.dig('auswahl_blob_cursor', priority)
    if cursor
      pos = candidates.find_index { |item| item['blob'] == cursor }
      if pos
        candidates = candidates[(pos + 1)..-1] + candidates[0..pos]
      end
    end

    selected = candidates.first(count)
    by_repo = {}
    selected.each do |item|
      by_repo[item['repo']] ||= []
      by_repo[item['repo']].push(item)
    end

    read_blobs = lambda do |pair|
      repo, items = pair
      mirror = manager.QUELLEN_DIR / "#{repo}.git"
      requested = items.map { |item| "#{item['blob']}\n" }.join
      checks_output = git.call(mirror, 'cat-file', '--batch-check=%(objectname) %(objecttype) %(objectsize)', data: requested)
      checks = checks_output.split("\n")
      raise ArgumentError.new('incomplete Git blob metadata') if checks.length != items.length

      eligible = []
      items.zip(checks).each do |item, line|
        fields = line.split
        if fields.length != 3 || fields[0] != item['blob'] || fields[1] != 'blob'
          raise ArgumentError.new('invalid Git blob metadata')
        end
        if fields[2].to_i <= manager.MAX_BYTES
          eligible.push([item, fields[2].to_i])
        end
      end

      return [] if eligible.empty?

      wanted = eligible.map { |item, _| "#{item[0]['blob']}\n" }.join
      output_data = git.call(mirror, 'cat-file', '--batch', data: wanted)
      output = StringIO.new(output_data)
      result = []

      eligible.each do |item, size|
        header_line = output.gets.chomp
        header = header_line.split
        if header.length != 3 || header[0] != item['blob'] || header[1] != 'blob' || header[2].to_i != size
          raise ArgumentError.new('invalid Git blob response')
        end
        raw = output.read(size)
        if raw.length != size || output.read(1) != "\n"
          raise ArgumentError.new('incomplete Git blob response')
        end
        result.push([item, raw])
      end
      result
    end

    loaded = {}
    threads = []
    thread_results = Queue.new
    
    by_repo.each do |repo, items|
      threads << Thread.new do
        result = read_blobs.call([repo, items])
        thread_results.push(result)
      end
    end
    threads.each(&:join)

    until thread_results.empty?
      result = thread_results.pop
      result.each do |item, raw|
        loaded[item['blob']] = raw
      end
    end

    source_dir = Pathname.new(directory) / 'sources'
    FileUtils.mkdir_p(source_dir, mode: 0o700)
    
    inventory = []
    selected.each do |item|
      raw = loaded[item['blob']]
      if raw && !raw.strip.empty? && !manager.enthaelt_zugangsdaten(raw)
        digest = Digest::SHA256.hexdigest(raw)
        target = source_dir / digest
        unless File.exist?(target)
          write_private(target, raw)
        end
        source_path = Pathname.new(item['path'])
        inventory.push({
          'hash' => digest[0..15],
          'name' => source_path.basename.to_s,
          'stamm' => source_path.stem.to_s,
          'sprache' => item['sprache'],
          'bytes' => raw.length,
          'pfad' => target.to_s,
          'herkunft' => item['herkunft'],
          'prioritaet' => item['prioritaet'],
          'css_only' => false,
          'source_blob' => item['blob'],
          'source_repo' => item['repo'],
          'source_commit' => item['commit'],
          'source_path' => item['path'],
          'source_sha256' => digest
        })
      end
    end

    last_blob = selected.empty? ? nil : selected.last['blob']
    [index, inventory, last_blob]
  end
end
