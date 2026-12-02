-- abstraction-provenance: {"artifact_sha256": "f20aa50971a6a8b532b5d8dfea6f27a03778c60db19459e317bb9ede6119c68a", "source_sha256": "fbc9b14bbbce757360e6c05c67a411915546ad6a7c5efed935526475c756207b", "target_language": "lua"}
-- batch_state.py — portiert nach lua
-- Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_state.py
-- Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

-- Durable gateway-side batch and per-attempt records for Actions requests.
--
-- This module does not submit jobs or publish their results. A submitted attempt
-- is never automatically claimed for execution again after process interruption.

local sqlite3 = require("lsqlite3")
local json = require("dkjson")
local sha256 = require("sha256")

local function connect()
    -- Placeholder: Replace with actual connection logic from observation_queue
    -- For now, assume it returns a database connection object
    -- This is a stub; actual implementation depends on observation_queue.lua
    error("connect() must be implemented in observation_queue.lua")
end

local function initialize(db)
    db:exec([[
        CREATE TABLE IF NOT EXISTS actions_batches (
            run_id INTEGER NOT NULL,
            run_attempt INTEGER NOT NULL,
            workflow_sha TEXT NOT NULL,
            artifact_id INTEGER NOT NULL,
            request_json TEXT NOT NULL,
            request_sha256 TEXT NOT NULL,
            created_at INTEGER NOT NULL,
            updated_at INTEGER NOT NULL,
            PRIMARY KEY (run_id, run_attempt)
        )
    ]])
    db:exec([[
        CREATE TABLE IF NOT EXISTS actions_batch_jobs (
            run_id INTEGER NOT NULL,
            run_attempt INTEGER NOT NULL,
            job_id TEXT NOT NULL,
            attempt_id TEXT NOT NULL,
            request_json TEXT NOT NULL,
            request_sha256 TEXT NOT NULL,
            status TEXT NOT NULL,
            result_json TEXT,
            updated_at INTEGER NOT NULL,
            PRIMARY KEY (run_id, run_attempt, job_id),
            UNIQUE (attempt_id)
        )
    ]])
    db:exec([[
        CREATE TABLE IF NOT EXISTS actions_batch_releases (
            run_id INTEGER NOT NULL,
            run_attempt INTEGER NOT NULL,
            job_id TEXT NOT NULL,
            attempt_id TEXT NOT NULL,
            released_at INTEGER NOT NULL,
            PRIMARY KEY (run_id, run_attempt, job_id)
        )
    ]])
end

local function canonical(value)
    local text = json.encode(value, { indent = false, keyorder = function(t) return t end })
    -- Remove spaces and normalize separators to match Python's json.dumps(..., separators=(",", ":"))
    text = text:gsub("%s+", "")
    local digest = sha256(text)
    return text, digest
end

local function register_batch(manifest)
    local payload, digest = canonical(manifest)
    local now = os.time()
    local db = connect()
    db:exec("BEGIN IMMEDIATE")
    local success, row = pcall(function()
        return db:execute("SELECT request_sha256 FROM actions_batches WHERE run_id=? AND run_attempt=?", {
            manifest.run_id, manifest.run_attempt
        }):fetch()
    end)
    if not success then
        db:exec("ROLLBACK")
        db:close()
        error("Database error in register_batch: " .. row)
    end
    if row then
        if row[1] ~= digest then
            db:exec("ROLLBACK")
            db:close()
            error("conflicting batch for workflow attempt")
        end
        db:exec("ROLLBACK")
        db:close()
        return false
    end
    db:execute("INSERT INTO actions_batches VALUES (?,?,?,?,?,?,?,?)", {
        manifest.run_id, manifest.run_attempt, manifest.workflow_sha,
        manifest.artifact_id, payload, digest, now, now
    })
    db:exec("COMMIT")
    db:close()
    return true
end

local function register_job(run_id, run_attempt, job)
    if type(job) ~= "table" or type(job.job_id) ~= "string" or type(job.attempt_id) ~= "string" then
        error("job and attempt identity required")
    end
    local payload, digest = canonical(job)
    local now = os.time()
    local db = connect()
    db:exec("BEGIN IMMEDIATE")
    local has_batch = db:execute("SELECT 1 FROM actions_batches WHERE run_id=? AND run_attempt=?", { run_id, run_attempt }):fetch() ~= nil
    if not has_batch then
        db:exec("ROLLBACK")
        db:close()
        error("batch not registered")
    end
    local row = db:execute("SELECT request_sha256 FROM actions_batch_jobs WHERE run_id=? AND run_attempt=? AND job_id=?", {
        run_id, run_attempt, job.job_id
    }):fetch()
    if row then
        if row[1] ~= digest then
            db:exec("ROLLBACK")
            db:close()
            error("conflicting job identity")
        end
        db:exec("ROLLBACK")
        db:close()
        return false
    end
    db:execute("INSERT INTO actions_batch_jobs VALUES (?,?,?,?,?,?,?,NULL,?)", {
        run_id, run_attempt, job.job_id, job.attempt_id, payload, digest, "pending", now
    })
    db:exec("COMMIT")
    db:close()
    return true
end

local function register_excluded(run_id, run_attempt, job)
    local excluded_reasons = {
        source_contains_credentials = true,
        source_too_large = true,
        source_invalid_utf8 = true,
        source_target_ineligible = true,
        source_empty = true
    }
    if not excluded_reasons[job.excluded_reason] or type(job.job_id) ~= "string" or type(job.attempt_id) ~= "string" then
        error("invalid pre-submission exclusion")
    end
    local payload, digest = canonical(job)
    local now = os.time()
    local db = connect()
    db:exec("BEGIN IMMEDIATE")
    local has_batch = db:execute("SELECT 1 FROM actions_batches WHERE run_id=? AND run_attempt=?", { run_id, run_attempt }):fetch() ~= nil
    if not has_batch then
        db:exec("ROLLBACK")
        db:close()
        error("batch not registered")
    end
    local existing = db:execute("SELECT request_sha256,status FROM actions_batch_jobs WHERE run_id=? AND run_attempt=? AND job_id=?", {
        run_id, run_attempt, job.job_id
    }):fetch()
    if existing then
        if existing[1] ~= digest or existing[2] ~= "failed" then
            db:exec("ROLLBACK")
            db:close()
            error("conflicting excluded job")
        end
    else
        db:execute("INSERT INTO actions_batch_jobs VALUES (?,?,?,?,?,?,?,NULL,?)", {
            run_id, run_attempt, job.job_id, job.attempt_id, payload, digest, "failed", now
        })
    end
    db:execute("INSERT OR IGNORE INTO actions_batch_releases VALUES (?,?,?,?,?)", {
        run_id, run_attempt, job.job_id, job.attempt_id, now
    })
    db:exec("COMMIT")
    db:close()
end

local function claim_job(run_id, run_attempt, job_id)
    local db = connect()
    db:exec("BEGIN IMMEDIATE")
    local changed = db:execute("UPDATE actions_batch_jobs SET status='submitted', updated_at=? WHERE run_id=? AND run_attempt=? AND job_id=? AND status='pending'", {
        os.time(), run_id, run_attempt, job_id
    }):changes()
    if changed == 0 then
        db:exec("ROLLBACK")
        db:close()
        return nil
    end
    local row = db:execute("SELECT request_json FROM actions_batch_jobs WHERE run_id=? AND run_attempt=? AND job_id=?", {
        run_id, run_attempt, job_id
    }):fetch()
    db:exec("COMMIT")
    db:close()
    if not row then
        return nil
    end
    local ok, job = pcall(function()
        return json.decode(row[1])
    end)
    if not ok then
        error("Failed to decode job JSON: " .. job)
    end
    return job
end

local function get_job(run_id, run_attempt, job_id)
    local db = connect()
    local row = db:execute([[
        SELECT status, request_json, result_json,
               EXISTS (
                   SELECT 1 FROM actions_batch_releases r
                   WHERE r.run_id = j.run_id
                     AND r.run_attempt = j.run_attempt
                     AND r.job_id = j.job_id
                     AND r.attempt_id = j.attempt_id
               )
        FROM actions_batch_jobs j
        WHERE run_id=? AND run_attempt=? AND job_id=?
    ]], { run_id, run_attempt, job_id }):fetch()
    db:close()
    if not row then
        return nil
    end
    local ok1, job = pcall(function()
        return json.decode(row[2])
    end)
    if not ok1 then
        error("Failed to decode job JSON in get_job: " .. job)
    end
    local result = nil
    if row[3] then
        local ok2, res = pcall(function()
            return json.decode(row[3])
        end)
        if not ok2 then
            error("Failed to decode result JSON in get_job: " .. res)
        end
        result = res
    end
    return {
        status = row[1],
        job = job,
        result = result,
        released = row[4] == 1
    }
end

local function record_release(run_id, run_attempt, job_id, attempt_id)
    local db = connect()
    db:exec("BEGIN IMMEDIATE")
    local row = db:execute("SELECT status,attempt_id FROM actions_batch_jobs WHERE run_id=? AND run_attempt=? AND job_id=?", {
        run_id, run_attempt, job_id
    }):fetch()
    if not row or (row[1] ~= "completed" and row[1] ~= "failed") or row[2] ~= attempt_id then
        db:exec("ROLLBACK")
        db:close()
        error("release does not match terminal attempt")
    end
    db:execute("INSERT OR IGNORE INTO actions_batch_releases VALUES (?,?,?,?,?)", {
        run_id, run_attempt, job_id, attempt_id, os.time()
    })
    db:exec("COMMIT")
    db:close()
end

local function record_outcome(run_id, run_attempt, job_id, attempt_id, status, result)
    local valid_statuses = {
        completed = true,
        failed = true,
        unknown = true
    }
    if not valid_statuses[status] then
        error("invalid terminal status")
    end
    if status == "completed" and type(result) ~= "table" then
        error("completed attempt requires a result")
    end
    if status ~= "completed" and result ~= nil then
        error("only completed attempts have results")
    end
    local serialized = nil
    if result ~= nil then
        serialized = canonical(result)[1]
    end
    local db = connect()
    db:exec("BEGIN IMMEDIATE")
    local row = db:execute("SELECT status,result_json,request_json FROM actions_batch_jobs WHERE run_id=? AND run_attempt=? AND job_id=? AND attempt_id=?", {
        run_id, run_attempt, job_id, attempt_id
    }):fetch()
    if not row then
        db:exec("ROLLBACK")
        db:close()
        error("unknown attempt")
    end
    if row[1] == status and row[2] == serialized then
        db:exec("ROLLBACK")
        db:close()
        return false
    end
    if row[1] ~= "submitted" and row[1] ~= "unknown" then
        db:exec("ROLLBACK")
        db:close()
        error("invalid attempt transition")
    end
    if row[1] == "unknown" and status ~= "unknown" then
        db:exec("ROLLBACK")
        db:close()
        error("invalid attempt transition")
    end
    if status == "completed" then
        local ok, original = pcall(function()
            return json.decode(row[3])
        end)
        if not ok then
            db:exec("ROLLBACK")
            db:close()
            error("Failed to decode original job JSON in record_outcome: " .. original)
        end
        if result.status ~= "ok" or type(result.code) ~= "string" or result.code:match("^%s*$") then
            db:exec("ROLLBACK")
            db:close()
            error("result does not match submitted job")
        end
        for _, key in ipairs({ "job_id", "selected_node", "target_language" }) do
            if result[key] ~= original[key] then
                db:exec("ROLLBACK")
                db:close()
                error("result does not match submitted job")
            end
        end
    end
    db:execute("UPDATE actions_batch_jobs SET status=?,result_json=?,updated_at=? WHERE run_id=? AND run_attempt=? AND job_id=? AND attempt_id=?", {
        status, serialized, os.time(), run_id, run_attempt, job_id, attempt_id
    })
    db:exec("COMMIT")
    db:close()
    return true
end

local function reassign_pending(run_id, run_attempt, job_id, node, device_id)
    if type(node) ~= "string" or node == "" or type(device_id) ~= "string" or device_id == "" then
        error('invalid node identity')
    end
    local db = connect()
    db:exec("BEGIN IMMEDIATE")
    local row = db:execute("SELECT status,request_json,request_sha256 FROM actions_batch_jobs WHERE run_id=? AND run_attempt=? AND job_id=?", {
        run_id, run_attempt, job_id
    }):fetch()
    if not row or row[1] ~= "pending" then
        db:exec("ROLLBACK")
        db:close()
        return nil
    end
    local ok1, job = pcall(function()
        return json.decode(row[2])
    end)
    if not ok1 then
        db:exec("ROLLBACK")
        db:close()
        error("Failed to decode job JSON in reassign_pending: " .. job)
    end
    local _, digest = canonical(job)
    if digest ~= row[3] then
        db:exec("ROLLBACK")
        db:close()
        error("persisted job integrity mismatch")
    end
    job.selected_node = node
    job.selected_device_id = device_id
    local payload, digest = canonical(job)
    local changed = db:execute("UPDATE actions_batch_jobs SET request_json=?,request_sha256=?,updated_at=? WHERE run_id=? AND run_attempt=? AND job_id=? AND status=? AND request_sha256=?", {
        payload, digest, os.time(), run_id, run_attempt, job_id, "pending", row[3]
    }):changes()
    db:exec("COMMIT")
    db:close()
    if changed == 1 then
        return job
    else
        return nil
    end
end

return {
    initialize = initialize,
    register_batch = register_batch,
    register_job = register_job,
    register_excluded = register_excluded,
    claim_job = claim_job,
    get_job = get_job,
    record_release = record_release,
    record_outcome = record_outcome,
    reassign_pending = reassign_pending
}
