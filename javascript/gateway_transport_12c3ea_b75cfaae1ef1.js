#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "cc22b329c18506f628715da1a67f24fc432fc92ba63de4c39af5f6d737c5bcbf", "source_sha256": "12c3ea0e67b1e873ac253df6f3f06d5ed42b603005d56186c531d8a5b0d7f377", "target_language": "javascript"}
// gateway_transport.py — portiert nach javascript
// Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/gateway_transport.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

/**Gateway-authenticated transport with manager-owned attempt records.

An attempt is saved before submission. If its outcome is uncertain, subsequent
calls only query the same node and attempt; they do not submit it again.
*/

const fs = require('fs');
const path = require('path');
const https = require('https');
const http = require('http');
const { URL } = require('url');


class TransportUnresolved extends Error {
  constructor(message) {
    super(message);
    this.name = 'TransportUnresolved';
  }
}

function gatewayToken() {
  /**Use the local Gateway credential without changing its configuration.*/
  let token = (process.env.OPENCLAW_GATEWAY_TOKEN || '').trim();
  if (token) {
    return token;
  }
  let configPath = process.env.OPENCLAW_CONFIG_PATH;
  if (!configPath) {
    configPath = path.join(process.env.HOME || process.env.USERPROFILE, '.openclaw', 'openclaw.json');
  }
  try {
    const configData = fs.readFileSync(configPath, 'utf8');
    const config = JSON.parse(configData);
    token = config.gateway?.auth?.token;
  } catch (error) {
    return '';
  }
  return (typeof token === 'string' && !token.startsWith('${')) ? token.trim() : '';
}


class GatewayTransport {
  constructor(state, save, url, token, { timeout = 3900, interval = 3, opener = null, clock = null, sleep = null } = {}) {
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
    this.opener = opener || this._defaultOpener.bind(this);
    this.clock = clock || (() => process.hrtime.bigint() / BigInt(1e6));
    this.sleep = sleep || ((ms) => new Promise(resolve => setTimeout(resolve, ms)));
  }

  _defaultOpener(url, options) {
    return new Promise((resolve, reject) => {
      const lib = url.startsWith('https:') ? https : http;
      const req = lib.request(url, options, (res) => {
        let data = [];
        res.on('data', chunk => data.push(chunk));
        res.on('end', () => resolve({ statusCode: res.statusCode, headers: res.headers, body: Buffer.concat(data) }));
        res.on('error', reject);
      });
      req.on('error', reject);
      if (options.body) {
        req.write(options.body);
      }
      req.end();
    });
  }

  async _request(node, request, deviceId = null) {
    const payload = JSON.stringify({ node, device_id: deviceId, request });
    const url = new URL(this.url);
    const options = {
      method: 'POST',
      headers: {
        'Authorization': 'Bearer ' + this.token,
        'Content-Type': 'application/json',
        'Content-Length': Buffer.byteLength(payload)
      },
      body: payload
    };
    const timeout = node === 'node4' ? 150000 : 40000;
    
    try {
      const controller = new AbortController();
      const timeoutId = setTimeout(() => controller.abort(), timeout);
      
      const res = await fetch(this.url, {
        method: 'POST',
        headers: options.headers,
        body: payload,
        signal: controller.signal
      });
      
      clearTimeout(timeoutId);
      
      if (!res.ok) {
        throw new Error(`HTTP ${res.status}`);
      }
      
      const raw = Buffer.from(await res.arrayBuffer());
      if (raw.length > 4_000_000) {
        throw new Error('response too large');
      }
      
      const data = JSON.parse(raw.toString('utf8'));
      if (typeof data !== 'object' || !('result' in data)) {
        throw new Error('invalid gateway response');
      }
      if (deviceId !== null && data.device_id !== deviceId) {
        throw new Error('gateway device identity mismatch');
      }
      return data.result;
    } catch (error) {
      throw new TransportUnresolved('Gateway request failed', { cause: error });
    }
  }

  async available() {
    const result = await this._request('node1', { operation: 'availability' });
    if (typeof result !== 'object') {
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
      if (
        typeof result === 'object' &&
        result.status === 'released' &&
        ['job_id', 'attempt_id', 'selected_node', 'target_language'].every(
          key => result[key] === original[key]
        )
      ) {
        entry.released = true;
        this.save(this.state);
      }
    } catch (error) {
      // Retry cleanup later; the result is durable in manager state.
      return;
    }
  }

  async releasePending() {
    const auftraege = this.state.auftraege || {};
    for (const entry of Object.values(auftraege)) {
      if (
        typeof entry === 'object' &&
        ['completed', 'rejected', 'failed'].includes(entry.status) &&
        typeof entry.job === 'object'
      ) {
        await this._release(entry.job, entry);
      }
    }
  }

  reject(job, reason) {
    /**Record a completed response rejected by validation, before retrying it.*/
    if (!job.source_sha256 || !job.target_language || !job.selected_device_id) {
      throw new Error('missing source identity');
    }
    const key = job.source_sha256 + ':' + job.target_language;
    const auftraege = this.state.auftraege || (this.state.auftraege = {});
    const entry = auftraege[key];
    
    if (
      typeof entry !== 'object' ||
      entry.status !== 'completed'
    ) {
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
    const auftraege = this.state.auftraege || (this.state.auftraege = {});
    let entry = auftraege[key];
    let fresh = false;
    let original = null;
    
    if (typeof entry === 'object' && entry.status === 'rejected') {
      await this._release(entry.job, entry);
      if (!entry.released) {
        throw new TransportUnresolved('rejected attempt release is unresolved');
      }
      const previous = entry;
      original = { ...job, attempt_id: crypto.randomUUID() };
      entry = {
        job: original,
        status: 'submitted',
        previous_attempts: [
          ...(previous.previous_attempts || []),
          {
            job_id: previous.job?.job_id,
            attempt_id: previous.job?.attempt_id,
            selected_node: previous.job?.selected_node,
            validation_error: previous.validation_error
          }
        ]
      };
      auftraege[key] = entry;
      this.save(this.state);
      fresh = true;
    } else {
      fresh = entry === undefined;
    }
    
    if (entry === undefined) {
      original = { ...job, attempt_id: crypto.randomUUID() };
      entry = { job: original, status: 'submitted' };
      auftraege[key] = entry;
      // If this write fails there must be no remote submission.
      this.save(this.state);
    }
    
    original = entry.job;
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
        // The request may have been accepted. Query, never resend.
      }
    }
    
    const deadline = this.clock() + this.timeout * 1000;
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
      
      if (typeof status !== 'object') {
        throw new TransportUnresolved('attempt is not known by the node');
      }
      
      if (['job_id', 'attempt_id', 'selected_node', 'target_language'].some(
        k => status[k] !== original[k]
      )) {
        throw new TransportUnresolved('status identity mismatch');
      }
      
      const state = status.status;
      if (state === 'completed') {
        const response = status.response;
        if (
          typeof response !== 'object' ||
          response.status !== 'ok' ||
          ['job_id', 'selected_node', 'target_language'].some(
            k => response[k] !== original[k]
          ) ||
          typeof response.code !== 'string' ||
          !response.code.trim()
        ) {
          throw new TransportUnresolved('invalid translation result');
        }
        
        entry.response = response;
        entry.status = 'completed';
        this.save(this.state);
        await this._release(original, entry);
        return response;
      }
      
      if (state === 'failed' || state === 'unknown') {
        entry.status = state;
        this.save(this.state);
        if (state === 'failed') {
          await this._release(original, entry);
        }
        throw new TransportUnresolved('attempt requires reconciliation');
      }
      
      if (state !== 'running' || this.clock() >= deadline) {
        throw new TransportUnresolved('attempt is unresolved');
      }
      
      await this.sleep(this.interval * 1000);
      status = null;
    }
  }
}

module.exports = { TransportUnresolved, gatewayToken, GatewayTransport };
