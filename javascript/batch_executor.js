#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "cbe0b107aeb2700521947f9435bf45a01a580631aae512a7049d6b43ae079ca5", "source_sha256": "e586d4db5d99e8557c494f921bc7b731de30fced80a0edf945027fc98bc1cea0", "target_language": "javascript"}
// batch_executor.py — portiert nach javascript
// Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_executor.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

/** Execute and resume one persisted translation attempt over the Gateway. */

import crypto from 'crypto';
import { LANGUAGES } from './github_actions_inbox.js';
import * as batchState from './batch_state.js';
import * as dependabotMonitor from './dependabot_monitor.js';

/**
 * Release only after saving the outcome; retry cleanup without resubmitting.
 */
export function releaseTerminal(runId, runAttempt, record, transport) {
    if (record.status !== 'completed' && record.status !== 'failed' || record.released) {
        return record;
    }
    const job = record.job;
    try {
        const response = transport._request(job.selected_node, {
            operation: 'release',
            job_id: job.job_id,
            attempt_id: job.attempt_id
        }, job.selected_device_id);
        if (typeof response === 'object' && response !== null &&
            response.status === 'released' &&
            response.job_id === job.job_id &&
            response.attempt_id === job.attempt_id &&
            response.selected_node === job.selected_node &&
            response.target_language === job.target_language) {
            batchState.recordRelease(runId, runAttempt, job.job_id, job.attempt_id);
            return batchState.getJob(runId, runAttempt, job.job_id);
        }
    } catch (error) {
        // Ignore exceptions during release
    }
    return record;
}

/**
 * Submit once; after an uncertain result query the same node and attempt.
 *
 * A caller must first fetch the commit-pinned source, apply secret/content and
 * CSS checks, and choose a connected node with the required storage reserve.
 * The result is stored on the gateway; publishing it remains the caller's job.
 */
export async function executeOrResume(runId, runAttempt, job, transport) {
    const required = ['job_id', 'attempt_id', 'selected_node', 'selected_device_id',
                     'target_language', 'source_text', 'source_sha256'];
    
    if (!job || typeof job !== 'object' || 
        required.some(k => typeof job[k] !== 'string' || !job[k])) {
        throw new Error('incomplete translation job');
    }
    
    if (!LANGUAGES.includes(job.target_language)) {
        throw new Error('unsupported target language');
    }
    
    if (job.source_contract_version === 2) {
        const { verify } = await import('./source_contract.js');
        verify(job);
    } else {
        const hash = crypto.createHash('sha256').update(job.source_text, 'utf8').digest('hex');
        if (hash !== job.source_sha256) {
            throw new Error('source hash mismatch');
        }
    }
    
    batchState.registerJob(runId, runAttempt, job);
    const claimed = batchState.claimJob(runId, runAttempt, job.job_id);
    let current = batchState.getJob(runId, runAttempt, job.job_id);
    
    if (current.status === 'completed' || current.status === 'failed') {
        return releaseTerminal(runId, runAttempt, current, transport);
    }
    
    const original = current.job;
    const operation = claimed !== null ? 
        { operation: 'execute', job: original } :
        { operation: 'status', job_id: original.job_id, attempt_id: original.attempt_id };
    
    try {
        const response = transport._request(original.selected_node, operation, original.selected_device_id);
        
        if (!response || typeof response !== 'object' ||
            response.job_id !== original.job_id ||
            response.attempt_id !== original.attempt_id ||
            response.selected_node !== original.selected_node ||
            response.target_language !== original.target_language) {
            
            if (current.status !== 'unknown') {
                batchState.recordOutcome(runId, runAttempt, job.job_id, original.attempt_id, 'unknown');
            }
            return batchState.getJob(runId, runAttempt, job.job_id);
        }
        
        if ((response.status === 'completed' || response.status === 'failed') &&
            !(typeof response.reason === 'string' && response.reason.startsWith('source_correction_'))) {
            
            const contract = response.diagnostic_contract;
            if (contract !== 'provider-errors-v2') {
                const state = contract && typeof contract === 'string' ? 
                    'worker_installed_diagnostics_mismatch' : 
                    'worker_loaded_diagnostics_unverified';
                
                try {
                    dependabotMonitor.health('gateway_worker_diagnostics', 
                        `${runId}/${runAttempt}/${job.job_id}`, state);
                } catch (error) {
                    // Ignore errors during health reporting
                }
            }
        }
        
        if (response.status === 'completed') {
            batchState.recordOutcome(runId, runAttempt, job.job_id, original.attempt_id,
                                   'completed', response.response);
        } else if (response.status === 'failed' || response.status === 'unknown') {
            const allowed = new Set([
                'provider_multiple_failures', 'provider_billing', 'provider_authentication', 'provider_permission', 'provider_rate_limit',
                'provider_invalid_request', 'provider_model_unavailable', 'provider_server_error',
                'provider_timeout', 'provider_transport', 'provider_invalid_response', 'provider_http_error',
                'provider_response_too_large', 'provider_invalid_json', 'provider_missing_fields', 'provider_incomplete_finish', 'provider_empty_content',
                'worker_failed', 'worker_input_or_system', 'worker_invalid_response', 'worker_spawn_error',
                'worker_response_too_large', 'worker_exit_nonzero', 'worker_invalid_job', 'worker_node_mismatch',
                'worker_credential_missing', 'worker_invalid_settings', 'provider_usage_limit',
                'worker_installed_diagnostics_mismatch', 'worker_loaded_diagnostics_unverified',
                'source_correction_unsupported', 'source_correction_source_hash_mismatch',
                'source_correction_corrected_hash_mismatch', 'source_correction_rejected'
            ]);
            
            const reason = allowed.has(response.reason) ? response.reason : 'worker_unclassified';
            dependabotMonitor.health('gateway_worker', 
                `${runId}/${runAttempt}/${job.job_id}`, reason);
            batchState.recordOutcome(runId, runAttempt, job.job_id, original.attempt_id, response.status);
        }
        
        current = batchState.getJob(runId, runAttempt, job.job_id);
        return releaseTerminal(runId, runAttempt, current, transport);
        
    } catch (error) {
        // The execute request may already have reached the node. Never resend.
        if (current.status !== 'unknown') {
            batchState.recordOutcome(runId, runAttempt, job.job_id, original.attempt_id, 'unknown');
        }
        return batchState.getJob(runId, runAttempt, job.job_id);
    }
}
