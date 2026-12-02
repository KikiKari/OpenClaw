#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "a6900264cb6a8eee496a9a13c8002bdcfd9c92af1d34057f6422609a51791b62", "source_sha256": "1b3d4270ebf1e5e7b0b5c73ef171b82d09fdbe43acc20a1e2f8a8359f379ef7a", "target_language": "javascript"}
// batch_preparer.py — portiert nach javascript
// Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_preparer.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

/**
 * Prepare authenticated, content-checked Gateway translation jobs.
 */

const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const { URL } = require('url');
const { v5: uuidv5 } = require('uuid');

// Assuming these modules are available or need to be implemented
const { apiJson } = require('./github_actions_inbox');
const { validateJobs } = require('./github_actions_inbox');
const { connect } = require('./observation_queue');
const { ArtifactEvidence, excludeCredentialSource, isCredentialSourceExcluded, assessSourceExclusion } = require('./decision_policy');
const { propose } = require('./source_contract');

const SCRIPTS = path.join('/home/openclaw/.openclaw/workspace/skills/script-abstractions-manager/scripts');

class SourceExcluded extends Error {
    constructor(reason) {
        super(reason === 'source_contains_credentials' ? 'source contains excluded credentials' : reason);
        this.reason = reason;
    }
}

function loadManager() {
    const modulePath = path.join(SCRIPTS, 'ABSTRACTIONS_MANAGER.py');
    if (!fs.existsSync(modulePath)) {
        throw new Error('manager unavailable');
    }
    
    // In Node.js, we'd typically use a different approach for loading Python modules
    // This is a placeholder - you'd need to implement actual Python integration
    const manager = require('./ABSTRACTIONS_MANAGER'); // Assuming transpiled JS version exists
    return manager;
}

async function fetchSource(item, token, manager) {
    const encodedPath = encodeURIComponent(item.source_path).replace(/%2F/g, '/');
    const query = `ref=${encodeURIComponent(item.source_commit)}`;
    const url = `/repos/${item.source_repository}/contents/${encodedPath}?${query}`;
    
    const data = await apiJson(url, token);
    if (data.type !== 'file' || data.encoding !== 'base64') {
        throw new Error('source content unavailable');
    }
    
    const raw = Buffer.from(data.content, 'base64');
    const sha256 = crypto.createHash('sha256').update(raw).digest('hex');
    
    if (sha256 !== item.source_sha256) {
        throw new Error('source identity mismatch');
    }
    
    const ext = path.extname(item.source_path).toLowerCase();
    if (manager.QUELLSPRACHEN[ext] !== item.source_language) {
        throw new Error('source language mismatch');
    }
    
    const evidence = new ArtifactEvidence(
        item.source_repository,
        item.source_path,
        item.source_commit,
        item.source_sha256,
        'source_contains_credentials'
    );
    
    if (raw.length > manager.MAX_BYTES) {
        const large = new ArtifactEvidence(
            evidence.repository,
            evidence.path,
            evidence.commit_sha,
            evidence.content_sha256,
            'source_too_large'
        );
        const db = await connect();
        try {
            await assessSourceExclusion(db, large);
        } finally {
            await db.close();
        }
        throw new SourceExcluded('source_too_large');
    }
    
    const db = await connect();
    try {
        if (await isCredentialSourceExcluded(db, evidence)) {
            throw new SourceExcluded('source_contains_credentials');
        }
        
        let raiseAfterCommit = false;
        if (manager.enthaeltZugangsdaten(raw)) {
            // Detection follows verification of the exact source bytes.
            await excludeCredentialSource(db, evidence);
            raiseAfterCommit = true;
        }
        
        if (raiseAfterCommit) {
            throw new SourceExcluded('source_contains_credentials');
        }
    } finally {
        await db.close();
    }
    
    let text;
    try {
        text = raw.toString('utf8');
    } catch (err) {
        const invalid = new ArtifactEvidence(
            evidence.repository,
            evidence.path,
            evidence.commit_sha,
            evidence.content_sha256,
            'source_invalid_utf8'
        );
        const db = await connect();
        try {
            await assessSourceExclusion(db, invalid);
        } finally {
            await db.close();
        }
        throw new SourceExcluded('source_invalid_utf8');
    }
    
    if (!text.trim()) {
        const empty = new ArtifactEvidence(
            evidence.repository,
            evidence.path,
            evidence.commit_sha,
            evidence.content_sha256,
            'source_empty'
        );
        const db = await connect();
        try {
            await assessSourceExclusion(db, empty);
        } finally {
            await db.close();
        }
        throw new SourceExcluded('source_empty');
    }
    
    return text;
}

async function prepare(manifest, token, transport) {
    validateJobs(manifest.jobs, manifest.count);
    const manager = loadManager();
    const available = await transport.available();
    const nodeIds = available.node_ids;
    
    if (typeof nodeIds !== 'object' || nodeIds === null) {
        throw new Error('node identities unavailable');
    }
    
    const free = manager.nodeSpeicherstatus();
    const grouped = {};
    
    for (const item of manifest.jobs) {
        const identity = [
            item.source_repository,
            item.source_commit,
            item.source_path,
            item.source_sha256,
            item.source_language
        ].join('|');
        
        if (!grouped[identity]) {
            grouped[identity] = [];
        }
        grouped[identity].push(item);
    }
    
    const jobs = [];
    const assigned = {};
    
    // Each immutable source is independently checked before its translations
    // can be assigned. Parallel reads avoid serial repository/API latency.
    async function fetchGroup(items) {
        try {
            const text = await fetchSource(items[0], token, manager);
            return { text, error: null };
        } catch (error) {
            if (error instanceof SourceExcluded) {
                return { text: null, error };
            }
            throw error;
        }
    }
    
    const groups = Object.values(grouped);
    const checked = [];
    
    if (groups.length > 0) {
        // Process groups in parallel with limited concurrency
        const maxWorkers = Math.min(4, groups.length);
        const promises = [];
        
        for (let i = 0; i < groups.length; i += maxWorkers) {
            const batch = groups.slice(i, i + maxWorkers);
            const batchPromises = batch.map(group => fetchGroup(group));
            const batchResults = await Promise.all(batchPromises);
            checked.push(...batchResults);
        }
    }
    
    for (let i = 0; i < groups.length; i++) {
        const items = groups[i];
        const { text, error } = checked[i];
        
        if (error) {
            for (const item of items) {
                const attemptId = uuidv5(
                    `openclaw-actions:${manifest.run_id}:${manifest.run_attempt}:${item.job_id}`,
                    uuidv5.URL
                );
                jobs.push({
                    ...item,
                    attempt_id: attemptId,
                    excluded_reason: error.reason
                });
            }
            continue;
        }
        
        const permitted = new Set(manager.zielsprachenFuer(items[0].source_language, text));
        const eligibleItems = [];
        
        for (const item of items) {
            if (permitted.has(item.target_language)) {
                eligibleItems.push(item);
                continue;
            }
            
            const evidence = new ArtifactEvidence(
                item.source_repository,
                item.source_path,
                item.source_commit,
                item.source_sha256,
                'source_target_ineligible'
            );
            
            const db = await connect();
            try {
                await assessSourceExclusion(db, evidence);
            } finally {
                await db.close();
            }
            
            const attemptId = uuidv5(
                `openclaw-actions:${manifest.run_id}:${manifest.run_attempt}:${item.job_id}`,
                uuidv5.URL
            );
            
            jobs.push({
                ...item,
                attempt_id: attemptId,
                excluded_reason: 'source_target_ineligible'
            });
        }
        
        if (eligibleItems.length === 0) {
            continue;
        }
        
        const choices = ['node1', 'node2', 'node3', 'node4', 'node5', 'node6'];
        const eligible = choices.filter(n => 
            available[n] === true && 
            typeof nodeIds[n] === 'string' && 
            nodeIds[n] && 
            manager.nodeHatReserve(n, nodeIds[n], free)
        );
        
        if (eligible.length === 0) {
            throw new Error('no verified node has required storage reserve');
        }
        
        for (const item of eligibleItems) {
            // Balance new work only. Persisted attempts retain their original node.
            const node = eligible.reduce((minNode, current) => 
                (assigned[current] || 0) < (assigned[minNode] || 0) ? current : minNode
            , eligible[0]);
            
            assigned[node] = (assigned[node] || 0) + 1;
            
            // Recheck target eligibility for each source-target pair, especially CSS.
            if (!manager.zielsprachenFuer(item.source_language, text).includes(item.target_language)) {
                throw new Error('target not eligible for source');
            }
            
            const language = item.target_language;
            const attemptId = uuidv5(
                `openclaw-actions:${manifest.run_id}:${manifest.run_attempt}:${item.job_id}`,
                uuidv5.URL
            );
            
            const job = {
                job_id: item.job_id,
                attempt_id: attemptId,
                selected_node: node,
                selected_device_id: nodeIds[node],
                source: item.source_path,
                source_name: path.basename(item.source_path),
                source_text: text,
                source_sha256: item.source_sha256,
                source_language: item.source_language,
                target_language: language,
                target_description: manager.ZIELSPRACHEN[language].bezeichnung,
                system_prompt: manager.systemAnweisung(language),
                model_settings: {
                    models: Array.from(manager.MODELLE),
                    attempts: 2,
                    timeout_seconds: 60
                },
                markup_hint: manager.markupHinweis(item.source_language, language)
            };
            
            // Only nodes updated and restarted with v2 may receive a correction.
            if (['node2', 'node3', 'node4', 'node6'].includes(node)) {
                const correction = propose(text, item.source_sha256, item.source_language);
                if (correction) {
                    Object.assign(job, correction);
                }
            }
            
            jobs.push(job);
        }
    }
    
    return jobs;
}

module.exports = { prepare, SourceExcluded };
