#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "0a37a7e79b00b857272b643c80941b073dcb4c8cab768585c62dcc7720e93832", "source_sha256": "f33feebe4dabe04351b324235b781146d07d5be8d440981249c7bee83dc6d768", "target_language": "javascript"}
// batch_results.py — portiert nach javascript
// Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_results.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

/**
 * Versioned, run-bound result envelopes for the Projects runner.
 */

const crypto = require('crypto');

// Mocking the github_actions_inbox.validate_jobs function since it's not provided
function validate_jobs(jobs, count) {
    if (!Array.isArray(jobs) || jobs.length !== count) {
        throw new Error("Job count mismatch");
    }
}

function _canonical(value) {
    return JSON.stringify(value, Object.keys(value).sort(), 0);
}

function build(manifest, records) {
    /** Serialize terminal results; incomplete batches must stay pending. */
    validate_jobs(manifest.jobs, manifest.count);
    if (records.length !== manifest.jobs.length) {
        throw new Error("batch result count mismatch");
    }
    const outputs = [];
    for (let i = 0; i < manifest.jobs.length; i++) {
        const request = manifest.jobs[i];
        const record = records[i];
        if (typeof record !== 'object' || !record || !['completed', 'failed'].includes(record.status)) {
            throw new Error("batch has unresolved jobs");
        }
        if (record.released !== true) {
            throw new Error("batch has unconfirmed releases");
        }
        const job = record.job || {};
        const requiredKeys = ["job_id", "source_sha256", "source_language", "target_language"];
        if (requiredKeys.some(key => job[key] !== request[key])) {
            throw new Error("result does not match request");
        }
        const entry = {
            job_id: request.job_id,
            source_sha256: request.source_sha256,
            target_language: request.target_language,
            status: record.status
        };
        if (record.status === "completed") {
            const result = record.result || {};
            const code = result.code;
            const requiredResultKeys = ["job_id", "target_language", "selected_node"];
            if (result.status !== "ok" || typeof code !== 'string' || !code.trim() ||
                requiredResultKeys.some(key => result[key] !== job[key])) {
                throw new Error("invalid node result");
            }
            entry.code = code;
            entry.code_sha256 = crypto.createHash('sha256').update(code, 'utf8').digest('hex');
            entry.selected_node = job.selected_node;
            entry.attempt_id = job.attempt_id;
        }
        outputs.push(entry);
    }
    const value = {
        version: 1,
        run_id: manifest.run_id,
        run_attempt: manifest.run_attempt,
        workflow_sha: manifest.workflow_sha,
        results: outputs
    };
    return Buffer.from(_canonical(value), 'utf8');
}

function verify(data, manifest) {
    /** Check run, job identity and content hashes before runner validation. */
    if (!Buffer.isBuffer(data) || data.length > 100 * 1024 * 1024) {
        throw new Error("invalid result envelope size");
    }
    validate_jobs(manifest.jobs, manifest.count);
    const value = JSON.parse(data.toString());
    if (typeof value !== 'object' || Object.keys(value).sort().join(',') !== 'results,run_attempt,run_id,version,workflow_sha') {
        throw new Error("invalid result envelope");
    }
    if (value.version !== 1 || 
        value.run_id !== manifest.run_id || 
        value.run_attempt !== manifest.run_attempt || 
        value.workflow_sha !== manifest.workflow_sha) {
        throw new Error("result run mismatch");
    }
    const results = value.results;
    if (!Array.isArray(results) || results.length !== manifest.jobs.length) {
        throw new Error("result count mismatch");
    }
    for (let i = 0; i < manifest.jobs.length; i++) {
        const expected = manifest.jobs[i];
        const actual = results[i];
        if (typeof actual !== 'object' || 
            actual.job_id !== expected.job_id || 
            actual.source_sha256 !== expected.source_sha256 || 
            actual.target_language !== expected.target_language) {
            throw new Error("result identity mismatch");
        }
        if (actual.status === "failed") {
            const keys = Object.keys(actual).sort();
            if (keys.join(',') !== 'job_id,source_sha256,status,target_language') {
                throw new Error("invalid failed result");
            }
        } else if (actual.status === "completed") {
            const keys = Object.keys(actual).sort();
            if (keys.join(',') !== 'attempt_id,code,code_sha256,job_id,selected_node,source_sha256,status,target_language') {
                throw new Error("invalid completed result");
            }
            const code = actual.code;
            const hash = crypto.createHash('sha256').update(code, 'utf8').digest('hex');
            if (typeof code !== 'string' || !code.trim() || 
                hash !== actual.code_sha256 || 
                typeof actual.selected_node !== 'string' || !actual.selected_node ||
                typeof actual.attempt_id !== 'string' || !actual.attempt_id) {
                throw new Error("invalid result content");
            }
        } else {
            throw new Error("nonterminal result");
        }
    }
    return value;
}

module.exports = { build, verify };
