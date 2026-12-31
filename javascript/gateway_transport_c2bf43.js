#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "93400f687f6a4f88c693803658fea957e03148b299000fd6b434578d983048b9", "source_sha256": "c2bf4314bea1e57db0eeef7f1f016888c3b4d90cdcde00ddf26f1214eb23cdaa", "target_language": "javascript"}
// gateway_transport.py — portiert nach javascript
// Quelle: python, Manager: gateway_transport.py
// Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

'use strict';

const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const crypto = require('node:crypto');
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
  'source_correction_corrected_hash_mismatch', 'source_correction_rejected',
]);

function isRecord(value) {
  return value !== null && typeof value === 'object' && !Array.isArray(value);
}

function failure_reason(status) {
  const reason = isRecord(status) ? status.reason : undefined;
  return typeof reason === 'string' && FAILURE_REASONS.has(reason)
    ? reason
    : 'unspecified';
}

function safe_diagnostics(status) {
  const raw = isRecord(status) ? (status.diagnostics ?? []) : [];
  if (!Array.isArray(raw)) return [];

  const result = [];
  for (const item of raw.slice(0, 48)) {
    if (!isRecord(item)) continue;

    const { model, provider, reason } = item;
    if (
      typeof model !== 'string' ||
      !/^[A-Za-z0-9_.:/-]{1,160}$/.test(model) ||
      !['openai', 'openrouter', 'ollama', 'docker'].includes(provider) ||
      (!FAILURE_REASONS.has(reason) && reason !== 'provider_success')
    ) {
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
    } else if (
      typeof errorCode === 'string' &&
      /^[A-Za-z0-9_][A-Za-z0-9_:.-]{0,127}$/.test(errorCode) &&
      !/^(?:sk[-_]|gh[pousr]_|github_pat_|tvly-|fc-|xox[baprs]-)/i.test(errorCode)
    ) {
      detail.error_code = errorCode;
    }

    const errorType = item.error_type;
    if (
      typeof errorType === 'string' &&
      /^[A-Za-z0-9_][A-Za-z0-9_:.-]{0,127}$/.test(errorType) &&
      !/^(?:sk[-_]|gh[pousr]_|github_pat_|tvly-|fc-|xox[baprs]-)/i.test(errorType)
    ) {
      detail.error_type = errorType;
    }

    result.push(detail);
  }

  return result;
}

function available_models(state, node, models, now = Date.now() / 1000) {
  const blocked = state?.provider_retry_after?.[node] ?? {};
  return models.filter(
    (model) => model.endsWith(':free') || (blocked[model.split('/', 1)[0]] ?? 0) <= now,
  );
}

function record_attempt(state, original, entry, status, now = Date.now() / 1000) {
  const node = original.selected_node;
  state.provider_retry_after ??= {};
  state.provider_retry_after[node] ??= {};
  const blocked = state.provider_retry_after[node];

  entry.diagnostics = safe_diagnostics(status);
  for (const detail of entry.diagnostics) {
    const provider = detail.provider;
    if (!['openrouter', 'openai'].includes(provider) || detail.model.endsWith(':free')) {
      continue;
    }

    if (
      detail.http_status === 402 ||
      detail.reason === 'provider_billing' ||
      [
        'insufficient_quota',
        'credit_balance_exhausted',
        'project_spend_limit_exceeded',
        'organization_spend_limit_exceeded',
      ].includes(detail.error_code)
    ) {
      blocked[provider] = now + 300;
    } else if (detail.reason === 'provider_success') {
      delete blocked[provider];
    }
  }

  entry.observed_at = now;
}

function log_diagnostics(node, status) {
  if (!['node1', 'node2', 'node3', 'node4', 'node5', 'node6'].includes(node)) return;

  for (const item of safe_diagnostics(status)) {
    if (item.reason === 'provider_success') continue;
    const codeKind = Number.isInteger(item.error_code) ? 'integer' : 'string';
    console.warn(
      'provider_detail node=%s model=%s provider=%s reason=%s http=%s code=%s error_type=%s code_kind=%s',
      node,
      item.model,
      item.provider,
      item.reason,
      item.http_status ?? 0,
      item.error_code ?? 'unknown',
      item.error_type ?? 'unknown',
      codeKind,
    );
  }
}

function gateway_token() {
  const envToken = (process.env.OPENCLAW_GATEWAY_TOKEN ?? '').trim();
  if (envToken) return envToken;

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
  return fetch(request.url, {
    method: 'POST',
    headers: request.headers,
    body: request.body,
    signal: AbortSignal.timeout(timeout * 1000),
  });
}

async function read_response(result, limit) {
  if (result && typeof result.read === 'function') {
    return await result.read(limit);
  }

  if (Buffer.isBuffer(result) || result instanceof Uint8Array) {
    return Buffer.from(result).subarray(0, limit);
  }

  if (result && result.body && typeof result.body.getReader === 'function') {
    const reader = result.body.getReader();
    const chunks = [];
    let size = 0;

    while (size < limit) {
      const { done, value } = await reader.read();
      if (done) break;
      const chunk = Buffer.from(value);
      const remaining = limit - size;
      chunks.push(chunk.subarray(0, remaining));
      size += Math.min(chunk.length, remaining);
      if (chunk.length > remaining) {
        await reader.cancel();
        break;
      }
    }

    return Buffer.concat(chunks, size);
  }

  if (result && typeof result.arrayBuffer === 'function') {
    return Buffer.from(await result.arrayBuffer()).subarray(0, limit);
  }

  throw new TypeError('invalid response object');
}

class GatewayTransport {
  constructor(state, save, url, token, {
    timeout = 3900,
    interval = 3,
    opener = default_opener,
    clock = () => Number(process.hrtime.bigint()) / 1e9,
    sleep = (seconds) => new Promise((resolve) => setTimeout(resolve, seconds * 1000)),
  } = {}) {
    let parsed;
    try {
      parsed = new URL(url);
    } catch {
      throw new TypeError('invalid Gateway URL');
    }

    const hostname = parsed.hostname.replace(/^\[|\]$/g, '');
    if (!['http:', 'https:'].includes(parsed.protocol) || !hostname) {
      throw new TypeError('invalid Gateway URL');
    }
    if (parsed.protocol === 'http:' && !['127.0.0.1', 'localhost', '::1'].includes(hostname)) {
      throw new TypeError('unencrypted Gateway must use loopback');
    }
    if (!String(token).trim() || timeout <= 0 || interval <= 0) {
      throw new TypeError('Gateway token and positive timeouts required');
    }

    this.state = state;
    this.save = save;
    this.url = url;
    this.token = String(token).trim();
    this.timeout = timeout;
    this.interval = interval;
    this.opener = opener;
    this.clock = clock;
    this.sleep = sleep;
    this._cursor = {};
  }

  async _request(node, request, device_id = null) {
    const payload = Buffer.from(JSON.stringify({
      node,
      device_id,
      request,
    }), 'utf8');

    const req = {
      url: this.url,
      body: payload,
      headers: {
        Authorization: `Bearer ${this.token}`,
        'Content-Type': 'application/json',
      },
    };

    try {
      const result = await this.opener(req, node === 'node4' ? 150 : 40);
      const raw = await read_response(result, 4_000_001);
      if (raw.length > 4_000_000) {
        throw new TypeError('response too large');
      }

      const data = JSON.parse(Buffer.from(raw).toString('utf8'));
      if (!isRecord(data) || !Object.hasOwn(data, 'result')) {
        throw new TypeError('invalid gateway response');
      }
      if (device_id !== null && data.device_id !== device_id) {
        throw new TypeError('gateway device identity mismatch');
      }
      return data.result;
    } catch (error) {
      throw new TransportUnresolved('Gateway request failed', { cause: error });
    }
  }

  async available() {
    const result = await this._request('node1', { operation: 'availability' });
    if (!isRecord(result)) {
      throw new TransportUnresolved('invalid node availability');
    }
    return result;
  }

  async _release(original, entry) {
    if (entry.released) return;

    let result;
    try {
      result = await this._request(
        original.selected_node,
        {
          operation: 'release',
          job_id: original.job_id,
          attempt_id: original.attempt_id,
        },
        original.selected_device_id,
      );
    } catch (error) {
      if (error instanceof TransportUnresolved) return;
      throw error;
    }

    if (
      isRecord(result) &&
      result.status === 'released' &&
      ['job_id', 'attempt_id', 'selected_node', 'target_language']
        .every((key) => result[key] === original[key])
    ) {
      entry.released = true;
      await this.save(this.state);
    }
  }

  async reconcile_node(node, device, budget = 8) {
    // Begrenzter Statusdurchlauf. Während der Wiederherstellung niemals execute senden.
    const candidates = [];
    for (const [key, entry] of Object.entries(this.state.auftraege ?? {})) {
      if (!isRecord(entry) || entry.released) continue;

      const job = entry.job || {};
      if (
        job.selected_node === node &&
        job.selected_device_id === device &&
        ['submitted', 'unknown', 'completed', 'failed', 'rejected'].includes(entry.status)
      ) {
        candidates.push([key, entry, job]);
      }
    }

    // Aktuelle Arbeit bevorzugen und ältere Versuche rotieren, ohne die Weiterleitung zu blockieren.
    candidates.reverse();
    const current = this.state.modellzyklus?.start;
    if (current !== undefined && current !== null) {
      candidates.sort((a, b) => {
        const aCurrent = a[2].model_cycle === current;
        const bCurrent = b[2].model_cycle === current;
        return Number(bCurrent) - Number(aCurrent);
      });
    }

    const old = candidates.slice(4);
    const start = (this._cursor[node] ?? 0) % Math.max(1, old.length);
    this._cursor[node] = start + Math.max(1, budget - 4);
    let busy = 0;

    const ordered = candidates.slice(0, 4)
      .concat(old.slice(start), old.slice(0, start))
      .slice(0, budget);

    for (const [key, entry, job] of ordered) {
      const required = [
        'source_sha256',
        'target_language',
        'attempt_id',
        'job_id',
        'selected_node',
      ];
      if (!required.every((field) => job[field]) ||
          key !== `${job.source_sha256}:${job.target_language}`) {
        continue;
      }

      const source = job.original_source_text || job.source_text;
      if (
        typeof source !== 'string' ||
        crypto.createHash('sha256').update(source).digest('hex') !== job.source_sha256
      ) {
        continue;
      }

      let status;
      try {
        status = await this._request(
          node,
          {
            operation: 'status',
            job_id: job.job_id,
            attempt_id: job.attempt_id,
          },
          device,
        );
      } catch (error) {
        if (error instanceof TransportUnresolved) return 4;
        throw error;
      }

      if (
        !isRecord(status) ||
        !required.slice(1).every((field) => status[field] === job[field])
      ) {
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
            observed_at: Date.now() / 1000,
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
      if (
        isRecord(entry) &&
        ['completed', 'rejected', 'failed'].includes(entry.status) &&
        isRecord(entry.job)
      ) {
        await this._release(entry.job, entry);
      }
    }
  }

  async reject(job, reason) {
    // Eine abgeschlossene, durch Validierung abgelehnte Antwort vor dem erneuten Versuch speichern.
    const key = `${job.source_sha256}:${job.target_language}`;
    const entry = this.state.auftraege?.[key];
    if (!isRecord(entry) || entry.status !== 'completed') return;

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
    this.state.auftraege ??= {};
    const entries = this.state.auftraege;
    let entry = entries[key];

    // Ein endgültiger Worker-Fehler kann nach Freigabe zu einer anderen expliziten Modellphase wechseln.
    // Unbekannte oder laufende Versuche wechseln niemals die Phase.
    const nextPhase = can_retry_failed(entry, job.model_phase);
    const authorizedMissing = isRecord(entry) && entry.status === 'retry_authorized_missing';
    let fresh;

    if (
      isRecord(entry) &&
      (entry.status === 'rejected' || nextPhase || authorizedMissing)
    ) {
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
          diagnostics: previous.diagnostics ?? [],
          observed_at: previous.observed_at,
          accepted: previous.accepted ?? false,
          released: previous.released ?? false,
          validation_error: previous.validation_error,
          reconciliation: previous.reconciliation,
        }]),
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
      // Schlägt dieses Speichern fehl, darf keine entfernte Übermittlung erfolgen.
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
        status = await this._request(
          original.selected_node,
          { operation: 'execute', job: original },
          original.selected_device_id,
        );
      } catch (error) {
        if (!(error instanceof TransportUnresolved)) throw error;
        // Die Anfrage könnte angenommen worden sein. Abfragen, niemals erneut senden.
      }
    }

    const deadline = this.clock() + this.timeout;
    while (true) {
      if (status === null) {
        status = await this._request(
          original.selected_node,
          {
            operation: 'status',
            job_id: original.job_id,
            attempt_id: original.attempt_id,
          },
          original.selected_device_id,
        );
      }

      if (!isRecord(status)) {
        throw new TransportUnresolved('attempt is not known by the node');
      }
      if (
        ['job_id', 'attempt_id', 'selected_node', 'target_language']
          .some((field) => status[field] !== original[field])
      ) {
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

  async _consume_terminal(original, entry, status) {
    const state = status.status;

    if (state === 'completed') {
      const response = status.response;
      if (
        !isRecord(response) ||
        response.status !== 'ok' ||
        ['job_id', 'selected_node', 'target_language']
          .some((field) => response[field] !== original[field]) ||
        typeof response.code !== 'string' ||
        !response.code.trim()
      ) {
        throw new TransportUnresolved('invalid translation result');
      }

      record_attempt(this.state, original, entry, response);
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
      record_attempt(this.state, original, entry, status);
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

    throw new TransportUnresolved('attempt is unresolved');
  }
}

module.exports = {
  TransportUnresolved,
  FAILURE_REASONS,
  failure_reason,
  safe_diagnostics,
  available_models,
  record_attempt,
  log_diagnostics,
  gateway_token,
  GatewayTransport,
};
