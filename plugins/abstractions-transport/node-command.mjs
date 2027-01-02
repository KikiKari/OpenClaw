import { createHash } from 'node:crypto';
import { spawn } from 'node:child_process';
import { accessSync, constants, statSync, mkdirSync, readdirSync, readFileSync, writeFileSync, renameSync } from 'node:fs';
import os from 'node:os';
import path from 'node:path';

const MAX_REQUEST = 2_000_000;
const MAX_RESPONSE = 4_000_000;

// Validate correction provenance before admitting a v2 job. Legacy jobs stay unchanged.
export function validateSourceContract(job) {
  if (job.source_contract_version === undefined) return null;
  if (job.source_contract_version !== 2 || typeof job.original_source_text !== 'string' ||
      typeof job.source_text !== 'string' || typeof job.source_sha256 !== 'string' ||
      typeof job.payload_sha256 !== 'string' || job.correction_rule !== 'strip_utf8_bom_v1')
    return 'source_correction_unsupported';
  const sha = text => createHash('sha256').update(text, 'utf8').digest('hex');
  if (sha(job.original_source_text) !== job.source_sha256) return 'source_correction_source_hash_mismatch';
  if (sha(job.source_text) !== job.payload_sha256) return 'source_correction_corrected_hash_mismatch';
  if (job.source_language !== 'python' || !job.original_source_text.startsWith('\uFEFF') ||
      job.source_text !== job.original_source_text.slice(1)) return 'source_correction_rejected';
  return null;
}

export function createNodeCommand({ node, python, worker, spawnProcess = spawn,
  stateDir = process.env.ABSTRACTIONS_TRANSPORT_STATE_DIR || path.join(os.homedir(), '.openclaw', 'abstractions-transport', node || 'unconfigured'),
  hasCredential = () => Boolean(process.env.OPENROUTER_API_KEY?.trim() ||
    process.env.OPENAI_API_KEY?.trim() || process.env.OLLAMA_API_KEY?.trim() ||
    process.env.ABSTRACTIONS_LOCAL_API_BASE?.trim() || process.env.ABSTRACTIONS_LOCAL_PROVIDER?.trim()) }) {
  const tasks = new Map();
  const fileFor = task => path.join(stateDir, createHash('sha256').update(JSON.stringify([task.jobId, task.attemptId])).digest('hex') + '.json');
  function persist(task) {
    mkdirSync(stateDir, { recursive: true, mode: 0o700 });
    const dest = fileFor(task);
    const tmp = path.join(stateDir, `.${path.basename(dest)}.${process.pid}.tmp`);
    writeFileSync(tmp, JSON.stringify(task), { mode: 0o600 });
    renameSync(tmp, dest);
  }
  function admit(task) {
    mkdirSync(stateDir, { recursive: true, mode: 0o700 });
    try { writeFileSync(fileFor(task), JSON.stringify(task), { mode: 0o600, flag: 'wx' }); return task; }
    catch (error) {
      if (error.code !== 'EEXIST') throw error;
      const old = JSON.parse(readFileSync(fileFor(task), 'utf8'));
      if (old.node !== task.node || old.jobId !== task.jobId || old.attemptId !== task.attemptId || old.digest !== task.digest)
        throw new Error('durable attempt conflict');
      return old;
    }
  }
  try {
    for (const file of readdirSync(stateDir)) {
      if (!/^[a-f0-9]{64}\.json$/.test(file)) continue;
      const task = JSON.parse(readFileSync(path.join(stateDir, file), 'utf8'));
      if (task.node !== node || typeof task.jobId !== 'string' || typeof task.attemptId !== 'string') throw new Error('invalid durable attempt');
      if (task.status === 'running') { task.status = 'unknown'; task.reason = 'node_process_restarted'; persist(task); }
      tasks.set(JSON.stringify([task.jobId, task.attemptId]), task);
    }
  } catch (error) {
    if (error.code !== 'ENOENT') throw error;
  }
  function available() {
    if (!node || !hasCredential() || typeof python !== 'string' || typeof worker !== 'string' ||
        !path.isAbsolute(python) || !path.isAbsolute(worker)) return false;
    try {
      if (!statSync(python).isFile() || !statSync(worker).isFile()) return false;
      accessSync(python, constants.X_OK); accessSync(worker, constants.R_OK);
      return true;
    } catch { return false; }
  }
  function start(job) {
    if (!job || typeof job !== 'object' || job.selected_node !== node ||
        typeof job.job_id !== 'string' || !job.job_id ||
        typeof job.attempt_id !== 'string' || !job.attempt_id ||
        typeof job.target_language !== 'string' || !job.target_language.trim()) throw new Error('invalid job');
    // The Python worker validates both digests after bounded decompression.
    const correctionError = job.source_transfer === 'ssh-gzip-v1' &&
      job.source_text === undefined && job.original_source_text === undefined
      ? null : validateSourceContract(job);
    const bytes = Buffer.from(JSON.stringify(job));
    if (bytes.length > MAX_REQUEST) throw new Error('request too large');
    const key = JSON.stringify([job.job_id, job.attempt_id]);
    const digest = createHash('sha256').update(bytes).digest('hex');
    const old = tasks.get(key);
    if (old) {
      if (old.digest !== digest) throw new Error('attempt conflict');
      return old;
    }
    if (correctionError) {
      const task = { jobId: job.job_id, attemptId: job.attempt_id, targetLanguage: job.target_language,
        node, digest, status: 'failed', reason: correctionError };
      const saved = admit(task);
      tasks.set(key, saved);
      return saved;
    }
    const reject = reason => {
      const task = { jobId: job.job_id, attemptId: job.attempt_id, targetLanguage: job.target_language,
        node, digest, status: 'failed', reason };
      const saved = admit(task); tasks.set(key, saved); return saved;
    };
    if (!available()) return reject('worker_unavailable');
    // A second attempt for the same job cannot silently run on this node.
    if ([...tasks.values()].some(task => task.jobId === job.job_id && task.status !== 'released')) return reject('worker_job_already_admitted');
    if ([...tasks.values()].filter(task => task.status === 'running' ||
        (task.status === 'unknown' && !task.workerExited)).length >= 4)
      return reject('worker_capacity');
    if (tasks.size >= 4096) {
      const released = [...tasks].find(([, task]) => task.status === 'released');
      if (!released) return reject('worker_capacity');
      tasks.delete(released[0]);
    }
    const task = { jobId: job.job_id, attemptId: job.attempt_id, targetLanguage: job.target_language,
      node, digest, status: 'running' };
    const saved = admit(task);
    tasks.set(key, saved);
    if (saved !== task) return saved;
    let child;
    try {
      child = spawnProcess(python, [worker, '--node', node], { stdio: ['pipe', 'pipe', 'ignore'], shell: false,
        env: { ...process.env, PYTHONDONTWRITEBYTECODE: '1' } });
      let output = []; let size = 0; let overflow = false;
      child.stdout.on('data', chunk => {
        size += chunk.length;
        if (size <= MAX_RESPONSE) output.push(chunk);
        else { overflow = true; output = []; }
      });
      child.stdin.on('error', () => {});
      child.on('error', () => { task.status = 'unknown'; task.reason = 'worker_spawn_error'; persist(task); });
      child.on('close', code => {
        task.workerExited = true;
        if (task.status !== 'running') { persist(task); return; }
        if (overflow) { task.status = 'unknown'; task.reason = 'worker_response_too_large'; persist(task); return; }
        if (code !== 0) {
          const allowed = new Set(['provider_billing', 'provider_authentication', 'provider_permission',
            'provider_rate_limit', 'provider_invalid_request', 'provider_model_unavailable', 'provider_server_error',
            'provider_timeout', 'provider_transport', 'provider_invalid_response', 'provider_http_error',
            'provider_response_too_large', 'provider_invalid_json', 'provider_missing_fields', 'provider_incomplete_finish', 'provider_empty_content',
            'worker_failed', 'worker_input_or_system', 'source_transfer_failed', 'worker_invalid_job', 'worker_node_mismatch',
            'worker_credential_missing', 'worker_invalid_settings', 'provider_usage_limit']);
          try {
            const failure = JSON.parse(Buffer.concat(output).toString('utf8'));
            if (failure.status === 'error' && allowed.has(failure.reason)) {
              if (typeof failure.diagnostic_contract === 'string') task.diagnosticContract = failure.diagnostic_contract;
              task.status = 'failed'; task.reason = failure.reason;
              if (Array.isArray(failure.diagnostics)) task.diagnostics = failure.diagnostics.slice(0, 48);
              persist(task); return;
            }
          } catch { /* Old workers may not return structured failures. */ }
          task.status = 'unknown'; task.reason = 'worker_exit_nonzero'; persist(task); return;
        }
        try {
          const result = JSON.parse(Buffer.concat(output).toString('utf8'));
          if (result.status !== 'ok' || !result.code ||
              ['job_id', 'selected_node', 'target_language'].some(k => result[k] !== job[k])) throw new Error();
          if (typeof result.diagnostic_contract === 'string') task.diagnosticContract = result.diagnostic_contract;
          task.status = 'completed'; task.response = result;
        } catch { task.status = 'failed'; task.reason = 'worker_invalid_response'; }
        persist(task);
      });
      child.stdin.end(bytes);
    } catch { task.status = 'unknown'; task.reason = 'worker_spawn_error'; persist(task); }
    return task;
  }
  function publicStatus(task) {
    return task ? { job_id: task.jobId, attempt_id: task.attemptId, selected_node: task.node,
                    target_language: task.targetLanguage, status: task.status,
                    ...(task.reason ? { reason: task.reason } : {}),
                    ...(task.diagnostics ? { diagnostics: task.diagnostics } : {}),
                    ...(task.diagnosticContract ? { diagnostic_contract: task.diagnosticContract } : {}),
                    ...(task.response ? { response: task.response } : {}) } : null;
  }
  function processMessage(message) {
    if (message.length > MAX_REQUEST) throw new Error('request too large');
    const request = JSON.parse(Buffer.from(message).toString('utf8'));
    if (request.operation === 'execute') return publicStatus(start(request.job));
    if (request.operation === 'status' && typeof request.job_id === 'string' && typeof request.attempt_id === 'string') {
      return publicStatus(tasks.get(JSON.stringify([request.job_id, request.attempt_id])));
    }
    if (request.operation === 'release' && typeof request.job_id === 'string' && typeof request.attempt_id === 'string') {
      const task = tasks.get(JSON.stringify([request.job_id, request.attempt_id]));
      if (!task || !['completed', 'failed', 'unknown', 'released'].includes(task.status)) throw new Error('result not ready');
      delete task.response;
      task.status = 'released';
      persist(task);
      return publicStatus(task);
    }
    throw new Error('invalid operation');
  }
  return { command: 'abstractions.translate.v1', cap: 'abstractions', dangerous: true, duplex: true,
    isAvailable: available,
    handle: async (_params, io) => {
      if (!io?.frames) throw new Error('duplex required');
      io.signal.throwIfAborted();
      const frames = io.frames;
      return await new Promise((resolve, reject) => {
        let done = false;
        const abort = () => { if (!done) { done = true; reject(new Error('channel closed')); } };
        io.signal.addEventListener('abort', abort, { once: true });
        const unsubscribe = frames.onMessage(async message => {
          if (done) throw new Error('duplicate request');
          done = true;
          try {
            const result = processMessage(message);
            const encoded = Buffer.from(JSON.stringify({ result }));
            if (encoded.length > MAX_RESPONSE) throw new Error('response too large');
            await frames.send(encoded);
            resolve('{"ok":true}');
          } catch (error) { reject(error); }
          finally { unsubscribe(); io.signal.removeEventListener('abort', abort); }
        });
      });
    },
  };
}
