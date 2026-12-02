#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "a00fc5ffbaf2906c7ad1107356acabd4968c942b1af486453ba1349f7d908a7f", "source_sha256": "fbc9b14bbbce757360e6c05c67a411915546ad6a7c5efed935526475c756207b", "target_language": "javascript"}
// batch_state.py — portiert nach javascript
// Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_state.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

/**
 * Durable gateway-side batch and per-attempt records for Actions requests.
 *
 * This module does not submit jobs or publish their results. A submitted attempt
 * is never automatically claimed for execution again after process interruption.
 */

const crypto = require('crypto');
const fs = require('fs');

// Simulate SQLite with a JSON file for persistence
const DB_FILE = './actions_db.json';

function readDb() {
    try {
        const data = fs.readFileSync(DB_FILE, 'utf8');
        return JSON.parse(data);
    } catch (err) {
        return { actions_batches: [], actions_batch_jobs: [], actions_batch_releases: [] };
    }
}

function writeDb(db) {
    fs.writeFileSync(DB_FILE, JSON.stringify(db, null, 2));
}

function initialize(db) {
    // In JS implementation, we just ensure arrays exist
    if (!db.actions_batches) db.actions_batches = [];
    if (!db.actions_batch_jobs) db.actions_batch_jobs = [];
    if (!db.actions_batch_releases) db.actions_batch_releases = [];
    return db;
}

function canonical(value) {
    if (value === null || value === undefined) {
        const text = JSON.stringify(value);
        return [text, crypto.createHash('sha256').update(text).digest('hex')];
    }
    const text = JSON.stringify(value, Object.keys(value).sort(), 0);
    return [text, crypto.createHash('sha256').update(text).digest('hex')];
}

function register_batch(manifest) {
    /** Record an already-validated artifact once; mismatched repeats fail. */
    const [payload, digest] = canonical(manifest);
    const now = Math.floor(Date.now() / 1000);
    
    const db = initialize(readDb());
    const existing = db.actions_batches.find(b => 
        b.run_id === manifest.run_id && b.run_attempt === manifest.run_attempt);
        
    if (existing) {
        if (existing.request_sha256 !== digest) {
            throw new Error("conflicting batch for workflow attempt");
        }
        return false;
    }
    
    db.actions_batches.push({
        run_id: manifest.run_id,
        run_attempt: manifest.run_attempt,
        workflow_sha: manifest.workflow_sha,
        artifact_id: manifest.artifact_id,
        request_json: payload,
        request_sha256: digest,
        created_at: now,
        updated_at: now
    });
    
    writeDb(db);
    return true;
}

function register_job(run_id, run_attempt, job) {
    /** Persist a fully constructed job before any possible node submission. */
    if (typeof job !== 'object' || typeof job.job_id !== 'string' || typeof job.attempt_id !== 'string') {
        throw new Error("job and attempt identity required");
    }
    
    const [payload, digest] = canonical(job);
    const now = Math.floor(Date.now() / 1000);
    
    const db = initialize(readDb());
    
    // Check if batch exists
    const batchExists = db.actions_batches.some(b => 
        b.run_id === run_id && b.run_attempt === run_attempt);
    if (!batchExists) {
        throw new Error("batch not registered");
    }
    
    // Check if job already exists
    const existing = db.actions_batch_jobs.find(j => 
        j.run_id === run_id && j.run_attempt === run_attempt && j.job_id === job.job_id);
        
    if (existing) {
        if (existing.request_sha256 !== digest) {
            throw new Error("conflicting job identity");
        }
        return false;
    }
    
    db.actions_batch_jobs.push({
        run_id: run_id,
        run_attempt: run_attempt,
        job_id: job.job_id,
        attempt_id: job.attempt_id,
        request_json: payload,
        request_sha256: digest,
        status: "pending",
        result_json: null,
        updated_at: now
    });
    
    writeDb(db);
    return true;
}

function register_excluded(run_id, run_attempt, job) {
    /** Persist a pre-submission terminal failure with no node cleanup due. */
    const validReasons = ["source_contains_credentials", "source_too_large", "source_invalid_utf8", "source_target_ineligible", "source_empty"];
    if (!validReasons.includes(job.excluded_reason) || typeof job.job_id !== 'string' || typeof job.attempt_id !== 'string') {
        throw new Error("invalid pre-submission exclusion");
    }
    
    const [payload, digest] = canonical(job);
    const now = Math.floor(Date.now() / 1000);
    
    const db = initialize(readDb());
    
    // Check if batch exists
    const batchExists = db.actions_batches.some(b => 
        b.run_id === run_id && b.run_attempt === run_attempt);
    if (!batchExists) {
        throw new Error("batch not registered");
    }
    
    // Check existing job
    const existingJob = db.actions_batch_jobs.find(j => 
        j.run_id === run_id && j.run_attempt === run_attempt && j.job_id === job.job_id);
        
    if (existingJob) {
        if (existingJob.request_sha256 !== digest || existingJob.status !== "failed") {
            throw new Error("conflicting excluded job");
        }
    } else {
        db.actions_batch_jobs.push({
            run_id: run_id,
            run_attempt: run_attempt,
            job_id: job.job_id,
            attempt_id: job.attempt_id,
            request_json: payload,
            request_sha256: digest,
            status: "failed",
            result_json: null,
            updated_at: now
        });
    }
    
    // Add to releases if not exists
    const releaseExists = db.actions_batch_releases.some(r => 
        r.run_id === run_id && r.run_attempt === run_attempt && r.job_id === job.job_id);
    if (!releaseExists) {
        db.actions_batch_releases.push({
            run_id: run_id,
            run_attempt: run_attempt,
            job_id: job.job_id,
            attempt_id: job.attempt_id,
            released_at: now
        });
    }
    
    writeDb(db);
}

function claim_job(run_id, run_attempt, job_id) {
    /** Atomically mark a pending job submitted before contacting the node. */
    const db = initialize(readDb());
    const jobIndex = db.actions_batch_jobs.findIndex(j => 
        j.run_id === run_id && j.run_attempt === run_attempt && 
        j.job_id === job_id && j.status === "pending");
        
    if (jobIndex === -1) {
        return null;
    }
    
    db.actions_batch_jobs[jobIndex].status = "submitted";
    db.actions_batch_jobs[jobIndex].updated_at = Math.floor(Date.now() / 1000);
    
    const job = db.actions_batch_jobs[jobIndex];
    writeDb(db);
    
    return JSON.parse(job.request_json);
}

function get_job(run_id, run_attempt, job_id) {
    const db = initialize(readDb());
    const job = db.actions_batch_jobs.find(j => 
        j.run_id === run_id && j.run_attempt === run_attempt && j.job_id === job_id);
        
    if (!job) {
        return null;
    }
    
    const released = db.actions_batch_releases.some(r => 
        r.run_id === job.run_id && r.run_attempt === job.run_attempt && 
        r.job_id === job.job_id && r.attempt_id === job.attempt_id);
        
    return {
        status: job.status,
        job: JSON.parse(job.request_json),
        result: job.result_json ? JSON.parse(job.result_json) : null,
        released: Boolean(released)
    };
}

function record_release(run_id, run_attempt, job_id, attempt_id) {
    /** Record node cleanup only for the persisted terminal attempt. */
    const db = initialize(readDb());
    const job = db.actions_batch_jobs.find(j => 
        j.run_id === run_id && j.run_attempt === run_attempt && j.job_id === job_id);
        
    if (!job || !["completed", "failed"].includes(job.status) || job.attempt_id !== attempt_id) {
        throw new Error("release does not match terminal attempt");
    }
    
    const releaseExists = db.actions_batch_releases.some(r => 
        r.run_id === run_id && r.run_attempt === run_attempt && 
        r.job_id === job_id && r.attempt_id === attempt_id);
        
    if (!releaseExists) {
        db.actions_batch_releases.push({
            run_id: run_id,
            run_attempt: run_attempt,
            job_id: job_id,
            attempt_id: attempt_id,
            released_at: Math.floor(Date.now() / 1000)
        });
        writeDb(db);
    }
}

function record_outcome(run_id, run_attempt, job_id, attempt_id, status, result = null) {
    /** Bind a terminal result to the original attempt, never a replacement. */
    if (!["completed", "failed", "unknown"].includes(status)) {
        throw new Error("invalid terminal status");
    }
    
    if (status === "completed" && (typeof result !== 'object' || result === null)) {
        throw new Error("completed attempt requires a result");
    }
    
    if (status !== "completed" && result !== null) {
        throw new Error("only completed attempts have results");
    }
    
    const serialized = result !== null ? canonical(result)[0] : null;
    const db = initialize(readDb());
    
    const jobIndex = db.actions_batch_jobs.findIndex(j => 
        j.run_id === run_id && j.run_attempt === run_attempt && 
        j.job_id === job_id && j.attempt_id === attempt_id);
        
    if (jobIndex === -1) {
        throw new Error("unknown attempt");
    }
    
    const job = db.actions_batch_jobs[jobIndex];
    
    if (job.status === status && job.result_json === serialized) {
        return false;
    }
    
    if (!["submitted", "unknown"].includes(job.status) || 
        (job.status === "unknown" && status === "unknown")) {
        throw new Error("invalid attempt transition");
    }
    
    if (status === "completed") {
        const original = JSON.parse(job.request_json);
        if (result.status !== "ok" || typeof result.code !== 'string' || 
            !result.code.trim() || 
            result.job_id !== original.job_id || 
            result.selected_node !== original.selected_node || 
            result.target_language !== original.target_language) {
            throw new Error("result does not match submitted job");
        }
    }
    
    db.actions_batch_jobs[jobIndex].status = status;
    db.actions_batch_jobs[jobIndex].result_json = serialized;
    db.actions_batch_jobs[jobIndex].updated_at = Math.floor(Date.now() / 1000);
    
    writeDb(db);
    return true;
}

function reassign_pending(run_id, run_attempt, job_id, node, device_id) {
    /** Move only an unclaimed job; attempted or changed work is untouched. */
    if (typeof node !== 'string' || !node || typeof device_id !== 'string' || !device_id) {
        throw new Error('invalid node identity');
    }
    
    const db = initialize(readDb());
    const jobIndex = db.actions_batch_jobs.findIndex(j => 
        j.run_id === run_id && j.run_attempt === run_attempt && j.job_id === job_id);
        
    if (jobIndex === -1 || db.actions_batch_jobs[jobIndex].status !== 'pending') {
        return null;
    }
    
    const job = JSON.parse(db.actions_batch_jobs[jobIndex].request_json);
    const [, digest] = canonical(job);
    
    if (digest !== db.actions_batch_jobs[jobIndex].request_sha256) {
        throw new Error('persisted job integrity mismatch');
    }
    
    job.selected_node = node;
    job.selected_device_id = device_id;
    
    const [payload, newDigest] = canonical(job);
    
    if (db.actions_batch_jobs[jobIndex].request_sha256 === digest) {
        db.actions_batch_jobs[jobIndex].request_json = payload;
        db.actions_batch_jobs[jobIndex].request_sha256 = newDigest;
        db.actions_batch_jobs[jobIndex].updated_at = Math.floor(Date.now() / 1000);
        writeDb(db);
        return job;
    }
    
    return null;
}

module.exports = {
    register_batch,
    register_job,
    register_excluded,
    claim_job,
    get_job,
    record_release,
    record_outcome,
    reassign_pending
};
