#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "b9ad558e6a7f76345f43e7a1ed1d883ab9d4c8d89ae28c1f8ffa73ec102df117", "source_sha256": "fbc9b14bbbce757360e6c05c67a411915546ad6a7c5efed935526475c756207b", "target_language": "ruby"}
# batch_state.py — portiert nach ruby
# Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_state.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# Durable gateway-side batch and per-attempt records for Actions requests.
#
# This module does not submit jobs or publish their results. A submitted attempt
# is never automatically claimed for execution again after process interruption.

require 'digest'
require 'json'
require 'sqlite3'
require 'time'

# Connect to the observation queue database
def connect
  SQLite3::Database.new('observation_queue.db')
end

# Initialize the database tables
def initialize_db(db)
  db.execute <<-SQL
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
  SQL

  db.execute <<-SQL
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
  SQL

  db.execute <<-SQL
    CREATE TABLE IF NOT EXISTS actions_batch_releases (
      run_id INTEGER NOT NULL,
      run_attempt INTEGER NOT NULL,
      job_id TEXT NOT NULL,
      attempt_id TEXT NOT NULL,
      released_at INTEGER NOT NULL,
      PRIMARY KEY (run_id, run_attempt, job_id)
    )
  SQL
end

# Create canonical representation of a value
def canonical(value)
  text = JSON.generate(value, ascii_only: false)
  digest = Digest::SHA256.hexdigest(text)
  [text, digest]
end

# Record an already-validated artifact once; mismatched repeats fail
def register_batch(manifest)
  payload, digest = canonical(manifest)
  now = Time.now.to_i

  db = connect
  begin
    db.transaction do
      initialize_db(db)
      
      row = db.execute(
        "SELECT request_sha256 FROM actions_batches WHERE run_id=? AND run_attempt=?",
        [manifest["run_id"], manifest["run_attempt"]]
      ).first
      
      if row
        if row[0] != digest
          raise ValueError, "conflicting batch for workflow attempt"
        end
        return false
      end
      
      db.execute(
        "INSERT INTO actions_batches VALUES (?,?,?,?,?,?,?,?)",
        [
          manifest["run_id"],
          manifest["run_attempt"],
          manifest["workflow_sha"],
          manifest["artifact_id"],
          payload,
          digest,
          now,
          now
        ]
      )
      true
    end
  ensure
    db.close if db
  end
end

# Persist a fully constructed job before any possible node submission
def register_job(run_id, run_attempt, job)
  unless job.is_a?(Hash) && job["job_id"].is_a?(String) && job["attempt_id"].is_a?(String)
    raise ValueError, "job and attempt identity required"
  end
  
  payload, digest = canonical(job)
  now = Time.now.to_i

  db = connect
  begin
    db.transaction do
      initialize_db(db)
      
      unless db.execute(
        "SELECT 1 FROM actions_batches WHERE run_id=? AND run_attempt=?",
        [run_id, run_attempt]
      ).first
        raise ValueError, "batch not registered"
      end
      
      row = db.execute(
        "SELECT request_sha256 FROM actions_batch_jobs WHERE run_id=? AND run_attempt=? AND job_id=?",
        [run_id, run_attempt, job["job_id"]]
      ).first
      
      if row
        if row[0] != digest
          raise ValueError, "conflicting job identity"
        end
        return false
      end
      
      db.execute(
        "INSERT INTO actions_batch_jobs VALUES (?,?,?,?,?,?,?,NULL,?)",
        [
          run_id,
          run_attempt,
          job["job_id"],
          job["attempt_id"],
          payload,
          digest,
          "pending",
          now
        ]
      )
      true
    end
  ensure
    db.close if db
  end
end

# Persist a pre-submission terminal failure with no node cleanup due
def register_excluded(run_id, run_attempt, job)
  valid_reasons = %w[source_contains_credentials source_too_large source_invalid_utf8 source_target_ineligible source_empty]
  unless valid_reasons.include?(job["excluded_reason"]) &&
         job["job_id"].is_a?(String) &&
         job["attempt_id"].is_a?(String)
    raise ValueError, "invalid pre-submission exclusion"
  end
  
  payload, digest = canonical(job)
  now = Time.now.to_i

  db = connect
  begin
    db.transaction do
      initialize_db(db)
      
      unless db.execute(
        "SELECT 1 FROM actions_batches WHERE run_id=? AND run_attempt=?",
        [run_id, run_attempt]
      ).first
        raise ValueError, "batch not registered"
      end
      
      existing = db.execute(
        "SELECT request_sha256,status FROM actions_batch_jobs WHERE run_id=? AND run_attempt=? AND job_id=?",
        [run_id, run_attempt, job["job_id"]]
      ).first
      
      if existing
        unless existing == [digest, "failed"]
          raise ValueError, "conflicting excluded job"
        end
      else
        db.execute(
          "INSERT INTO actions_batch_jobs VALUES (?,?,?,?,?,?,?,NULL,?)",
          [run_id, run_attempt, job["job_id"], job["attempt_id"], payload, digest, "failed", now]
        )
      end
      
      db.execute(
        "INSERT OR IGNORE INTO actions_batch_releases VALUES (?,?,?,?,?)",
        [run_id, run_attempt, job["job_id"], job["attempt_id"], now]
      )
    end
  ensure
    db.close if db
  end
end

# Atomically mark a pending job submitted before contacting the node
def claim_job(run_id, run_attempt, job_id)
  db = connect
  begin
    db.transaction do
      initialize_db(db)
      
      changed = db.execute(
        "UPDATE actions_batch_jobs SET status='submitted', updated_at=? " \
        "WHERE run_id=? AND run_attempt=? AND job_id=? AND status='pending'",
        [Time.now.to_i, run_id, run_attempt, job_id]
      )
      
      return nil if changed == 0
      
      row = db.execute(
        "SELECT request_json FROM actions_batch_jobs WHERE run_id=? AND run_attempt=? AND job_id=?",
        [run_id, run_attempt, job_id]
      ).first
      
      JSON.parse(row[0])
    end
  ensure
    db.close if db
  end
end

# Get job information
def get_job(run_id, run_attempt, job_id)
  db = connect
  begin
    initialize_db(db)
    
    row = db.execute(
      "SELECT status,request_json,result_json, " \
      "EXISTS (SELECT 1 FROM actions_batch_releases r WHERE r.run_id=j.run_id " \
      "AND r.run_attempt=j.run_attempt AND r.job_id=j.job_id AND r.attempt_id=j.attempt_id) " \
      "FROM actions_batch_jobs j " \
      "WHERE run_id=? AND run_attempt=? AND job_id=?",
      [run_id, run_attempt, job_id]
    ).first
    
    return nil unless row
    
    {
      "status" => row[0],
      "job" => JSON.parse(row[1]),
      "result" => row[2] ? JSON.parse(row[2]) : nil,
      "released" => row[3] == 1
    }
  ensure
    db.close if db
  end
end

# Record node cleanup only for the persisted terminal attempt
def record_release(run_id, run_attempt, job_id, attempt_id)
  db = connect
  begin
    db.transaction do
      initialize_db(db)
      
      row = db.execute(
        "SELECT status,attempt_id FROM actions_batch_jobs WHERE run_id=? AND run_attempt=? AND job_id=?",
        [run_id, run_attempt, job_id]
      ).first
      
      unless row && %w[completed failed].include?(row[0]) && row[1] == attempt_id
        raise ValueError, "release does not match terminal attempt"
      end
      
      db.execute(
        "INSERT OR IGNORE INTO actions_batch_releases VALUES (?,?,?,?,?)",
        [run_id, run_attempt, job_id, attempt_id, Time.now.to_i]
      )
    end
  ensure
    db.close if db
  end
end

# Bind a terminal result to the original attempt, never a replacement
def record_outcome(run_id, run_attempt, job_id, attempt_id, status, result=nil)
  unless %w[completed failed unknown].include?(status)
    raise ValueError, "invalid terminal status"
  end
  
  if status == "completed" && !result.is_a?(Hash)
    raise ValueError, "completed attempt requires a result"
  end
  
  if status != "completed" && result
    raise ValueError, "only completed attempts have results"
  end
  
  serialized = result ? canonical(result)[0] : nil

  db = connect
  begin
    db.transaction do
      initialize_db(db)
      
      row = db.execute(
        "SELECT status,result_json,request_json FROM actions_batch_jobs WHERE run_id=? AND run_attempt=? AND job_id=? AND attempt_id=?",
        [run_id, run_attempt, job_id, attempt_id]
      ).first
      
      unless row
        raise ValueError, "unknown attempt"
      end
      
      if row[0] == status && row[1] == serialized
        return false
      end
      
      if !(%w[submitted unknown].include?(row[0])) || (row[0] == "unknown" && status == "unknown")
        raise ValueError, "invalid attempt transition"
      end
      
      if status == "completed"
        original = JSON.parse(row[2])
        if (result["status"] != "ok" ||
            !result["code"].is_a?(String) ||
            result["code"].strip.empty? ||
            %w[job_id selected_node target_language].any? { |key| result[key] != original[key] })
          raise ValueError, "result does not match submitted job"
        end
      end
      
      db.execute(
        "UPDATE actions_batch_jobs SET status=?,result_json=?,updated_at=? " \
        "WHERE run_id=? AND run_attempt=? AND job_id=? AND attempt_id=?",
        [status, serialized, Time.now.to_i, run_id, run_attempt, job_id, attempt_id]
      )
      true
    end
  ensure
    db.close if db
  end
end

# Move only an unclaimed job; attempted or changed work is untouched
def reassign_pending(run_id, run_attempt, job_id, node, device_id)
  if !node.is_a?(String) || node.empty? || !device_id.is_a?(String) || device_id.empty?
    raise ValueError, 'invalid node identity'
  end

  db = connect
  begin
    db.transaction do
      initialize_db(db)
      
      row = db.execute(
        'SELECT status,request_json,request_sha256 FROM actions_batch_jobs WHERE run_id=? AND run_attempt=? AND job_id=?',
        [run_id, run_attempt, job_id]
      ).first
      
      return nil unless row && row[0] == 'pending'
      
      job = JSON.parse(row[1])
      _, digest = canonical(job)
      
      if digest != row[2]
        raise ValueError, 'persisted job integrity mismatch'
      end
      
      job['selected_node'], job['selected_device_id'] = node, device_id
      payload, digest = canonical(job)
      
      changed = db.execute(
        'UPDATE actions_batch_jobs SET request_json=?,request_sha256=?,updated_at=? ' \
        'WHERE run_id=? AND run_attempt=? AND job_id=? AND status=? AND request_sha256=?',
        [payload, digest, Time.now.to_i, run_id, run_attempt, job_id, 'pending', row[2]]
      )
      
      changed == 1 ? job : nil
    end
  ensure
    db.close if db
  end
end

class ValueError < StandardError
end
