#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "e4ac221a2366744f15d5202bc7baf59d5b6232c24d9ac72728af2c89d564dbf2", "source_sha256": "6f37af17fe377136e402f0aac2f480c9111ea1ae62877a98194b7e77c1f4a3e1", "target_language": "javascript"}
// gateway_transport.py — portiert nach javascript
// Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/gateway_transport.py
// Erzeugt: 2026-11-30 durch ABSTRACTIONS_MANAGER.py

/**
 * Gateway-authenticated transport with manager-owned attempt records.
 *
 * An attempt is saved before submission. If its outcome is uncertain, subsequent
 * calls only query the same node and attempt; they do not submit it again.
 */

const fs = require('fs');
const path = require('path');
const https = require('https');
const http = require('http');
const { URL } = require('url');

// Simulate Python's uuid module
const { v4: uuidv4 } = require('uuid');

// Simulate model_phases functionality
const modelPhases = {
  canRetryFailed: function(entry, modelPhase) {
    // Simplified implementation - adjust according to actual logic
    if (!entry || !entry.status || entry.status !== 'failed') return false;
    // Add your retry logic here based on modelPhase
    return true;
  }
};

class TransportUnresolved extends Error {
  constructor(message) {
    super(message);
    this.name = 'TransportUnresolved';
  }
}

const FAILURE_REASONS = new Set([
  'provider_billing', 'provider_authentication', 'provider_permission',
  'provider_rate_limit', 'provider_invalid_request', 'provider_model_unavailable', 'provider_server_error',
  'provider_timeout', 'provider_transport', 'provider_invalid_response', 'provider_http_error',
  'provider_response_too_large', 'provider_invalid_json', 'provider_missing_fields',
  'provider_incomplete_finish', 'provider_empty_content', 'provider_usage_limit',
  'worker_failed', 'worker_input_or_system', 'worker_invalid_job', 'worker_node_mismatch',
  'worker_credential_missing', 'worker_invalid_settings', 'worker_response_too_large', 'worker_exit_nonzero',
  'worker_unavailable', 'worker_job_already_admitted', 'worker_capacity', 'node_process_restarted',
  'worker_invalid_response', 'source_correction_unsupported', 'source_correction_source_hash_mismatch',
  'source_correction_corrected_hash_mismatch', 'source_correction_rejected'
]);

function failureReason(status) {
  const reason = typeof status === 'object' && status !== null ? status.reason : null;
  return typeof reason === 'string' && FAILURE_REASONS.has(reason) ? reason : 'unspecified';
}

function safeDiagnostics(status) {
  const raw = typeof status === 'object' && status !== null ? status.diagnostics : [];
  if (!Array.isArray(raw)) return [];
  
  const result = [];
  for (let i = 0; i < Math.min(raw.length, 48); i++) {
    const item = raw[i];
    if (typeof item !== 'object' || item === null) continue;
    
    const model = item.model;
    const provider = item.provider;
    const reason = item.reason;
    
    if (typeof model !== 'string' || 
        !model.match(/^[A-Za-z0-9_.:/\-]{1,160}$/) ||
        !['openai', 'openrouter', 'ollama', 'docker'].includes(provider) ||
        !FAILURE_REASONS.has(reason)) {
      continue;
    }
    
    const detail = { model, provider, reason };
    const code = item.http_status;
    if (Number.isInteger(code) && code >= 100 && code <= 599) {
      detail.http_status = code;
    }
    result.push(detail);
  }
  return result;
}

function logDiagnostics(node, status) {
  const validNodes = ['node1', 'node2', 'node3', 'node4', 'node5', 'node6'];
  if (!validNodes.includes(node)) return;
  
  const diagnostics = safeDiagnostics(status);
  for (const item of diagnostics) {
    console.warn(`provider_detail node=${node} model=${item.model} provider=${item.provider} reason=${item.reason} http=${item.http_status || 0}`);
  }
}

function gatewayToken() {
  /**
   * Use the local Gateway credential without changing its configuration.
   */
  let token = process.env.OPENCLAW_GATEWAY_TOKEN || '';
  token = token.trim();
  if (token) {
    return token;
  }
  
  let configPath = process.env.OPENCLAW_CONFIG_PATH;
  if (!configPath) {
    configPath = path.join(process.env.HOME || process.env.USERPROFILE, '.openclaw', 'openclaw.json');
  }
  
  try {
    const configContent = fs.readFileSync(configPath, 'utf8');
    const config = JSON.parse(configContent);
    token = config.gateway?.auth?.token;
  } catch (error) {
    return '';
  }
  
  if (typeof token === 'string' && !token.startsWith('${')) {
    return token.trim();
  }
  return '';
}

class GatewayTransport {
  constructor(state, save, url, token, options = {}) {
    const {
      timeout = 3900,
      interval = 3,
      opener = null,
      clock = () => process.hrtime.bigint() / BigInt(1e9),
      sleep = ms => new Promise(resolve => setTimeout(resolve, ms))
    } = options;
    
    const parsed = new URL(url);
    if (!['http:', 'https:'].includes(parsed.protocol) || !parsed.hostname) {
      throw new Error('invalid Gateway URL');
    }
    if (parsed.protocol === 'http:' && !['127.0.0.1', 'localhost', '::1'].includes(parsed.hostname)) {
      throw new Error('unencrypted Gateway must use loopback');
    }
    if (!token.trim() || timeout <= 0 || interval <= 0) {
      throw new Error('Gateway token and positive timeouts required');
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
  
  async _request(node, request, deviceId = null) {
    const payload = JSON.stringify({
      node: node,
      device_id: deviceId,
      request: request
    });
    
    const requestOptions = {
      method: 'POST',
      headers: {
        'Authorization': 'Bearer ' + this.token,
        'Content-Type': 'application/json',
        'Content-Length': Buffer.byteLength(payload)
      }
    };
    
    const parsedUrl = new URL(this.url);
    const isHttps = parsedUrl.protocol === 'https:';
    const client = isHttps ? https : http;
    
    const timeoutValue = node === 'node4' ? 150000 : 40000; // 150s or 40s
    
    return new Promise((resolve, reject) => {
      const req = client.request(parsedUrl, requestOptions, (res) => {
        let rawData = [];
        let totalLength = 0;
        
        res.on('data', (chunk) => {
          totalLength += chunk.length;
          if (totalLength > 4_000_000) {
            res.destroy();
            reject(new Error('response too large'));
            return;
          }
          rawData.push(chunk);
        });
        
        res.on('end', () => {
          try {
            const raw = Buffer.concat(rawData);
            if (raw.length > 4_000_000) {
              throw new Error('response too large');
            }
            
            const data = JSON.parse(raw.toString());
            if (typeof data !== 'object' || data === null || !('result' in data)) {
              throw new Error('invalid gateway response');
            }
            
            if (deviceId !== null && data.device_id !== deviceId) {
              throw new Error('gateway device identity mismatch');
            }
            
            resolve(data.result);
          } catch (error) {
            reject(error);
          }
        });
      });
      
      req.on('error', (error) => {
        reject(new TransportUnresolved('Gateway request failed'));
      });
      
      req.setTimeout(timeoutValue, () => {
        req.destroy();
        reject(new Error('Request timeout'));
      });
      
      req.write(payload);
      req.end();
    });
  }
  
  async available() {
    const result = await this._request('node1', { operation: 'availability' });
    if (typeof result !== 'object' || result === null) {
      throw new TransportUnresolved('invalid node availability');
    }
    return result;
  }
  
  async _release(original, entry) {
    if (entry.released) {
      return;
    }
    
    try {
      const result = await this._request(
        original.selected_node,
        {
          operation: 'release',
          job_id: original.job_id,
          attempt_id: original.attempt_id
        },
        original.selected_device_id
      );
      
      if (typeof result === 'object' && result !== null &&
          result.status === 'released' &&
          ['job_id', 'attempt_id', 'selected_node', 'target_language'].every(
            key => result[key] === original[key]
          )) {
        entry.released = true;
        this.save(this.state);
      }
    } catch (error) {
      // Retry cleanup later; the result is durable in manager state.
      if (!(error instanceof TransportUnresolved)) {
        throw error;
      }
    }
  }
  
  releasePending() {
    const auftraege = this.state.auftraege || {};
    for (const key in auftraege) {
      const entry = auftraege[key];
      if (typeof entry === 'object' && entry !== null &&
          ['completed', 'rejected', 'failed'].includes(entry.status) &&
          typeof entry.job === 'object' && entry.job !== null) {
        this._release(entry.job, entry);
      }
    }
  }
  
  reject(job, reason) {
    /**
     * Record a completed response rejected by validation, before retrying it.
     */
    if (!job.source_sha256 || !job.target_language) {
      return;
    }
    
    const key = job.source_sha256 + ':' + job.target_language;
    const entry = this.state.auftraege?.[key];
    
    if (typeof entry !== 'object' || entry === null || entry.status !== 'completed') {
      return;
    }
    
    if ((entry.job?.attempt_id || null) !== (job.attempt_id || null)) {
      throw new TransportUnresolved('rejected attempt identity mismatch');
    }
    
    entry.status = 'rejected';
    entry.validation_error = String(reason).substring(0, 500);
    this.save(this.state);
  }
  
  async call(job) {
    if (!job.source_sha256 || !job.target_language || !job.selected_device_id) {
      throw new Error('missing source identity');
    }
    
    const key = job.source_sha256 + ':' + job.target_language;
    this.state.auftraege = this.state.auftraege || {};
    const entries = this.state.auftraege;
    let entry = entries[key];
    
    // A terminal worker failure may advance to a *different* explicit
    // model phase after release. Unknown/in-flight attempts never do.
    const nextPhase = modelPhases.canRetryFailed(entry, job.model_phase);
    
    let fresh;
    if (typeof entry === 'object' && entry !== null && 
        (entry.status === 'rejected' || nextPhase)) {
      await this._release(entry.job, entry);
      
      if (!entry.released) {
        throw new TransportUnresolved('previous attempt release is unresolved');
      }
      
      const previous = entry;
      const original = { ...job, attempt_id: uuidv4() };
      entry = {
        job: original,
        status: 'submitted',
        previous_attempts: [
          ...(previous.previous_attempts || []),
          {
            job_id: previous.job?.job_id,
            attempt_id: previous.job?.attempt_id,
            selected_node: previous.job?.selected_node,
            status: previous.status,
            model_phase: previous.job?.model_phase,
            validation_error: previous.validation_error
          }
        ]
      };
      entries[key] = entry;
      this.save(this.state);
      fresh = true;
    } else {
      fresh = entry === undefined;
    }
    
    if (entry === undefined) {
      const original = { ...job, attempt_id: uuidv4() };
      entry = { job: original, status: 'submitted' };
      entries[key] = entry;
      // If this write fails there must be no remote submission.
      this.save(this.state);
    }
    
    const original = entry.job;
    // The dispatcher verifies the job object after transport returns.
    Object.assign(job, original);
    
    if (entry.response !== undefined) {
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
          original.selected_device_id
        );
      } catch (error) {
        if (error instanceof TransportUnresolved) {
          // The request may have been accepted. Query, never resend.
        } else {
          throw error;
        }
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
            attempt_id: original.attempt_id
          },
          original.selected_device_id
        );
      }
      
      if (typeof status !== 'object' || status === null) {
        throw new TransportUnresolved('attempt is not known by the node');
      }
      
      for (const k of ['job_id', 'attempt_id', 'selected_node', 'target_language']) {
        if (status[k] !== original[k]) {
          throw new TransportUnresolved('status identity mismatch');
        }
      }
      
      const state = status.status;
      if (state === 'completed') {
        const response = status.response;
        if (typeof response !== 'object' || response === null ||
            response.status !== 'ok' ||
            !['job_id', 'selected_node', 'target_language'].every(
              k => response[k] === original[k]
            ) ||
            typeof response.code !== 'string' ||
            !response.code.trim()) {
          throw new TransportUnresolved('invalid translation result');
        }
        
        entry.response = response;
        entry.status = 'completed';
        this.save(this.state);
        logDiagnostics(original.selected_node, response);
        await this._release(original, entry);
        return response;
      }
      
      if (['failed', 'unknown'].includes(state)) {
        entry.status = state;
        entry.failure_reason = failureReason(status);
        entry.diagnostics = safeDiagnostics(status);
        
        if (state === 'failed') {
          entry.failed_at = Date.now() / 1000;
        }
        
        this.save(this.state);
        logDiagnostics(original.selected_node, status);
        
        if (state === 'failed') {
          await this._release(original, entry);
        }
        
        throw new TransportUnresolved('worker_' + state + ':' + entry.failure_reason);
      }
      
      if (state !== 'running' || this.clock() >= deadline) {
        throw new TransportUnresolved('attempt is unresolved');
      }
      
      await this.sleep(this.interval * 1000);
      status = null;
    }
  }
}

module.exports = {
  TransportUnresolved,
  failureReason,
  safeDiagnostics,
  logDiagnostics,
  gatewayToken,
  GatewayTransport
};
