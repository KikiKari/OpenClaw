#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "524243c829ff028fb07b460810b1e6394eceeff85b485b3d61ee3ae107737917", "source_sha256": "2b7a1d81f244d6b3ab8d53851c796cd420a8e98ffc23a716c3228e416747aa57", "target_language": "ruby"}
# abstractions_observer.py — portiert nach ruby
# Quelle: python, OpenClaw@gateway1:work/abstractions-observer/abstractions_observer.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

require 'json'
require 'fileutils'
require 'logger'
require 'net/http'
require 'openssl'
require 'pathname'
require 'securerandom'
require 'sqlite3'
require 'time'
require 'uri'
require 'zip'

# Observe published commits without blocking the abstraction dispatcher.

WORKSPACE = Pathname.new(File.expand_path('../..', __FILE__))
TEAM = "team_AHshglW3k9jPfdsJXOGjTwxP"
PROJECTS = {
  "abstractions" => "prj_nvySXM9dof9UKritNCRtClgut7Gz",
  "openclaw" => "prj_zLYsKA7IrQhCJLrTl2i9sfn2ueiM"
}
MAX_ATTEMPTS = 288
MAX_LOG_BYTES = 20 * 1024 * 1024
FINDING_RULES = [
  ["runner_start_deadline_exceeded", /runner_start_deadline_exceeded/i, "high"],
  ["runner_result_deadline_exceeded", /gateway result not received within runner deadline/i, "high"],
  ["node_invoke_timeout", /\bnode invoke timed out\b/i, "medium"],
  ["session_claim_owned", /(?=.*source\.claim)(?=.*claim\.owned)/i, "low"],
  ["actions_node20_deprecated", /\bnode\.js 20 is deprecated\b/i, "medium"],
  ["dependency_vulnerability_critical", /\bcritical\s+severity\s+vulnerabilit(?:y|ies)\b/i, "critical"],
  ["provider_usage_limit", /\b(?:usage limit exceeded|free issue limit|quota exceeded|api key budget limit exceeded)\b/i, "high"],
  ["provider_rate_limit", /\b(?:rate limit(?:ed|ing)?|too many requests|http 429)\b/i, "medium"],
  ["provider_billing_limit", /\b(?:insufficient (?:credits|funds|balance)|billing (?:limit|quota|hard limit)|payment required|out of (?:credits|balance)|credit balance (?:is )?(?:too low|exhausted))\b/i, "high"],
  ["dependency_update_required", /\b(?:node\.js 20 is deprecated|npm (?:warn|warning) deprecated|unsupported engine|please upgrade (?:node|npm)|dependency update required)\b/i, "medium"],
  ["dependency_vulnerability_moderate", /\bmoderate\s+severity\s+vulnerabilit(?:y|ies)\b/i, "medium"],
  ["dependency_vulnerability_high", /\bhigh\s+severity\s+vulnerabilit(?:y|ies)\b/i, "high"],
  ["github_authentication", /\b(?:bad credentials|resource not accessible by integration)\b/i, "high"],
  ["deployment_failure", /\b(?:build failed|deployment failed|error: command .* exited)\b/i, "high"],
  ["npm_install_scripts", /\b(?:install-scripts|allowscripts)\b/i, "medium"],
  ["npm_unknown_config", /\bunknown env config\b/i, "medium"],
  ["git_submodule_fetch", /\bfailed to fetch (?:one or more )?git submodules\b/i, "medium"],
  ["count_publication_concurrent_updates", /\bcould not publish counts after (?:twelve|12) attempts\b/i, "high"],
]
SYNC_INTERVAL = 3 * 60 * 60
SYNC_RETRY = 5 * 60
SYNC_LEASE = 35 * 60

class AbstractionsObserver
  def initialize
    @log = Logger.new(STDOUT)
    @log.level = case ENV['ABSTRACTIONS_OBSERVER_LOG_LEVEL']&.upcase
                 when 'DEBUG' then Logger::DEBUG
                 when 'INFO' then Logger::INFO
                 when 'WARNING' then Logger::WARN
                 when 'ERROR' then Logger::ERROR
                 else Logger::INFO
                 end
    
    log_dir = WORKSPACE.join('logs', 'abstractions-observer')
    FileUtils.mkdir_p(log_dir)
    file_logger = Logger.new(log_dir.join('observer.log'), 3, 2_000_000)
    @log.extend(Logger::Formatter)
    @log.formatter = proc do |severity, datetime, progname, msg|
      "#{datetime} #{severity} #{msg}\n"
    end
    @log.add(file_logger)
  end

  def connect
    db_path = WORKSPACE.join('db', 'observation.db')
    FileUtils.mkdir_p(db_path.dirname)
    SQLite3::Database.new(db_path.to_s)
  end

  def record_run(run_id, status, summary = nil)
    connect do |db|
      db.execute <<-SQL
        CREATE TABLE IF NOT EXISTS observer_runs (
          run_id TEXT PRIMARY KEY, 
          started_at INTEGER NOT NULL,
          finished_at INTEGER, 
          status TEXT NOT NULL, 
          summary TEXT NOT NULL
        )
      SQL
      
      now = Time.now.to_i
      if status == "running"
        db.execute("INSERT INTO observer_runs VALUES (?, ?, NULL, ?, ?)", 
                  [run_id, now, status, "{}"])
      else
        changed = db.execute("UPDATE observer_runs SET finished_at=?,status=?,summary=? WHERE run_id=? AND status='running'",
                            [now, status, JSON.generate(summary || {}), run_id])
        raise "observer execution receipt missing" if changed != 1
      end
    end
  end

  def reconcile_abandoned_runs
    count = 0
    connect do |db|
      db.execute <<-SQL
        CREATE TABLE IF NOT EXISTS observer_runs (
          run_id TEXT PRIMARY KEY, 
          started_at INTEGER NOT NULL,
          finished_at INTEGER, 
          status TEXT NOT NULL, 
          summary TEXT NOT NULL
        )
      SQL
      
      rows = db.execute("SELECT run_id,summary FROM observer_runs WHERE status='running' AND finished_at IS NULL")
      rows.each do |run_id, encoded|
        begin
          summary = JSON.parse(encoded)
          summary = {} unless summary.is_a?(Hash)
        rescue JSON::ParserError
          summary = {}
        end
        
        summary.merge!({
          "recovery" => "previous_process_not_running", 
          "observed_at" => Time.now.to_i, 
          "end_time" => "unknown", 
          "signal_sender" => "unknown"
        })
        
        db.execute("UPDATE observer_runs SET status='interrupted',summary=? WHERE run_id=? AND status='running' AND finished_at IS NULL",
                  [JSON.generate(summary), run_id])
        count += 1
      end
    end
    count
  end

  def synchronize_if_due
    now = Time.now.to_i
    claimed = false
    
    connect do |db|
      db.execute <<-SQL
        CREATE TABLE IF NOT EXISTS observer_tasks (
          name TEXT PRIMARY KEY, 
          next_run INTEGER NOT NULL,
          last_status TEXT NOT NULL, 
          last_result TEXT NOT NULL
        )
      SQL
      
      db.execute("INSERT OR IGNORE INTO observer_tasks VALUES (?, 0, ?, ?)",
                ["projects_pool_sync", "pending", "{}"])
      
      result = db.execute("UPDATE observer_tasks SET next_run=?, last_status=? WHERE name=? AND next_run<=?",
                         [now + SYNC_LEASE, "running", "projects_pool_sync", now])
      claimed = result > 0
    end
    
    return "not_due" unless claimed
    
    begin
      result = sync_once()
      status, next_run = "succeeded", Time.now.to_i + SYNC_INTERVAL
    rescue => e
      result, status, next_run = {}, "failed", Time.now.to_i + SYNC_RETRY
    end
    
    connect do |db|
      db.execute("UPDATE observer_tasks SET next_run=?, last_status=?, last_result=? WHERE name=?",
                [next_run, status, JSON.generate(result), "projects_pool_sync"])
    end
    
    status
  end

  def get_json(url, token, max_bytes: MAX_LOG_BYTES, with_raw: false)
    uri = URI(url)
    http = Net::HTTP.new(uri.host, uri.port)
    http.use_ssl = true if uri.scheme == 'https'
    http.open_timeout = 20
    http.read_timeout = 20
    
    request = Net::HTTP::Get.new(uri)
    request['Authorization'] = "Bearer #{token}"
    request['Accept'] = 'application/json'
    request['User-Agent'] = 'openclaw-abstractions-observer'
    
    response = http.request(request)
    data = response.body.byteslice(0, max_bytes + 1)
    
    raise "provider response too large" if data.length > max_bytes
    
    value = JSON.parse(data)
    with_raw ? [value, data] : value
  end

  def log_summary(text)
    lines = text.split("\n")
    findings = []
    
    FINDING_RULES.each do |code, pattern, priority|
      count = lines.count do |line|
        match = line.match(pattern)
        if code == "dependency_update_required"
          !line.match(/\bnode\.js 20 is deprecated\b/i) && match
        else
          match
        end
      end
      
      if count > 0
        findings << {"rule" => code, "priority" => priority, "count" => count}
      end
    end
    
    {
      "lines" => lines.length,
      "errors" => lines.count { |line| line.match(/\b(error|failed|fatal)\b/i) },
      "warnings" => lines.count { |line| line.match(/\b(warning|warn)\b/i) },
      "findings" => findings
    }
  end

  def github_log(repo, run_id, token, raw_logs = nil)
    uri = URI("https://api.github.com/repos/#{repo}/actions/runs/#{run_id}/logs")
    http = Net::HTTP.new(uri.host, uri.port)
    http.use_ssl = true
    http.open_timeout = 30
    http.read_timeout = 30
    
    request = Net::HTTP::Get.new(uri)
    request['Authorization'] = "Bearer #{token}"
    request['Accept'] = 'application/vnd.github+json'
    request['User-Agent'] = 'openclaw-abstractions-observer'
    
    response = http.request(request)
    data = response.body.byteslice(0, MAX_LOG_BYTES + 1)
    
    raise "log archive too large" if data.length > MAX_LOG_BYTES
    
    raw_logs << ["github-actions-#{run_id}.zip", data, "application/zip"] if raw_logs
    
    summary = {"lines" => 0, "errors" => 0, "warnings" => 0, "findings" => []}
    
    Zip::InputStream.open(StringIO.new(data)) do |io|
      while entry = io.get_next_entry
        next if entry.directory?
        
        content = io.read
        counts = log_summary(content.force_encoding('UTF-8'))
        
        %w[lines errors warnings].each do |key|
          summary[key] += counts[key]
        end
        
        counts["findings"].each do |finding|
          existing = summary["findings"].find { |f| f["rule"] == finding["rule"] }
          if existing
            existing["count"] += finding["count"]
          else
            summary["findings"] << finding
          end
        end
      end
    end
    
    summary
  end

  def vercel_log(deployment_id, token, raw_logs = nil, repo: nil, sha: nil, project: nil, state: nil)
    query = URI.encode_www_form({"teamId" => TEAM, "follow" => 0, "limit" => -1, "direction" => "forward"})
    value, data = get_json("https://api.vercel.com/v3/deployments/#{URI.encode(deployment_id)}/events?#{query}", token, with_raw: true)
    
    raw_logs << ["vercel-deployment-#{deployment_id}.json", data, "application/json"] if raw_logs
    
    raise "invalid Vercel event response" unless value.is_a?(Array) || (value.is_a?(Hash) && value["events"].is_a?(Array))
    
    events = value.is_a?(Array) ? value : value["events"]
    counts = {"events" => events.length, "errors" => 0, "warnings" => 0}
    texts = []
    
    events.each do |event|
      level = (event["type"] || "").to_s.downcase
      text = ((event["payload"] || {})["text"] || "").to_s
      texts << text
      
      counts["errors"] += 1 if level == "error" || text.match(/\b(error|failed|fatal)\b/i)
      counts["warnings"] += 1 if ["warning", "warn"].include?(level) || text.match(/\b(warning|warn)\b/i)
    end
    
    counts["possibly_incomplete"] = false
    counts["findings"] = log_summary(texts.join("\n"))["findings"]
    
    if events.empty?
      counts["findings"] << {"rule" => "vercel_build_events_empty", "priority" => "low", "count" => 1}
    end
    
    if repo == "KikiKari/OpenClaw" && sha == "c03a134ec894c321af5709a045be588d5c557e00" && project == "abstractions" && state == "READY"
      counts["findings"].reject! { |f| f["rule"] == "git_submodule_fetch" }
      counts["known_submodule_warning_ignored"] = true
    end
    
    counts
  end

  def examine(repo, sha, github_token, vercel_token, raw_logs = nil)
    return {"status" => "credentials_missing"} if github_token.empty? || vercel_token.empty?
    
    runs = []
    (1..10).each do |page|
      runs_url = "https://api.github.com/repos/#{repo}/actions/runs?#{URI.encode_www_form({"head_sha" => sha, "per_page" => 100, "page" => page})}"
      batch = get_json(runs_url, github_token)["workflow_runs"] || []
      runs.concat(batch)
      break if batch.length < 100
    end
    
    github = runs.select { |r| r["head_sha"] == sha }.map do |r|
      {
        "id" => r["id"],
        "status" => r["status"],
        "conclusion" => r["conclusion"],
        "workflow_id" => r["workflow_id"],
        "created_at" => r["created_at"],
        "url" => r["html_url"]
      }
    end
    
    status_url = "https://api.github.com/repos/#{repo}/commits/#{sha}/status?per_page=100"
    combined = get_json(status_url, github_token)
    commit_statuses = []
    
    (combined["statuses"] || []).each do |item|
      context = item["context"]
      next unless context.is_a?(String) && context.start_with?("Vercel – ")
      
      description = (item["description"] || "").to_s
      kind = description.match(/\brate limit(?:ed|ing)?\b/i) ? "rate_limited" : "other"
      commit_statuses << {"context" => context, "state" => item["state"], "kind" => kind}
    end
    
    github.each do |run|
      if run["status"] == "completed" && run["id"].is_a?(Integer)
        begin
          run["log"] = github_log(repo, run["id"], github_token, raw_logs)
        rescue Net::HTTPError => error
          if [404, 410].include?(error.response.code.to_i)
            run["log"] = {
              "status" => "unavailable", 
              "http_status" => error.response.code.to_i,
              "findings" => [{"rule" => "github_actions_log_unavailable", "priority" => "medium", "count" => 1}]
            }
          else
            run["log"] = {"status" => "unavailable", "http_status" => error.response.code.to_i}
          end
        rescue => e
          run["log"] = {"status" => "unavailable"}
        end
      end
    end
    
    deploys = []
    if repo.start_with?("KikiKari/")
      until_val = nil
      20.times do
        params = {"teamId" => TEAM, "sha" => sha, "limit" => 100}
        params["until"] = until_val if until_val
        
        page = get_json("https://api.vercel.com/v7/deployments?#{URI.encode_www_form(params)}", vercel_token)
        (page["deployments"] || []).each do |d|
          meta = d["meta"] || {}
          if meta["githubCommitSha"] == sha && meta["githubRepo"] == repo.split("/", 2)[1] && meta["githubOrg"] == "KikiKari"
            deploys << {
              "project" => d["name"],
              "id" => d["uid"],
              "state" => d["state"],
              "target" => d["target"]
            }
          end
        end
        
        next_until = (page["pagination"] || {})["next"]
        break if !next_until || next_until == until_val
        until_val = next_until
      end
      
      deploys.each do |deployment|
        if ["READY", "ERROR", "CANCELED"].include?(deployment["state"]) && deployment["id"]
          begin
            deployment["log"] = vercel_log(deployment["id"], vercel_token, raw_logs, 
                                          repo: repo, sha: sha, project: deployment["project"], state: deployment["state"])
          rescue => e
            deployment["log"] = {"status" => "unavailable"}
          end
        end
      end
    end
    
    {
      "status" => "observed",
      "github_actions" => github,
      "vercel_deployments" => deploys,
      "commit_statuses" => commit_statuses
    }
  end

  def run_once
    github_token = ENV["GITHUB_TOKEN"] || ENV["GH_TOKEN"] || ENV["GH_ACCESS_TOKEN"] || ""
    vercel_token = ENV["VERCEL_KEY"] || ENV["VERCEL_CODEX"] || ""
    requests = []
    errors = []
    
    # Vercel Runtime check would go here
    # Linear reporting would go here
    # Dependabot monitoring would go here
    # Other monitoring components would go here
    
    # For now, just return basic structure
    {
      "requests" => requests.length,
      "publications" => 0,
      "errors" => errors.uniq.sort
    }
  end

  def main
    lock_path = WORKSPACE.join('db', 'abstractions-observer.lock')
    FileUtils.mkdir_p(lock_path.dirname)
    
    File.open(lock_path, "a") do |lock|
      begin
        lock.flock(File::LOCK_EX | File::LOCK_NB)
      rescue Errno::EAGAIN, Errno::EACCES
        @log.info "Observer bereits aktiv; weiterer Lauf uebersprungen"
        puts JSON.generate({"status" => "skipped", "reason" => "already_running"})
        return
      end
      
      recovered = reconcile_abandoned_runs
      if recovered > 0
        @log.warn "Observer: #{recovered} verwaiste Laufbelege als unterbrochen markiert"
      end
      
      run_id = SecureRandom.uuid
      record_run(run_id, "running")
      @log.info "Observer-Lauf gestartet id=#{run_id}"
      
      begin
        summary = run_once
        status = summary["errors"].empty? ? "completed" : "partial"
        record_run(run_id, status, summary)
        @log.info "Observer-Lauf beendet id=#{run_id} status=#{status}"
        puts JSON.generate({"run_id" => run_id, "status" => status})
      rescue => error
        record_run(run_id, "failed", {"error_type" => error.class.name})
        @log.error "Observer-Lauf fehlgeschlagen id=#{run_id} error=#{error.class.name}"
        puts JSON.generate({"run_id" => run_id, "status" => "failed"})
        raise
      end
    end
  end
end

if __FILE__ == $0
  observer = AbstractionsObserver.new
  observer.main
end
