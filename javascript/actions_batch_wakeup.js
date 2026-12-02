#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "a9a65bdcc5a4701a9d133bf37ede8a538354742be70329bcb09d2b251170e7f4", "source_sha256": "adf9a4091a19615b849b1c683d30174e607981f4fc0b5a5274e9dafd064e4643", "target_language": "javascript"}
// actions_batch_wakeup.py — portiert nach javascript
// Quelle: python, OpenClaw@gateway1:work/abstractions-observer/actions_batch_wakeup.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

/** Wake the normal observer for active, undelivered Actions requests. */
const { exec } = require('child_process');
const { connect } = require('./observation_queue');
const github_actions_inbox = require('./github_actions_inbox');
const github_result_outbox = require('./github_result_outbox');

const LOG = {
  debug: (...args) => console.debug('[actions-batch-wakeup]', ...args),
  info: (...args) => console.info('[actions-batch-wakeup]', ...args),
  warn: (...args) => console.warn('[actions-batch-wakeup]', ...args),
  error: (...args) => console.error('[actions-batch-wakeup]', ...args)
};

async function pending(requests) {
  const db = await connect();
  try {
    github_result_outbox.initialize(db);
    const results = [];
    for (const request of requests) {
      const row = db.prepare(
        'SELECT 1 FROM actions_result_outbox WHERE run_id=? AND run_attempt=? AND status_confirmed=1'
      ).get(request.run_id, request.run_attempt);
      
      if (!row) {
        results.push(request);
      }
    }
    return results;
  } finally {
    db.close();
  }
}

async function wake(token, { discover = github_actions_inbox.discover, start = exec } = {}) {
  const requests = await pending(discover(token));
  if (!requests.length) return 'not_needed';
  
  return new Promise((resolve, reject) => {
    const child = start('systemctl --user start --no-block openclaw-actions-batch-observer.service');
    
    let stdout = '';
    let stderr = '';
    
    child.stdout?.on('data', data => stdout += data);
    child.stderr?.on('data', data => stderr += data);
    
    child.on('error', err => {
      reject(new Error(`Failed to start observer: ${err.message}`));
    });
    
    child.on('close', code => {
      if (code !== 0) {
        reject(new Error('observer_wakeup_failed'));
      } else {
        resolve('requested');
      }
    });
    
    // Timeout handling
    setTimeout(() => {
      child.kill();
      reject(new Error('observer_wakeup_timeout'));
    }, 15000);
  });
}

module.exports = { wake, pending };
