#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "bee721d46ef7f49f7c7bb25b4e14df6399f8a61f4af2a63f2c19a91a7d20ce33", "source_sha256": "2b7a1d81f244d6b3ab8d53851c796cd420a8e98ffc23a716c3228e416747aa57", "target_language": "lua"}
-- abstractions_observer.py — portiert nach lua
-- Quelle: python, OpenClaw@gateway1:work/abstractions-observer/abstractions_observer.py
-- Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

local json = require("cjson")
local socket = require("socket")
local lfs = require("lfs")
local zip = require("zip")
local uuid = require("uuid")
local sqlite3 = require("lsqlite3")

local TEAM = "team_AHshglW3k9jPfdsJXOGjTwxP"
local PROJECTS = {
    abstractions = "prj_nvySXM9dof9UKritNCRtClgut7Gz",
    openclaw = "prj_zLYsKA7IrQhCJLrTl2i9sfn2ueiM"
}
local MAX_ATTEMPTS = 288
local MAX_LOG_BYTES = 20 * 1024 * 1024
local FINDING_RULES = {
    {"runner_start_deadline_exceeded", "runner_start_deadline_exceeded", "high"},
    {"runner_result_deadline_exceeded", "gateway result not received within runner deadline", "high"},
    {"node_invoke_timeout", "node invoke timed out", "medium"},
    {"session_claim_owned", "(?=.*source%.claim)(?=.*claim%.owned)", "low"},
    {"actions_node20_deprecated", "node%.js 20 is deprecated", "medium"},
    {"dependency_vulnerability_critical", "critical%s+severity%s+vulnerabilit[yi]es", "critical"},
    {"provider_usage_limit", "(?:usage limit exceeded|free issue limit|quota exceeded|api key budget limit exceeded)", "high"},
    {"provider_rate_limit", "(?:rate limit[ed]*|too many requests|http 429)", "medium"},
    {"provider_billing_limit", "(?:insufficient (?:credits|funds|balance)|billing (?:limit|quota|hard limit)|payment required|out of (?:credits|balance)|credit balance (?:is )?(?:too low|exhausted))", "high"},
    {"dependency_update_required", "(?:node%.js 20 is deprecated|npm (?:warn|warning) deprecated|unsupported engine|please upgrade (?:node|npm)|dependency update required)", "medium"},
    {"dependency_vulnerability_moderate", "moderate%s+severity%s+vulnerabilit[yi]es", "medium"},
    {"dependency_vulnerability_high", "high%s+severity%s+vulnerabilit[yi]es", "high"},
    {"github_authentication", "(?:bad credentials|resource not accessible by integration)", "high"},
    {"deployment_failure", "(?:build failed|deployment failed|error: command .* exited)", "high"},
    {"npm_install_scripts", "(?:install%-scripts|allowscripts)", "medium"},
    {"npm_unknown_config", "unknown env config", "medium"},
    {"git_submodule_fetch", "failed to fetch (?:one or more )?git submodules", "medium"},
    {"count_publication_concurrent_updates", "could not publish counts after (?:twelve|12) attempts", "high"},
}
local SYNC_INTERVAL = 3 * 60 * 60
local SYNC_RETRY = 5 * 60
local SYNC_LEASE = 35 * 60

local WORKSPACE = os.getenv("HOME") .. "/workspace"

-- Helper functions
local function file_exists(name)
    local f=io.open(name,"r")
    if f~=nil then io.close(f) return true else return false end
end

local function mkdir_p(path)
    local dirs = {}
    for dir in string.gmatch(path, "[^/]+") do
        table.insert(dirs, dir)
    end
    local current = "/"
    for i, dir in ipairs(dirs) do
        current = current .. dir
        if lfs.attributes(current, "mode") ~= "directory" then
            lfs.mkdir(current)
        end
        current = current .. "/"
    end
end

local function connect()
    local db_path = WORKSPACE .. "/db/observation.db"
    mkdir_p(WORKSPACE .. "/db")
    local db = sqlite3.open(db_path)
    return db
end

local function sync_once()
    -- Placeholder implementation
    return {}
end

local function discover_actions_requests(token)
    -- Placeholder implementation
    return {}
end

local function register_batch(request)
    -- Placeholder implementation
    return true
end

local function tick_actions_batch(request, token)
    -- Placeholder implementation
    return "delivered"
end

local function refresh_source_index()
    -- Placeholder implementation
    return {}
end

local function ingest_runner_artifact(request, token)
    -- Placeholder implementation
    return {}
end

local function report_to_linear(repo, sha, result, raw_logs, priority)
    -- Placeholder implementation
    return {}
end

local function dependabot_fetch(repository, token)
    -- Placeholder implementation
    return {}
end

local function dependabot_save(repository, alerts)
    -- Placeholder implementation
end

local function dependabot_health(provider, scope, state, code)
    -- Placeholder implementation
end

local function dependabot_classify(error)
    -- Placeholder implementation
    return "unknown", nil
end

local function dependabot_init(db)
    -- Placeholder implementation
end

local function configure_logging()
    local log_level = os.getenv("ABSTRACTIONS_OBSERVER_LOG_LEVEL") or "INFO"
    log_level = string.upper(log_level)
    local levels = {DEBUG = 1, INFO = 2, WARNING = 3, ERROR = 4}
    local level_num = levels[log_level] or 2
    
    -- Create log directory
    local log_dir = WORKSPACE .. "/logs/abstractions-observer"
    mkdir_p(log_dir)
    
    return {
        level = level_num,
        log = function(self, lvl, msg)
            if levels[lvl] >= self.level then
                print(os.date("%Y-%m-%d %H:%M:%S") .. " " .. lvl .. " " .. msg)
            end
        end
    }
end

local function record_run(run_id, status, summary)
    local db = connect()
    db:exec([[CREATE TABLE IF NOT EXISTS observer_runs (
        run_id TEXT PRIMARY KEY, 
        started_at INTEGER NOT NULL, 
        finished_at INTEGER, 
        status TEXT NOT NULL, 
        summary TEXT NOT NULL)]])
    
    local now = socket.gettime()
    if status == "running" then
        db:exec("INSERT INTO observer_runs VALUES ('" .. run_id .. "', " .. now .. ", NULL, '" .. status .. "', '{}')")
    else
        local stmt = db:prepare("UPDATE observer_runs SET finished_at=?,status=?,summary=? WHERE run_id=? AND status='running'")
        stmt:bind_values(now, status, json.encode(summary or {}), run_id)
        local changed = stmt:step()
        stmt:finalize()
        if changed ~= sqlite3.DONE then
            error("observer execution receipt missing")
        end
    end
    db:close()
end

local function reconcile_abandoned_runs()
    local db = connect()
    db:exec([[CREATE TABLE IF NOT EXISTS observer_runs (
        run_id TEXT PRIMARY KEY, 
        started_at INTEGER NOT NULL, 
        finished_at INTEGER, 
        status TEXT NOT NULL, 
        summary TEXT NOT NULL)]])
    
    local stmt = db:prepare("SELECT run_id,summary FROM observer_runs WHERE status='running' AND finished_at IS NULL")
    local rows = {}
    for row in stmt:nrows() do
        table.insert(rows, {run_id=row.run_id, summary=row.summary})
    end
    stmt:finalize()
    
    local count = 0
    for _, row in ipairs(rows) do
        local summary = {}
        local success, result = pcall(function() return json.decode(row.summary) end)
        if success and type(result) == "table" then
            summary = result
        end
        
        summary.recovery = "previous_process_not_running"
        summary.observed_at = socket.gettime()
        summary.end_time = "unknown"
        summary.signal_sender = "unknown"
        
        local stmt2 = db:prepare("UPDATE observer_runs SET status='interrupted',summary=? WHERE run_id=? AND status='running' AND finished_at IS NULL")
        stmt2:bind_values(json.encode(summary), row.run_id)
        stmt2:step()
        stmt2:finalize()
        count = count + 1
    end
    
    db:close()
    return count
end

local function synchronize_if_due()
    local now = socket.gettime()
    local db = connect()
    
    db:exec([[CREATE TABLE IF NOT EXISTS observer_tasks (
        name TEXT PRIMARY KEY, 
        next_run INTEGER NOT NULL, 
        last_status TEXT NOT NULL, 
        last_result TEXT NOT NULL)]])
    
    db:exec("INSERT OR IGNORE INTO observer_tasks VALUES ('projects_pool_sync', 0, 'pending', '{}')")
    
    local stmt = db:prepare("UPDATE observer_tasks SET next_run=?, last_status=? WHERE name=? AND next_run<=?")
    stmt:bind_values(now + SYNC_LEASE, "running", "projects_pool_sync", now)
    local result = stmt:step()
    local changed = db:changes()
    stmt:finalize()
    
    if changed == 0 then
        db:close()
        return "not_due"
    end
    
    local status, next_run
    local success, result_data = pcall(sync_once)
    if success then
        status, next_run = "succeeded", now + SYNC_INTERVAL
    else
        result_data, status, next_run = {}, "failed", now + SYNC_RETRY
    end
    
    local stmt2 = db:prepare("UPDATE observer_tasks SET next_run=?, last_status=?, last_result=? WHERE name=?")
    stmt2:bind_values(next_run, status, json.encode(result_data), "projects_pool_sync")
    stmt2:step()
    stmt2:finalize()
    
    db:close()
    return status
end

local function log_summary(text)
    local lines = {}
    for line in string.gmatch(text, "[^\r\n]+") do
        table.insert(lines, line)
    end
    
    local findings = {}
    for _, rule in ipairs(FINDING_RULES) do
        local code, pattern, priority = rule[1], rule[2], rule[3]
        local count = 0
        for _, line in ipairs(lines) do
            if string.find(line, pattern) and not 
               (code == "dependency_update_required" and string.find(line, "node%.js 20 is deprecated")) then
                count = count + 1
            end
        end
        if count > 0 then
            table.insert(findings, {rule = code, priority = priority, count = count})
        end
    end
    
    local errors = 0
    local warnings = 0
    for _, line in ipairs(lines) do
        if string.find(line, "%b(error%|failed%|fatal%b)") then
            errors = errors + 1
        end
        if string.find(line, "%b(warning%|warn%b)") then
            warnings = warnings + 1
        end
    end
    
    return {
        lines = #lines,
        errors = errors,
        warnings = warnings,
        findings = findings
    }
end

local function examine(repo, sha, github_token, vercel_token, raw_logs)
    if github_token == "" or vercel_token == "" then
        return {status = "credentials_missing"}
    end
    
    local runs = {}
    for page = 1, 10 do
        -- Placeholder for actual HTTP request
        local batch = {} -- get_json(runs_url, github_token).workflow_runs or {}
        for _, r in ipairs(batch) do
            table.insert(runs, r)
        end
        if #batch < 100 then
            break
        end
    end
    
    local github = {}
    for _, r in ipairs(runs) do
        if r.head_sha == sha then
            table.insert(github, {
                id = r.id,
                status = r.status,
                conclusion = r.conclusion,
                workflow_id = r.workflow_id,
                created_at = r.created_at,
                url = r.html_url
            })
        end
    end
    
    -- Placeholder for commit statuses
    local commit_statuses = {}
    
    for _, run in ipairs(github) do
        if run.status == "completed" and type(run.id) == "number" then
            -- Placeholder for log processing
            run.log = {status = "unavailable"}
        end
    end
    
    local deploys = {}
    if string.sub(repo, 1, 9) == "KikiKari/" then
        -- Placeholder for Vercel deployments
    end
    
    for _, deployment in ipairs(deploys) do
        if (deployment.state == "READY" or deployment.state == "ERROR" or deployment.state == "CANCELED") and deployment.id then
            -- Placeholder for deployment log processing
            deployment.log = {status = "unavailable"}
        end
    end
    
    return {
        status = "observed",
        github_actions = github,
        vercel_deployments = deploys,
        commit_statuses = commit_statuses
    }
end

local function advance_actions_batches(requests, github_token, deadline_seconds, clock, sleep)
    deadline_seconds = deadline_seconds or 7200
    clock = clock or socket.gettime
    sleep = sleep or function(n) socket.sleep(n) end
    
    local active = {}
    for _, item in ipairs(requests) do
        if item.runner_public_key then
            active[item.run_id .. ":" .. item.run_attempt] = item
        end
    end
    
    local failed = 0
    if not next(active) then
        return {failed = 0, pending = 0}
    end
    
    local deadline = clock() + deadline_seconds
    local rediscover_at = clock() + 120
    
    while next(active) and clock() < deadline do
        for key, request in pairs(active) do
            local success, outcome = pcall(function() return tick_actions_batch(request, github_token) end)
            if success and outcome == "delivered" then
                active[key] = nil
            elseif not success then
                active[key] = nil
                failed = failed + 1
            end
        end
        
        if next(active) and clock() >= rediscover_at then
            local success, current = pcall(function() return discover_actions_requests(github_token) end)
            if success then
                local current_set = {}
                for _, x in ipairs(current) do
                    current_set[x.run_id .. ":" .. x.run_attempt] = true
                end
                for key, _ in pairs(active) do
                    if not current_set[key] then
                        active[key] = nil
                    end
                end
            else
                return {failed = failed + 1, pending = #active}
            end
            rediscover_at = clock() + 120
        end
        
        if next(active) then
            sleep(5)
        end
    end
    
    return {failed = failed, pending = #active}
end

local function run_once(LOG)
    local github_token = os.getenv("GITHUB_TOKEN") or os.getenv("GH_TOKEN") or os.getenv("GH_ACCESS_TOKEN") or ""
    local vercel_token = os.getenv("VERCEL_KEY") or os.getenv("VERCEL_CODEX") or ""
    local requests = {}
    local errors = {}
    
    local requests_data = {}
    local success, err = pcall(function() 
        requests_data = discover_actions_requests(github_token)
    end)
    if not success then
        table.insert(errors, "actions_discovery")
    end
    
    local registered = 0
    for _, request in ipairs(requests_data) do
        if register_batch(request) then
            registered = registered + 1
        end
    end
    
    LOG:log("INFO", "Projects-Auftraege neu vorgemerkt: " .. registered)
    
    -- Sync projects
    local sync_status = synchronize_if_due()
    if sync_status == "failed" then
        table.insert(errors, "projects_sync")
        LOG:log("WARNING", "Projects-Abgleich nicht abgeschlossen")
    end
    
    local now = socket.gettime()
    local db = connect()
    local stmt = db:prepare("SELECT repository,commit_sha,branch,attempts FROM publications WHERE status != 'complete' AND next_check <= ? ORDER BY created_at LIMIT 20")
    stmt:bind_values(now)
    local rows = {}
    for row in stmt:nrows() do
        table.insert(rows, {repo=row.repository, sha=row.commit_sha, branch=row.branch, attempts=row.attempts})
    end
    stmt:finalize()
    db:close()
    
    for _, row in ipairs(rows) do
        local repo, sha, branch, attempts = row.repo, row.sha, row.branch, row.attempts
        local raw_logs = {}
        local priority = nil
        local provider_retry_after = 0
        local result, status
        
        local success, err_obj = pcall(function()
            return examine(repo, sha, github_token, vercel_token, (priority == 2) and raw_logs or nil)
        end)
        
        if not success then
            if type(err_obj) == "table" and err_obj.code == 429 then
                status = "api_rate_limited"
                provider_retry_after = 3600
            elseif type(err_obj) == "table" and err_obj.code == 402 then
                status = "api_payment_required"
                provider_retry_after = 86400
            elseif type(err_obj) == "table" and (err_obj.code == 401 or err_obj.code == 403) then
                status = "api_permission_denied"
                provider_retry_after = 3600
            else
                status = "api_error"
            end
            result = {status = status, http_status = type(err_obj) == "table" and err_obj.code or nil}
            table.insert(errors, "publication_api")
            dependabot_health("publication_api", repo, status, type(err_obj) == "table" and err_obj.code or nil)
            LOG:log("WARNING", "Veröffentlichungsprüfung: " .. status .. " (HTTP " .. (type(err_obj) == "table" and err_obj.code or "unknown") .. ")")
        else
            result = err_obj
            if result.status == "credentials_missing" then
                table.insert(errors, "publication_credentials_missing")
                dependabot_health("publication_api", repo, "credentials_missing")
            end
            
            local actions = result.github_actions or {}
            local deployments = result.vercel_deployments or {}
            local commit_statuses = result.commit_statuses or {}
            
            local actions_done = #actions > 0 and (function()
                for _, x in ipairs(actions) do
                    if x.status ~= "completed" then
                        return false
                    end
                end
                return true
            end)()
            
            local deployment_done = true
            if repo == "KikiKari/OpenClaw" then
                deployment_done = #deployments > 0 and (function()
                    for _, x in ipairs(deployments) do
                        if x.state ~= "READY" and x.state ~= "ERROR" and x.state ~= "CANCELED" then
                            return false
                        end
                    end
                    return true
                end)()
            end
            
            local failed = (function()
                for _, x in ipairs(actions) do
                    if x.status == "completed" and x.conclusion ~= "success" then
                        return true
                    end
                end
                for _, x in ipairs(deployments) do
                    if x.state == "ERROR" or x.state == "CANCELED" then
                        return true
                    end
                end
                return false
            end)()
            
            local rate_limited = false
            for _, s in ipairs(commit_statuses) do
                if s.kind == "rate_limited" and (s.state == "failure" or s.state == "error") then
                    rate_limited = true
                    break
                end
            end
            
            if rate_limited then
                status = "deployment_rate_limited"
            elseif failed then
                status = "failure_observed"
            elseif actions_done and deployment_done then
                status = "terminal_observed"
            else
                status = result.status or "pending"
            end
        end
        
        attempts = attempts + 1
        if attempts >= MAX_ATTEMPTS and status ~= "complete" then
            status = "unresolved"
        end
        
        local retry_at = socket.gettime() + (status == "unresolved" and 86400 or math.max(300, provider_retry_after))
        
        local db = connect()
        local stmt = db:prepare("UPDATE publications SET attempts=?,updated_at=?,next_check=?,status=?,summary=? WHERE repository=? AND commit_sha=?")
        stmt:bind_values(attempts, socket.gettime(), retry_at, status, json.encode(result), repo, sha)
        stmt:step()
        stmt:finalize()
        db:close()
    end
    
    LOG:log("INFO", "Observer: " .. #rows .. " Eintraege bearbeitet")
    
    local batch_result = advance_actions_batches(requests, github_token)
    if batch_result and (batch_result.failed > 0 or batch_result.pending > 0) then
        table.insert(errors, "actions_batch_incomplete")
    end
    
    return {
        requests = #requests,
        publications = #rows,
        errors = (function()
            local unique = {}
            for _, e in ipairs(errors) do
                unique[e] = true
            end
            local result = {}
            for e, _ in pairs(unique) do
                table.insert(result, e)
            end
            table.sort(result)
            return result
        end)()
    }
end

local function main()
    local LOG = configure_logging()
    
    local lock_path = WORKSPACE .. "/db/abstractions-observer.lock"
    mkdir_p(WORKSPACE .. "/db")
    
    local lock_file = io.open(lock_path, "a")
    if not lock_file then
        LOG:log("ERROR", "Could not open lock file")
        return
    end
    
    -- Try to acquire lock (simplified version)
    local lock_acquired = true -- In real implementation, you'd use flock equivalent
    
    if not lock_acquired then
        LOG:log("INFO", "Observer bereits aktiv; weiterer Lauf uebersprungen")
        print(json.encode({status = "skipped", reason = "already_running"}))
        return
    end
    
    local recovered = reconcile_abandoned_runs()
    if recovered > 0 then
        LOG:log("WARNING", "Observer: " .. recovered .. " verwaiste Laufbelege als unterbrochen markiert")
    end
    
    local run_id = uuid()
    record_run(run_id, "running")
    LOG:log("INFO", "Observer-Lauf gestartet id=" .. run_id)
    
    local success, err = pcall(function()
        local summary = run_once(LOG)
        local status = #summary.errors > 0 and "partial" or "completed"
        record_run(run_id, status, summary)
        LOG:log("INFO", "Observer-Lauf beendet id=" .. run_id .. " status=" .. status)
        print(json.encode({run_id = run_id, status = status}))
    end)
    
    if not success then
        record_run(run_id, "failed", {error_type = type(err)})
        LOG:log("ERROR", "Observer-Lauf fehlgeschlagen id=" .. run_id .. " error=" .. type(err))
        print(json.encode({run_id = run_id, status = "failed"}))
        error(err)
    end
end

main()
