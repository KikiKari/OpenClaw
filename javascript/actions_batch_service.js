#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "3378e9dde67c12955f677d2b6d2b42ea984f39ff744cd76667745b17e9278408", "source_sha256": "8f8a6b0dbd6de6cd3061742d10bee7ff634605d694ceb987db9352d7c390268f", "target_language": "javascript"}
// actions_batch_service.py — portiert nach javascript
// Quelle: python, OpenClaw@gateway1:work/abstractions-observer/actions_batch_service.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

/**
 * Gateway-side handling of authenticated Projects Actions batches.
 */

const fs = require('fs');
const path = require('path');
const crypto = require('crypto');

// Assuming these modules exist as JS equivalents
const batchCoordinator = require('./batch_coordinator');
const batchResults = require('./batch_results');
const githubResultOutbox = require('./github_result_outbox');
const secureResultChannel = require('./secure_result_channel');

const SCRIPTS = '/home/openclaw/.openclaw/workspace/skills/script-abstractions-manager/scripts';
const SIGNING_KEY = '/home/openclaw/.ssh/id_ed25519_openclaw_admin';

function requestIdentity(manifest) {
    // artifact_id is assigned by GitHub after the runner wrote request.json.
    const request = {};
    for (const [key, value] of Object.entries(manifest)) {
        if (key !== 'artifact_id') {
            request[key] = value;
        }
    }
    const encoded = JSON.stringify(request, Object.keys(request).sort());
    return {
        run_id: manifest.run_id,
        run_attempt: manifest.run_attempt,
        workflow_sha: manifest.workflow_sha,
        request_sha256: crypto.createHash('sha256').update(encoded).digest('hex')
    };
}

function gatewayTransport() {
    // Add SCRIPTS to module resolution paths if needed
    const modulePaths = module.paths;
    if (!modulePaths.includes(SCRIPTS)) {
        module.paths.unshift(SCRIPTS);
    }
    
    // Dynamic import for gateway_transport
    let GatewayTransport, gatewayToken;
    try {
        const gatewayModule = require('./gateway_transport');
        GatewayTransport = gatewayModule.GatewayTransport || gatewayModule.default || gatewayModule;
        gatewayToken = gatewayModule.gatewayToken || gatewayModule.gateway_token;
    } catch (e) {
        throw new Error(`Failed to load gateway_transport: ${e.message}`);
    }
    
    const token = gatewayToken ? gatewayToken() : null;
    const url = process.env.ABSTRACTIONS_GATEWAY_URL || 'http://127.0.0.1:18789/plugins/abstractions-transport';
    return new GatewayTransport({}, () => {}, url, token);
}

async function tick(manifest, token, { transport = null, signingKey = SIGNING_KEY, deliver = githubResultOutbox.deliver } = {}) {
    /** Advance a verified v2 batch; retry an already persisted result first. */
    if (!manifest.runner_public_key) {
        throw new Error('request lacks authenticated-result public key');
    }
    
    const runId = manifest.run_id;
    const attempt = manifest.run_attempt;
    
    if (githubResultOutbox.queued(runId, attempt)) {
        return (await deliver(runId, attempt, token)) ? 'delivered' : 'delivery_pending';
    }
    
    if (!fs.existsSync(signingKey)) {
        throw new Error('gateway signing key unavailable');
    }
    
    const records = await batchCoordinator.process(manifest, token, transport || gatewayTransport());
    
    if (records.some(record => !['completed', 'failed'].includes(record.status))) {
        return 'running';
    }
    
    if (records.some(record => !record.released)) {
        return 'cleanup_pending';
    }
    
    const payload = batchResults.build(manifest, records);
    const envelope = secureResultChannel.seal(
        payload,
        Buffer.from(manifest.runner_public_key, 'ascii'),
        requestIdentity(manifest),
        signingKey
    );
    
    githubResultOutbox.put(runId, attempt, manifest.workflow_sha, envelope);
    return (await deliver(runId, attempt, token)) ? 'delivered' : 'delivery_pending';
}

module.exports = {
    tick,
    requestIdentity,
    gatewayTransport
};
