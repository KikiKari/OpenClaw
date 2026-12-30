#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "96c8b13a3646b955afc466a58e125f0fc6bd745dfa108a65240cf509de6c561c", "source_sha256": "52d6d1d4069d14384532b4ca2506e00e112ec0ca541ea1bfc373d6236bb45acf", "target_language": "javascript"}
// gateway_transport.py — portiert nach javascript
// Quelle: python, workspace@local:skills/script-abstractions-manager/scripts/gateway_transport.py
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

'use strict';

const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const crypto = require('node:crypto');
const { performance } = require('node:perf_hooks');

const { can_retry_failed } = require('./model_phases');

class TransportUnresolved extends Error {
    constructor(message) {
        super(message);
        this.name = 'TransportUnresolved';
    }
}

const FAILURE_REASONS = new Set([
    'provider_billing', 'provider_authentication', 'provider_permission',
    'provider_rate_limit', 'provider_invalid_request', 'provider_model_unavailable',
    'provider_server_error', 'provider_timeout', 'provider_transport',
    'provider_invalid_response', 'provider_http_error', 'provider_response_too_large',
    'provider_invalid_json', 'provider_missing_fields', 'provider_incomplete_finish',
    'provider_empty_content', 'provider_usage_limit', 'worker_failed',
    'worker_input_or_system', 'worker_invalid_job', 'worker_node_mismatch',
    'worker_credential_missing', 'worker_invalid_settings', 'worker_response_too_large',
    'worker_exit_nonzero', 'worker_unavailable', 'worker_job_already_admitted',
    'worker_capacity', 'node_process_restarted', 'worker_invalid_response',
    'source_correction_unsupported', 'source_correction_source_hash_mismatch',
    'source_correction_corrected_hash_mismatch', 'source_correction_rejected'
]);

function isObject(value) {
    return value !== null && typeof value === 'object' && !Array.isArray(value);
}

function failure_reason(status) {
    const reason = isObject(status) ? status.reason : undefined;
    return typeof reason === 'string' && FAILURE_REASONS.has(reason) ? reason : 'unspecified';
}

function safe_diagnostics(status) {
    const raw = isObject(status) ? status.diagnostics ?? [] : [];
    if (!Array.isArray(raw)) return [];

    const result = [];
    for (const item of raw.slice(0, 48)) {
        if (!isObject(item)) continue;

        const { model, provider, reason } = item;
        if (typeof model !== 'string' || !/^[A-Za-z0-9_.:/-]{1,160}$/.test(model) ||
            !['openai', 'openrouter', 'ollama', 'docker'].includes(provider) ||
            !FAILURE_REASONS.has(reason)) {
            continue;
        }

        const detail = { model, provider, reason };
        const code = item.http_status;
        if (Number.isInteger(code) && code >= 100 && code <= 599) {
            detail.http_status = code;
        }

        const errorCode = item.error_code;
        if (Number.isInteger(errorCode) && errorCode >= -2147483648 && errorCode <= 2147483647) {
            detail.error_code = errorCode;
        } else if (typeof errorCode === 'string' &&
                   /^[A-Za-z0-9_][A-Za-z0-9_:.-]{0,127}$/.test(errorCode) &&
                   !/^(?:sk[-_]|gh[pousr]_|github_pat_|tvly-|fc-|xox[baprs]-)/i.test(errorCode)) {
            detail.error_code = errorCode;
        }

        const errorType = item.error_type;
        if (typeof errorType === 'string' &&
            /^[A-Za-z0-9_][A-Za-z0-9_:.-]{0,127}$/.test(errorType) &&
            !/^(?:sk[-_]|gh[pousr]_|github_pat_|tvly-|fc-|xox[baprs]-)/i.test(errorType)) {
            detail.error_type = errorType;
        }

        result.push(detail);
    }
    return result;
}

function log_diagnostics(node, status) {
    if (!['node1', 'node2', 'node3', 'node4', 'node5', 'node6'].includes(node)) return;

    for (const item of safe_diagnostics(status)) {
        const code = item.error_code ?? 'unknown';
        const errorType = item.error_type ?? 'unknown';
        const codeKind = Number.isInteger(item.error_code) ? 'integer' : 'string';
        console.warn(
            'provider_detail node=%s model=%s provider=%s reason=%s http=%s code=%s error_type=%s code_kind=%s',
            node,
            item.model,
            item.provider,
            item.reason,
            item.http_status ?? 0,
            code,
            errorType,
            codeKind
        );
    }
}

function gateway_token() {
    const environmentToken = (process.env.OPENCLAW_GATEWAY_TOKEN ?? '').trim();
    if (environmentToken) return environmentToken;

    const configPath = process.env.OPENCLAW_CONFIG_PATH ||
        path.join(os.homedir(), '.openclaw', 'openclaw.json');

    try {
        const config = JSON.parse(fs.readFileSync(configPath, 'utf8'));
        const token = config?.gateway?.auth?.token;
        return typeof token === 'string' && !token.startsWith('${') ? token.trim() : '';
    } catch {
        return '';
    }
}

async function default_opener(request, timeout) {
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), timeout * 1000);
    try {
        const response = await fetch(request.url, {
            method: 'POST',
            headers: request.headers,
            body: request.data,
            signal: controller.signal
        });

        return {
            async read(limit) {
                if (!response.body) return Buffer.alloc(0);
                const reader = response.body.getReader();
                const chunks = [];
                let total = 0;

                try {
                    while (true) {
                        const { done, value } = await reader.read();
                        if (done) break;
                        const chunk = Buffer.from(value);
                        chunks.push(chunk);
                        total += chunk.length;
                        if (total >= limit) {
                            await reader.cancel();
                            break;
                        }
                    }
                } finally {
                    clearTimeout(timer);
                }
                return Buffer.concat(chunks, total);
            }
        };
    } catch (error) {
        clearTimeout(timer);
        throw error;
    }
}

class GatewayTransport {
    constructor(state, save, url, token, {
        timeout = 3900,
        interval = 3,
        opener = default_opener,
        clock = () => performance.now() / 1000,
        sleep = seconds => new Promise(resolve => setTimeout(resolve, seconds * 1000))
    } = {}) {
        let parsed;
        try {
            parsed = new URL(url);
        } catch {
            throw new TypeError('invalid Gateway URL');
        }

        if (!['http:', 'https:'].includes(parsed.protocol) || !parsed.hostname) {
            throw new TypeError('invalid Gateway URL');
        }
        const hostname = parsed.hostname.replace(/^\[|\]$/g, '');
        if (parsed.protocol === 'http:' &&
            !['127.0.0.1', 'localhost', '::1'].includes(hostname)) {
            throw new TypeError('unencrypted Gateway must use loopback');
        }
        if (typeof token !== 'string' || !token.trim() || timeout <= 0 || interval <= 0) {
            throw new TypeError('Gateway token and positive timeouts required');
        }

        this.state = state;
        this.save = save;
        this.url = url;
        this.token = token.trim();
        this.timeout = timeout;
        this.interval = interval;
        this.opener = opener;
        this.clock = clock;
        this.sleep = sleep;
    }

    async _request(node, request, device_id = null) {
        const payload = Buffer.from(JSON.stringify({
            node,
            device_id,
            request
        }), 'utf8');

        const req = {
            url: this.url,
            data: payload,
            headers: {
                Authorization: `Bearer ${this.token}`,
                'Content-Type': 'application/json'
            }
        };

        try {
            const result = await this.opener(req, node === 'node4' ? 150 : 40);
            const raw = await result.read(4_000_001);
            const buffer = Buffer.isBuffer(raw) ? raw : Buffer.from(raw);
            if (buffer.length > 4_000_000) {
                throw new Error('response too large');
            }

            const data = JSON.parse(buffer.toString('utf8'));
            if (!isObject(data) || !Object.prototype.hasOwnProperty.call(data, 'result')) {
                throw new Error('invalid gateway response');
            }
            if (device_id !== null && data.device_id !== device_id) {
                throw new Error('gateway device identity mismatch');
            }
            return data.result;
        } catch (error) {
            throw new TransportUnresolved('Gateway request failed', { cause: error });
        }
    }

    async available() {
        const result = await this._request('node1', { operation: 'availability' });
        if (!isObject(result)) {
            throw new TransportUnresolved('invalid node availability');
        }
        return result;
    }

    async _release(original, entry) {
        if (entry.released) return;

        let result;
        try {
            result = await this._request(original.selected_node, {
                operation: 'release',
                job_id: original.job_id,
                attempt_id: original.attempt_id
            }, original.selected_device_id);
        } catch (error) {
            if (error instanceof TransportUnresolved) return;
            throw error;
        }

        if (isObject(result) && result.status === 'released' &&
            ['job_id', 'attempt_id', 'selected_node', 'target_language']
                .every(key => result[key] === original[key])) {
            entry.released = true;
            await this.save(this.state);
        }
    }

    async reconcile_node(node, device, budget = 8) {
        const candidates = [];
        const entries = this.state.auftraege ?? {};

        for (const [key, entry] of Object.entries(entries)) {
            if (!isObject(entry) || entry.released) continue;
            const job = entry.job || {};
            if (job.selected_node === node &&
                job.selected_device_id === device &&
                ['submitted', 'unknown', 'completed', 'failed', 'rejected'].includes(entry.status)) {
                candidates.push([key, entry, job]);
            }
        }

        candidates.reverse();
        const current = this.state.modellzyklus?.start;
        if (current !== undefined && current !== null) {
            candidates.sort((left, right) => {
                const leftMatch = left[2].model_cycle === current;
                const rightMatch = right[2].model_cycle === current;
                return Number(rightMatch) - Number(leftMatch);
            });
        }

        const cursor = this._cursor ?? {};
        this._cursor = cursor;
        const old = candidates.slice(4);
        const start = (cursor[node] ?? 0) % Math.max(1, old.length);
        cursor[node] = start + Math.max(1, budget - 4);

        let busy = 0;
        const rotatedOld = old.length
            ? old.slice(start).concat(old.slice(0, start))
            : [];
        const selected = candidates.slice(0, 4).concat(rotatedOld).slice(0, budget);

        for (const [key, entry, job] of selected) {
            const required = [
                'source_sha256', 'target_language', 'attempt_id', 'job_id', 'selected_node'
            ];
            if (!required.every(name => job[name]) ||
                key !== `${job.source_sha256}:${job.target_language}`) {
                continue;
            }

            const source = job.original_source_text || job.source_text;
            if (typeof source !== 'string' ||
                crypto.createHash('sha256').update(source, 'utf8').digest('hex') !== job.source_sha256) {
                continue;
            }

            let status;
            try {
                status = await this._request(node, {
                    operation: 'status',
                    job_id: job.job_id,
                    attempt_id: job.attempt_id
                }, device);
            } catch (error) {
                if (error instanceof TransportUnresolved) return 4;
                throw error;
            }

            if (!isObject(status) ||
                required.slice(1).some(name => status[name] !== job[name])) {
                continue;
            }

            const state = status.status;
            if (state === 'running') {
                busy += 1;
                continue;
            }
            if (state === 'released') {
                if (['completed', 'failed', 'unknown', 'rejected'].includes(entry.status)) {
                    entry.released = true;
                    await this.save(this.state);
                }
                continue;
            }
            if (state === 'unknown' && status.reason !== 'node_process_restarted') {
                busy += 1;
                continue;
            }
            if (!['completed', 'failed', 'unknown'].includes(state)) continue;

            if (['submitted', 'unknown'].includes(entry.status)) {
                try {
                    await this._consume_terminal(job, entry, status);
                } catch (error) {
                    if (!(error instanceof TransportUnresolved)) throw error;
                    if (entry.status !== state) continue;
                }

                if (state === 'unknown') {
                    entry.reconciliation = {
                        worker_status: 'unknown',
                        reason: 'node_process_restarted',
                        observed_at: Date.now() / 1000
                    };
                    await this.save(this.state);
                }
            }

            if (entry.status === state || (state === 'completed' && entry.status === 'rejected')) {
                await this._release(job, entry);
            }
        }

        return busy;
    }

    async release_pending() {
        for (const entry of Object.values(this.state.auftraege ?? {})) {
            if (isObject(entry) &&
                ['completed', 'rejected', 'failed'].includes(entry.status) &&
                isObject(entry.job)) {
                await this._release(entry.job, entry);
            }
        }
    }

    async reject(job, reason) {
        const key = `${job.source_sha256}:${job.target_language}`;
        const entry = this.state.auftraege?.[key];
        if (!isObject(entry) || entry.status !== 'completed') return;

        if (entry.job?.attempt_id !== job.attempt_id) {
            throw new TransportUnresolved('rejected attempt identity mismatch');
        }

        entry.status = 'rejected';
        entry.validation_error = String(reason).slice(0, 500);
        await this.save(this.state);
    }

    async call(job) {
        if (!job.source_sha256 || !job.target_language || !job.selected_device_id) {
            throw new TypeError('missing source identity');
        }

        const key = `${job.source_sha256}:${job.target_language}`;
        const entries = this.state.auftraege ?? (this.state.auftraege = {});
        let entry = entries[key];

        const nextPhase = can_retry_failed(entry, job.model_phase);
        const authorizedMissing = isObject(entry) && entry.status === 'retry_authorized_missing';

        let fresh;
        if (isObject(entry) &&
            (entry.status === 'rejected' || nextPhase || authorizedMissing)) {
            if (!authorizedMissing) {
                await this._release(entry.job, entry);
                if (!entry.released) {
                    throw new TransportUnresolved('previous attempt release is unresolved');
                }
            }

            const previous = entry;
            const original = { ...job, attempt_id: crypto.randomUUID() };
            entry = {
                job: original,
                status: 'submitted',
                previous_attempts: (previous.previous_attempts ?? []).concat([{
                    job_id: previous.job?.job_id,
                    attempt_id: previous.job?.attempt_id,
                    selected_node: previous.job?.selected_node,
                    status: previous.status,
                    model_phase: previous.job?.model_phase,
                    validation_error: previous.validation_error,
                    reconciliation: previous.reconciliation
                }])
            };
            entries[key] = entry;
            await this.save(this.state);
            fresh = true;
        } else {
            fresh = entry === undefined;
        }

        if (entry === undefined) {
            const original = { ...job, attempt_id: crypto.randomUUID() };
            entry = { job: original, status: 'submitted' };
            entries[key] = entry;
            await this.save(this.state);
        }

        const original = entry.job;
        Object.assign(job, original);

        if (entry.released && entry.status === 'unknown') {
            throw new TransportUnresolved('attempt requires reconciliation');
        }
        if (entry.response !== undefined && entry.response !== null) {
            await this._release(original, entry);
            return entry.response;
        }
        if (entry.status === 'failed') {
            throw new TransportUnresolved('attempt requires reconciliation');
        }

        let status = null;
        if (fresh) {
            try {
                status = await this._request(original.selected_node, {
                    operation: 'execute',
                    job: original
                }, original.selected_device_id);
            } catch (error) {
                if (!(error instanceof TransportUnresolved)) throw error;
                // The request may have been accepted. Query, never resend.
            }
        }

        const deadline = this.clock() + this.timeout;
        while (true) {
            if (status === null || status === undefined) {
                status = await this._request(original.selected_node, {
                    operation: 'status',
                    job_id: original.job_id,
                    attempt_id: original.attempt_id
                }, original.selected_device_id);
            }

            if (!isObject(status)) {
                throw new TransportUnresolved('attempt is not known by the node');
            }
            if (['job_id', 'attempt_id', 'selected_node', 'target_language']
                .some(key => status[key] !== original[key])) {
                throw new TransportUnresolved('status identity mismatch');
            }

            const state = status.status;
            if (['completed', 'failed', 'unknown'].includes(state)) {
                return await this._consume_terminal(original, entry, status);
            }
            if (state !== 'running' || this.clock() >= deadline) {
                throw new TransportUnresolved('attempt is unresolved');
            }

            await this.sleep(this.interval);
            status = null;
        }
    }

    async submit(job) {
        return this.call(job);
    }

    async _consume_terminal(original, entry, status) {
        const state = status.status;
        if (state === 'completed') {
            const response = status.response;
            if (!isObject(response) || response.status !== 'ok' ||
                ['job_id', 'selected_node', 'target_language']
                    .some(key => response[key] !== original[key]) ||
                typeof response.code !== 'string' || !response.code.trim()) {
                throw new TransportUnresolved('invalid translation result');
            }

            entry.response = response;
            entry.status = 'completed';
            await this.save(this.state);
            log_diagnostics(original.selected_node, response);
            await this._release(original, entry);
            return response;
        }

        if (state === 'failed' || state === 'unknown') {
            entry.status = state;
            entry.failure_reason = failure_reason(status);
            entry.diagnostics = safe_diagnostics(status);
            if (state === 'failed') {
                entry.failed_at = Date.now() / 1000;
            }
            await this.save(this.state);
            log_diagnostics(original.selected_node, status);

            if (state === 'failed') {
                await this._release(original, entry);
            }
            throw new TransportUnresolved(`worker_${state}:${entry.failure_reason}`);
        }
    }
}

module.exports = {
    TransportUnresolved,
    FAILURE_REASONS,
    failure_reason,
    safe_diagnostics,
    log_diagnostics,
    gateway_token,
    GatewayTransport
};
