"""Durable gateway-side batch and per-attempt records for Actions requests.

This module does not submit jobs or publish their results. A submitted attempt
is never automatically claimed for execution again after process interruption.
"""
from __future__ import annotations

from contextlib import closing
import hashlib
import json
import sqlite3
import time

from observation_queue import connect


def initialize(db):
    db.execute("""CREATE TABLE IF NOT EXISTS actions_batches (
        run_id INTEGER NOT NULL, run_attempt INTEGER NOT NULL, workflow_sha TEXT NOT NULL,
        artifact_id INTEGER NOT NULL, request_json TEXT NOT NULL, request_sha256 TEXT NOT NULL,
        created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL,
        PRIMARY KEY (run_id, run_attempt))""")
    db.execute("""CREATE TABLE IF NOT EXISTS actions_batch_jobs (
        run_id INTEGER NOT NULL, run_attempt INTEGER NOT NULL, job_id TEXT NOT NULL,
        attempt_id TEXT NOT NULL, request_json TEXT NOT NULL, request_sha256 TEXT NOT NULL,
        status TEXT NOT NULL, result_json TEXT, updated_at INTEGER NOT NULL,
        PRIMARY KEY (run_id, run_attempt, job_id),
        UNIQUE (attempt_id))""")
    db.execute("""CREATE TABLE IF NOT EXISTS actions_batch_releases (
        run_id INTEGER NOT NULL, run_attempt INTEGER NOT NULL, job_id TEXT NOT NULL,
        attempt_id TEXT NOT NULL, released_at INTEGER NOT NULL,
        PRIMARY KEY (run_id, run_attempt, job_id))""")


def canonical(value):
    text = json.dumps(value, sort_keys=True, separators=(",", ":"), ensure_ascii=False)
    return text, hashlib.sha256(text.encode("utf-8")).hexdigest()


def register_batch(manifest):
    """Record an already-validated artifact once; mismatched repeats fail."""
    payload, digest = canonical(manifest)
    now = int(time.time())
    with closing(connect()) as db, db:
        initialize(db)
        db.execute("BEGIN IMMEDIATE")
        row = db.execute("SELECT request_sha256 FROM actions_batches WHERE run_id=? AND run_attempt=?",
                         (manifest["run_id"], manifest["run_attempt"])).fetchone()
        if row:
            if row[0] != digest:
                raise ValueError("conflicting batch for workflow attempt")
            return False
        db.execute("INSERT INTO actions_batches VALUES (?,?,?,?,?,?,?,?)",
                   (manifest["run_id"], manifest["run_attempt"], manifest["workflow_sha"],
                    manifest["artifact_id"], payload, digest, now, now))
        return True


def register_job(run_id, run_attempt, job):
    """Persist a fully constructed job before any possible node submission."""
    if not isinstance(job, dict) or not isinstance(job.get("job_id"), str) or not isinstance(job.get("attempt_id"), str):
        raise ValueError("job and attempt identity required")
    payload, digest = canonical(job)
    now = int(time.time())
    with closing(connect()) as db, db:
        initialize(db)
        db.execute("BEGIN IMMEDIATE")
        if db.execute("SELECT 1 FROM actions_batches WHERE run_id=? AND run_attempt=?", (run_id, run_attempt)).fetchone() is None:
            raise ValueError("batch not registered")
        row = db.execute("SELECT request_sha256 FROM actions_batch_jobs WHERE run_id=? AND run_attempt=? AND job_id=?",
                         (run_id, run_attempt, job["job_id"])).fetchone()
        if row:
            if row[0] != digest:
                raise ValueError("conflicting job identity")
            return False
        db.execute("INSERT INTO actions_batch_jobs VALUES (?,?,?,?,?,?,?,NULL,?)",
                   (run_id, run_attempt, job["job_id"], job["attempt_id"], payload, digest, "pending", now))
        return True


def register_excluded(run_id, run_attempt, job):
    """Persist a pre-submission terminal failure with no node cleanup due."""
    if job.get("excluded_reason") not in {"source_contains_credentials", "source_too_large", "source_invalid_utf8", "source_target_ineligible", "source_empty"} or not isinstance(job.get("job_id"), str) or not isinstance(job.get("attempt_id"), str):
        raise ValueError("invalid pre-submission exclusion")
    payload, digest = canonical(job)
    now = int(time.time())
    with closing(connect()) as db, db:
        initialize(db)
        db.execute("BEGIN IMMEDIATE")
        if db.execute("SELECT 1 FROM actions_batches WHERE run_id=? AND run_attempt=?", (run_id,run_attempt)).fetchone() is None:
            raise ValueError("batch not registered")
        existing = db.execute("SELECT request_sha256,status FROM actions_batch_jobs WHERE run_id=? AND run_attempt=? AND job_id=?", (run_id,run_attempt,job["job_id"])).fetchone()
        if existing:
            if existing != (digest, "failed"):
                raise ValueError("conflicting excluded job")
        else:
            db.execute("INSERT INTO actions_batch_jobs VALUES (?,?,?,?,?,?,?,NULL,?)", (run_id,run_attempt,job["job_id"],job["attempt_id"],payload,digest,"failed",now))
        db.execute("INSERT OR IGNORE INTO actions_batch_releases VALUES (?,?,?,?,?)", (run_id,run_attempt,job["job_id"],job["attempt_id"],now))


def claim_job(run_id, run_attempt, job_id):
    """Atomically mark a pending job submitted before contacting the node."""
    with closing(connect()) as db, db:
        initialize(db)
        db.execute("BEGIN IMMEDIATE")
        changed = db.execute("UPDATE actions_batch_jobs SET status='submitted', updated_at=? "
                             "WHERE run_id=? AND run_attempt=? AND job_id=? AND status='pending'",
                             (int(time.time()), run_id, run_attempt, job_id)).rowcount
        if not changed:
            return None
        row = db.execute("SELECT request_json FROM actions_batch_jobs WHERE run_id=? AND run_attempt=? AND job_id=?",
                         (run_id, run_attempt, job_id)).fetchone()
        return json.loads(row[0])


def get_job(run_id, run_attempt, job_id):
    with closing(connect()) as db, db:
        initialize(db)
        row = db.execute("SELECT status,request_json,result_json, "
                         "EXISTS (SELECT 1 FROM actions_batch_releases r WHERE r.run_id=j.run_id "
                         "AND r.run_attempt=j.run_attempt AND r.job_id=j.job_id AND r.attempt_id=j.attempt_id) "
                         "FROM actions_batch_jobs j "
                         "WHERE run_id=? AND run_attempt=? AND job_id=?",
                         (run_id, run_attempt, job_id)).fetchone()
    if not row:
        return None
    return {"status": row[0], "job": json.loads(row[1]),
            "result": json.loads(row[2]) if row[2] is not None else None, "released": bool(row[3])}


def record_release(run_id, run_attempt, job_id, attempt_id):
    """Record node cleanup only for the persisted terminal attempt."""
    with closing(connect()) as db, db:
        initialize(db)
        db.execute("BEGIN IMMEDIATE")
        row = db.execute("SELECT status,attempt_id FROM actions_batch_jobs WHERE run_id=? AND run_attempt=? AND job_id=?",
                         (run_id, run_attempt, job_id)).fetchone()
        if not row or row[0] not in {"completed", "failed"} or row[1] != attempt_id:
            raise ValueError("release does not match terminal attempt")
        db.execute("INSERT OR IGNORE INTO actions_batch_releases VALUES (?,?,?,?,?)",
                   (run_id, run_attempt, job_id, attempt_id, int(time.time())))


def record_outcome(run_id, run_attempt, job_id, attempt_id, status, result=None):
    """Bind a terminal result to the original attempt, never a replacement."""
    if status not in {"completed", "failed", "unknown"}:
        raise ValueError("invalid terminal status")
    if status == "completed" and not isinstance(result, dict):
        raise ValueError("completed attempt requires a result")
    if status != "completed" and result is not None:
        raise ValueError("only completed attempts have results")
    serialized = canonical(result)[0] if result is not None else None
    with closing(connect()) as db, db:
        initialize(db)
        db.execute("BEGIN IMMEDIATE")
        row = db.execute("SELECT status,result_json,request_json FROM actions_batch_jobs WHERE run_id=? AND run_attempt=? AND job_id=? AND attempt_id=?",
                         (run_id, run_attempt, job_id, attempt_id)).fetchone()
        if not row:
            raise ValueError("unknown attempt")
        if row[0] == status and row[1] == serialized:
            return False
        if row[0] not in {"submitted", "unknown"} or (row[0] == "unknown" and status == "unknown"):
            raise ValueError("invalid attempt transition")
        if status == "completed":
            original = json.loads(row[2])
            if (result.get("status") != "ok" or not isinstance(result.get("code"), str)
                    or not result["code"].strip() or any(result.get(key) != original.get(key)
                    for key in ("job_id", "selected_node", "target_language"))):
                raise ValueError("result does not match submitted job")
        db.execute("UPDATE actions_batch_jobs SET status=?,result_json=?,updated_at=? "
                   "WHERE run_id=? AND run_attempt=? AND job_id=? AND attempt_id=?",
                   (status, serialized, int(time.time()), run_id, run_attempt, job_id, attempt_id))
        return True


def reassign_pending(run_id, run_attempt, job_id, node, device_id):
    """Move only an unclaimed job; attempted or changed work is untouched."""
    if not isinstance(node, str) or not node or not isinstance(device_id, str) or not device_id:
        raise ValueError('invalid node identity')
    with closing(connect()) as db, db:
        initialize(db)
        db.execute('BEGIN IMMEDIATE')
        row = db.execute('SELECT status,request_json,request_sha256 FROM actions_batch_jobs WHERE run_id=? AND run_attempt=? AND job_id=?', (run_id,run_attempt,job_id)).fetchone()
        if not row or row[0] != 'pending': return None
        job = json.loads(row[1]); _, digest = canonical(job)
        if digest != row[2]: raise ValueError('persisted job integrity mismatch')
        job['selected_node'], job['selected_device_id'] = node, device_id
        payload, digest = canonical(job)
        changed = db.execute('UPDATE actions_batch_jobs SET request_json=?,request_sha256=?,updated_at=? WHERE run_id=? AND run_attempt=? AND job_id=? AND status=? AND request_sha256=?', (payload,digest,int(time.time()),run_id,run_attempt,job_id,'pending',row[2])).rowcount
        return job if changed == 1 else None
