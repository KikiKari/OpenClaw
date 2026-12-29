# abstraction-provenance: {"artifact_sha256": "b5737fbf852400b8b67ba47cd10b6af1dcf93bffc5cdabf1fa17a2cb8f2dab03", "source_sha256": "de2f166b90ba8735efe4ea14c90f4513badc96718620a5ad0ba9a1a9fbc4c1bf", "target_language": "ruby"}
# git_source_inventory.py — portiert nach ruby
# Quelle: python, workspace@local:skills/script-abstractions-manager/scripts/git_source_inventory.py
# Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

# frozen_string_literal: true

require 'fileutils'
require 'thread'
require 'digest'
require 'open3'
require 'pathname'

def write_private(path, data)
  fd = File.open(path, File::CREAT | File::EXCL | File::WRONLY, 0o600) do |f|
    f.write(data)
  end
end

def snapshot(manager, run_id, run_attempt, workflow_sha)
  def repository_index(source)
    name = source['repo'].to_s
    mirror = manager.QUELLEN_DIR / "#{name}.git"

    def git(mirror, *args)
      stdout, stderr, status = Open3.capture3(['git', '-C', mirror.to_s, *args.map(&:to_s)])
      raise RuntimeError, "git command failed: #{stderr}" unless status.success?
      stdout
    end

    refs_output = git(mirror, 'for-each-ref', '--format=%(refname:strip=2)%00%(objectname)', 'refs/heads')
    refs = refs_output.split("\n")
    selected = []

    refs.each do |line|
      branch_bytes, commit = line.split("\x00", 2)
      branch = branch_bytes.force_encoding('BINARY').force_encoding('UTF-8')
      if source['branches'] == 'alle' || source['branches'].include?(branch)
        selected << [branch, commit]
      end
    end

    def branch_index(item)
      branch, commit = item
      paths = []
      ls_tree_output = git(mirror, 'ls-tree', '-r', '-z', '--full-tree', commit)
      ls_tree_output.split("\x00").each do |entry|
        next if entry.empty?
        meta, path = entry.split("\t", 2)
        text = path.force_encoding('BINARY').force_encoding('UTF-8')
        mode, kind, _ = meta.split(' ', 3)
        if kind == 'blob' && File.basename(text) != 'test-skill-contract.py' &&
           manager.QUELLSPRACHEN.include?(File.extname(text).downcase)
          paths << text
        end
      end
      [branch, { 'commit' => commit, 'paths' => paths }]
    end

    pool = Concurrent::ThreadPoolExecutor.new(min_threads: 1, max_threads: 2, max_queue: 1024, fallback_policy: :caller_runs)
    futures = selected.map { |item| pool.post { branch_index(item) } }
    branches = {}
    futures.each do |future|
      key, value = future.value
      branches[key] = value
    end
    pool.shutdown
    pool.wait_for_termination(60)

    unless branches.empty? || (source['branches'] != 'alle' && branches.keys.sort == source['branches'].sort)
      raise ArgumentError, 'incomplete source branches'
    end
    [name, branches]
  end

  pool = Concurrent::ThreadPoolExecutor.new(min_threads: 1, max_threads: 3, max_queue: 1024, fallback_policy: :caller_runs)
  futures = manager.QUELLEN.map { |source| pool.post { repository_index(source) } }
  repositories = {}
  futures.each do |future|
    key, value = future.value
    repositories[key] = value
  end
  pool.shutdown
  pool.wait_for_termination(60)

  {
    'version' => 1,
    'run_id' => run_id,
    'run_attempt' => run_attempt,
    'workflow_sha' => workflow_sha,
    'repositories' => repositories
  }
end

def prepare_git_sources(manager, directory, state, priority, count, run_id, run_attempt, workflow_sha)
  def git(mirror, *args, data: nil)
    stdin, stdout, stderr, wait_thr = Open3.popen3(['git', '-C', mirror.to_s, *args.map(&:to_s)])
    stdin.write(data) if data
    stdin.close
    stdout.read
  end

  manager.QUELLEN_DIR.mkpath

  def update(source, manager)
    repo = source['repo'].to_s
    mirror = manager.QUELLEN_DIR / "#{repo}.git"
    if mirror.exist?
      manager._git('remote', 'update', '--prune', verzeichnis: mirror)
    else
      url = "https://github.com/#{manager.GITHUB_BENUTZER}/#{repo}.git"
      manager._git('clone', '--mirror', '--filter=blob:none', url, mirror.to_s)
    end
  end

  pool = Concurrent::ThreadPoolExecutor.new(min_threads: 1, max_threads: 3, max_queue: 1024, fallback_policy: :caller_runs)
  futures = manager.QUELLEN.map { |source| pool.post { update(source, manager) } }
  futures.each(&:value)
  pool.shutdown
  pool.wait_for_termination(60)

  index = snapshot(manager, run_id, run_attempt, workflow_sha)
  sources = []

  def list_branch(item, manager)
    repo, branch, commit = item
    mirror = manager.QUELLEN_DIR / "#{repo}.git"
    records = []
    ls_tree_output = git(mirror, 'ls-tree', '-r', '-z', '--full-tree', commit)
    ls_tree_output.split("\x00").each do |item|
      next if item.empty?
      metadata, raw_path = item.split("\t", 2)
      mode, kind, oid = metadata.split(' ', 3)
      next unless kind == 'blob' && ['100644', '100755'].include?(mode)
      path = raw_path.force_encoding('BINARY').force_encoding('UTF-8').gsub('\\\\', '/')
      language = manager.QUELLSPRACHEN[File.extname(path).downcase]
      next if File.basename(path) == 'test-skill-contract.py' || language.nil? ||
              manager.AUSSCHLUSS.any? { |pattern| ("/" + path).include?(pattern) }
      unless oid =~ /\A[0-9a-f]{40}\z/
        raise ArgumentError, 'invalid Git blob identity'
      end
      records << [repo, branch, commit, path, language, oid]
    end
    records
  end

  branches = []
  index['repositories'].each do |repo, details|
    details.each do |branch, data|
      branches << [repo, branch, data['commit']]
    end
  end

  pool = Concurrent::ThreadPoolExecutor.new(min_threads: 1, max_threads: 6, max_queue: 1024, fallback_policy: :caller_runs)
  futures = branches.map { |item| pool.post { list_branch(item, manager) } }
  futures.each do |future|
    sources.concat(future.value)
  end
  pool.shutdown
  pool.wait_for_termination(60)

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
    item['herkunft'] << origin
  end

  rank = { 'high' => 0, 'medium' => 1, 'low' => 2 }
  candidates = grouped.values.select do |item|
    priority == 'alle' || item['prioritaet'] == priority
  end.sort_by do |item|
    [rank[item['prioritaet']], File.basename(item['path'])]
  end

  cursor = state.dig('auswahl_blob_cursor', priority)
  if cursor
    pos = candidates.find_index { |item| item['blob'] == cursor }
    if pos
      candidates = candidates[pos + 1..-1] + candidates[0..pos]
    end
  end

  selected = candidates.first(count)
  by_repo = {}
  selected.each do |item|
    by_repo[item['repo']] ||= []
    by_repo[item['repo']] << item
  end

  def read_blobs(pair, manager)
    repo, items = pair
    mirror = manager.QUELLEN_DIR / "#{repo}.git"
    requested = items.map { |item| "#{item['blob']}\n" }.join
    checks = git(mirror, 'cat-file', '--batch-check=%(objectname) %(objecttype) %(objectsize)', data: requested)
    checks_lines = checks.split("\n")
    raise ArgumentError, 'incomplete Git blob metadata' unless checks_lines.size == items.size

    eligible = []
    checks_lines.zip(items) do |line, item|
      fields = line.split
      raise ArgumentError, 'invalid Git blob metadata' unless fields.size == 3 &&
                                                             fields[0] == item['blob'] &&
                                                             fields[1] == 'blob'
      size = fields[2].to_i
      eligible << [item, size] if size <= manager.MAX_BYTES
    end

    return [] if eligible.empty?

    wanted = eligible.map { |item, _| "#{item['blob']}\n" }.join
    output = StringIO.new(git(mirror, 'cat-file', '--batch', data: wanted))
    result = []

    eligible.each do |item, size|
      header = output.readline.chomp.split
      raise ArgumentError, 'invalid Git blob response' unless header.size == 3 &&
                                                              header[0] == item['blob'] &&
                                                              header[1] == 'blob' &&
                                                              header[2].to_i == size

      raw = output.read(size)
      raise ArgumentError, 'incomplete Git blob response' if raw.nil? || raw.size != size || output.read(1) != "\n"
      result << [item, raw]
    end
    result
  end

  loaded = {}
  pool = Concurrent::ThreadPoolExecutor.new(min_threads: 1, max_threads: 3, max_queue: 1024, fallback_policy: :caller_runs)
  futures = by_repo.map { |pair| pool.post { read_blobs(pair, manager) } }
  futures.each do |future|
    future.value.each do |item, raw|
      loaded[item['blob']] = raw
    end
  end
  pool.shutdown
  pool.wait_for_termination(60)

  source_dir = Pathname.new(directory) / 'sources'
  source_dir.mkpath(0o700)
  inventory = []

  selected.each do |item|
    raw = loaded[item['blob']]
    next if raw.nil? || raw.strip.empty? || manager.enthaelt_zugangsdaten(raw)

    digest = Digest::SHA256.hexdigest(raw)
    target = source_dir / digest
    write_private(target, raw) unless target.exist?

    source_path = Pathname.new(item['path'])
    inventory << {
      'hash' => digest[0, 16],
      'name' => source_path.basename.to_s,
      'stamm' => source_path.stem.to_s,
      'sprache' => item['sprache'],
      'bytes' => raw.size,
      'pfad' => target.to_s,
      'herkunft' => item['herkunft'],
      'prioritaet' => item['prioritaet'],
      'css_only' => false,
      'source_blob' => item['blob'],
      'source_repo' => item['repo'],
      'source_commit' => item['commit'],
      'source_path' => item['path'],
      'source_sha256' => digest
    }
  end

  [index, inventory, selected.empty? ? nil : selected.last['blob']]
end
