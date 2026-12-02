#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "1778a3e34d32a30109c8e616fbd51831e13c81d75ff3fa8598d92e0c45d0c069", "source_sha256": "79356158ccf6e0f9bc0fda16f3eb6c8afe02a622c9507ad9bd0c510d26852c99", "target_language": "javascript"}
// batch_coordinator.py — portiert nach javascript
// Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_coordinator.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

/** Resume a validated Actions batch without changing node identity on retry. */

const { Worker, isMainThread, parentPort } = require('worker_threads');
const crypto = require('crypto');
const fs = require('fs').promises;
const path = require('path');

// Simulating Python imports with local requires
const batch_executor = require('./batch_executor');
const batch_preparer = require('./batch_preparer');
const batch_state = require('./batch_state');
const dependabot_monitor = require('./dependabot_monitor');
const { connect } = require('./observation_queue');
const { validate_jobs } = require('./github_actions_inbox');

let _last_rebalance = {};

/**
 * Balance only unclaimed work across freshly verified devices and reserves.
 */
function rebalance_pending(run_id, attempt, records, transport, blocked) {
    const now = process.hrtime.bigint();
    const key = `${run_id}/${attempt}`;
    
    if (now - (_last_rebalance[key] || 0n) < 60000000000n) return;
    _last_rebalance[key] = now;
    
    const pending = Object.values(records).filter(record => record.status === 'pending');
    if (!pending.length) return;
    
    try {
        const availability = transport.available();
        const node_ids = availability.node_ids || {};
        const manager = batch_preparer.load_manager();
        const free = manager.node_speicherstatus();
        
        const supported = ['node1','node2','node3','node4','node5','node6'].filter(n => 
            !blocked.has(n) && 
            availability[n] === true && 
            typeof node_ids[n] === 'string' &&
            node_ids[n] && 
            manager.node_hat_reserve(n, node_ids[n], free)
        );
        
        if (!supported.length) {
            dependabot_monitor.health('gateway_batch', `${run_id}/${attempt}`, 'node_pending_no_eligible_target');
            return;
        }
        
        const counts = {};
        supported.forEach(node => {
            counts[node] = pending.filter(r => r.job.selected_node === node).length;
        });
        
        const source_counts = {};
        Object.values(records).forEach(record => {
            const job = record.job || {};
            const sha = job.source_sha256;
            if (sha) source_counts[sha] = (source_counts[sha] || 0) + 1;
        });
        
        pending.forEach(record => {
            const job = record.job;
            const old = job.selected_node;
            const text = job.source_text;
            
            if (typeof text !== 'string') return;
            
            const weight = Buffer.byteLength(text, 'utf8') * (source_counts[job.source_sha256] || 1);
            const choices = ['node1','node2','node3','node4','node5','node6'];
            
            const eligible = choices.filter(node => 
                supported.includes(node) &&
                (job.source_contract_version !== 2 || ['node2','node3','node4','node6'].includes(node))
            );
            
            if (!eligible.length) return;
            
            const target = eligible.reduce((minNode, node) => 
                counts[node] < counts[minNode] ? node : minNode
            );
            
            const current_valid = old && eligible.includes(old) && job.selected_device_id === node_ids[old];
            if (current_valid && (target === old || counts[old] <= counts[target] + 1)) return;
            
            const moved = batch_state.reassign_pending(run_id, attempt, job.job_id, target, node_ids[target]);
            if (moved) {
                if (old && counts.hasOwnProperty(old)) counts[old] -= 1;
                counts[target] += 1;
                record.job = moved;
            }
        });
    } catch (error) {
        if (error instanceof (require('os').error) || 
            error instanceof TypeError || 
            error instanceof Error) {
            dependabot_monitor.health('gateway_batch', `${run_id}/${attempt}`, 'node_pending_rebalance_unavailable');
            return; // Preserve persisted work; retry after the next verified status.
        }
        throw error;
    }
}

/**
 * Prepare each new job once and reconcile all attempts using durable state.
 *
 * The caller supplies a previously authenticated request and must deliver
 * persisted results to its runner. This function does not publish results.
 */
async function process(manifest, token, transport) {
    validate_jobs(manifest.jobs, manifest.count);
    batch_state.register_batch(manifest);
    
    const run_id = manifest.run_id;
    const attempt = manifest.run_attempt;
    const existing = {};
    const new_items = [];
    
    for (const item of manifest.jobs) {
        const record = batch_state.get_job(run_id, attempt, item.job_id);
        if (record === null) {
            new_items.push(item);
        } else {
            const original = record.job;
            if (['source_contains_credentials', 'source_too_large', 'source_invalid_utf8', 'source_target_ineligible', 'source_empty'].includes(original.excluded_reason)) {
                dependabot_monitor.health("gateway_worker", `${run_id}/${attempt}/${item.job_id}`, original.excluded_reason);
            }
            if (["source_sha256", "source_language", "target_language"].some(key => 
                original[key] !== item[key])) {
                throw new Error("persisted job does not match request");
            }
            existing[item.job_id] = original;
        }
    }
    
    if (new_items.length > 0) {
        const new_manifest = { ...manifest, jobs: new_items };
        for (const job of await batch_preparer.prepare(new_manifest, token, transport)) {
            if (['source_contains_credentials', 'source_too_large', 'source_invalid_utf8', 'source_target_ineligible', 'source_empty'].includes(job.excluded_reason)) {
                batch_state.register_excluded(run_id, attempt, job);
                dependabot_monitor.health("gateway_worker", `${run_id}/${attempt}/${job.job_id}`, job.excluded_reason);
            } else {
                batch_state.register_job(run_id, attempt, job);
            }
            existing[job.job_id] = job;
        }
    }
    
    // A node has limited concurrent slots shared with the ordinary manager.
    // Reconcile existing submissions first; keep one batch attempt per node
    // active at a time so a large manifest does not overwhelm it.
    const records = {};
    for (const item of manifest.jobs) {
        records[item.job_id] = batch_state.get_job(run_id, attempt, item.job_id);
    }
    
    // A definite provider failure blocks only that node for this run. Reassign
    // exclusively never-claimed jobs to other device-bound nodes with reserve.
    let db;
    try {
        db = await connect();
        dependabot_monitor.init(db);
        
        const failures = await db.all(
            "SELECT scope,state,updated_at FROM provider_health WHERE provider='gateway_worker' AND scope LIKE ?", 
            [`${run_id}/${attempt}/%`]
        );
        
        const credit = await db.get(
            "SELECT state,updated_at FROM provider_health WHERE provider='gateway_provider_credit' AND scope='openrouter-gateway'"
        );
        
        const blocked = new Set();
        const billing_latest = {};
        
        for (const {scope, state: reason, updated_at} of failures) {
            const jid = scope.split('/').pop();
            if (!records[jid] || records[jid].status !== 'failed') continue;
            const node = records[jid].job.selected_node;
            
            if (['provider_authentication','provider_permission'].includes(reason)) {
                blocked.add(node);
            } else if (reason === 'provider_billing') {
                billing_latest[node] = Math.max(billing_latest[node] || 0, updated_at || 0);
            }
        }
        
        const now = Math.floor(Date.now() / 1000);
        const credit_fresh = !!(credit && credit.state === 'ok' && 0 <= now - credit.updated_at && now - credit.updated_at <= 900);
        const recovering = new Set();
        
        Object.entries(billing_latest).forEach(([node, stamp]) => {
            if (credit_fresh && credit.updated_at > stamp && !blocked.has(node)) {
                recovering.add(node);
            }
        });
        
        Object.keys(billing_latest).forEach(node => {
            if (!recovering.has(node)) blocked.add(node);
        });
        
        if (recovering.size > 0) {
            // Gateway credit does not prove a node's credentials share that account.
            // Allow at most one unclaimed job per live, capacity-checked node; a new
            // billing failure blocks that node until a newer positive credit check.
            try {
                const recovery_availability = transport.available();
                const recovery_ids = recovery_availability.node_ids || {};
                const manager = batch_preparer.load_manager();
                const recovery_space = manager.node_speicherstatus();
                
                for (const node of recovering) {
                    const device = recovery_ids[node];
                    if (recovery_availability[node] !== true || 
                        typeof device !== 'string' || 
                        !device ||
                        Object.values(records).some(record => 
                            record.status === 'pending' && 
                            record.job.selected_node === node && 
                            record.job.selected_device_id !== device
                        ) ||
                        !manager.node_hat_reserve(node, device, recovery_space)) {
                        blocked.add(node);
                    }
                }
            } catch (error) {
                if (error instanceof (require('os').error) || 
                    error instanceof TypeError || 
                    error instanceof Error ||
                    error instanceof RangeError) {
                    recovering.forEach(node => blocked.add(node));
                } else {
                    throw error;
                }
            }
        }
        
        if (blocked.size > 0) {
            try {
                const availability = transport.available();
                const node_ids = availability.node_ids || {};
                const manager = batch_preparer.load_manager();
                const free = manager.node_speicherstatus();
                
                const candidates = ['node1','node2','node3','node4','node5','node6'].filter(node =>
                    !blocked.has(node) && 
                    availability[node] === true && 
                    typeof node_ids[node] === 'string' &&
                    node_ids[node] && 
                    manager.node_hat_reserve(node, node_ids[node], free)
                );
                
                const load = {};
                candidates.forEach(node => {
                    load[node] = Object.values(records).filter(record => 
                        record.status === 'pending' && record.job.selected_node === node
                    ).length;
                });
                
                if (!candidates.length && Object.values(records).some(record => 
                    record.status === 'pending' && blocked.has(record.job.selected_node))) {
                    dependabot_monitor.health('gateway_batch', `${run_id}/${attempt}`, 'node_pending_no_eligible_target');
                }
                
                for (const item of manifest.jobs) {
                    const jid = item.job_id;
                    const record = records[jid];
                    
                    if (record.status !== 'pending' || !blocked.has(record.job.selected_node)) continue;
                    
                    const supported = candidates.filter(node => 
                        record.job.source_contract_version !== 2 || ['node2','node3','node4','node6'].includes(node)
                    );
                    
                    if (!supported.length) continue;
                    
                    const node = supported.reduce((minNode, n) => 
                        load[n] < load[minNode] ? n : minNode
                    );
                    
                    const changed = batch_state.reassign_pending(run_id, attempt, jid, node, node_ids[node]);
                    if (changed) {
                        existing[jid] = changed;
                        records[jid] = { ...record, job: changed };
                        load[node] += 1;
                    }
                }
            } catch (error) {
                if (!(error instanceof (require('os').error) || 
                      error instanceof TypeError || 
                      error instanceof Error)) {
                    throw error;
                }
                // Keep blocked pending jobs and retry after the next health check.
            }
        }
        
        rebalance_pending(run_id, attempt, records, transport, blocked);
        
        Object.entries(records).forEach(([jid, record]) => {
            if (record.status === 'pending') existing[jid] = record.job;
        });
        
        // Reconcile separate nodes concurrently, while preserving per-node ordering.
        const groups = {};
        manifest.jobs.forEach(item => {
            const jid = item.job_id;
            if (records[jid].status !== "pending" && 
                !(["completed", "failed"].includes(records[jid].status) && !records[jid].released)) {
                const node = records[jid].job.selected_node;
                if (!groups[node]) groups[node] = [];
                groups[node].push(jid);
            }
        });
        
        const reconcile_group = async (ids) => {
            return Promise.all(ids.map(async jid => {
                const record = await batch_executor.execute_or_resume(run_id, attempt, existing[jid], transport);
                return [jid, record];
            }));
        };
        
        if (Object.keys(groups).length > 0) {
            const workers = Math.min(6, Object.keys(groups).length);
            const groupPromises = Object.values(groups).map(group => reconcile_group(group));
            const results = await Promise.all(groupPromises);
            
            results.flat().forEach(([jid, record]) => {
                records[jid] = record;
            });
        }
        
        const busy = new Set([
            ...Object.values(records)
                .filter(record => 
                    ["submitted", "unknown"].includes(record.status) ||
                    (["completed", "failed"].includes(record.status) && !record.released)
                )
                .map(record => record.job.selected_node),
            ...blocked
        ]);
        
        // Claim at most one pending job per free node, then submit nodes in parallel.
        const candidates = [];
        for (const item of manifest.jobs) {
            const jid = item.job_id;
            if (records[jid].status !== "pending") continue;
            
            const node = records[jid].job.selected_node;
            if (busy.has(node)) continue;
            
            busy.add(node);
            candidates.push(jid);
        }
        
        const submit = async (jid) => {
            const record = await batch_executor.execute_or_resume(run_id, attempt, existing[jid], transport);
            return [jid, record];
        };
        
        if (candidates.length > 0) {
            const workers = Math.min(6, candidates.length);
            const submitPromises = candidates.map(jid => submit(jid));
            const results = await Promise.all(submitPromises);
            
            results.forEach(([jid, record]) => {
                records[jid] = record;
            });
        }
        
        return manifest.jobs.map(item => records[item.job_id]);
    } finally {
        if (db) await db.close();
    }
}

module.exports = { process };
