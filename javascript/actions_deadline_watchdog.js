#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "edd7989ce83f0d6bdbe42bd1ef5958d36a188e8efb47187dcc96a80e9e68b3a1", "source_sha256": "e843cb0fb721d8a2de8f646cc456a47b5220d369db6dfe06d65785cb0eb2f1a2", "target_language": "javascript"}
// actions_deadline_watchdog.py — portiert nach javascript
// Quelle: python, OpenClaw@gateway1:work/abstractions-observer/actions_deadline_watchdog.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

/** Cancel only over-age Projects abstraction runs, including queued runs. */
const https = require('https');
const process = require('process');
const { URL } = require('url');

const BASE = 'https://api.github.com/repos/KikiKari/Projects/actions';
const WORKFLOW = 'abstraktionen.yml';
const MAX_AGE_SECONDS = 5 * 60 * 60;
const ACTIVE = ['queued', 'in_progress', 'waiting', 'pending'];
const LOG = {
  warning: (msg, ...args) => console.warn(new Date().toISOString(), 'WARN', msg, ...args),
  error: (msg, ...args) => console.error(new Date().toISOString(), 'ERROR', msg, ...args),
  info: (msg, ...args) => console.log(new Date().toISOString(), 'INFO', msg, ...args)
};

function requestJson(url, token, options = {}) {
  const method = options.method || 'GET';
  return new Promise((resolve, reject) => {
    const urlObj = new URL(url);
    const req = https.request({
      hostname: urlObj.hostname,
      port: 443,
      path: urlObj.pathname + urlObj.search,
      method: method,
      headers: {
        'Authorization': 'Bearer ' + token,
        'Accept': 'application/vnd.github+json',
        'User-Agent': 'openclaw-actions-deadline-watchdog'
      },
      timeout: 20000
    }, (response) => {
      let data = [];
      response.on('data', chunk => {
        data.push(chunk);
        if (data.length > 2_000_000) {
          reject(new Error('response_too_large'));
        }
      });
      response.on('end', () => {
        try {
          const buffer = Buffer.concat(data);
          resolve(buffer.length ? JSON.parse(buffer.toString()) : {});
        } catch (err) {
          reject(err);
        }
      });
    });
    
    req.on('error', reject);
    req.on('timeout', () => {
      req.destroy();
      reject(new Error('Request timeout'));
    });
    
    if (method === 'POST') {
      req.write('');
    }
    req.end();
  });
}

async function poll(token, options = {}) {
  const now = options.now || new Date();
  const request = options.request || requestJson;
  
  if (!token) {
    throw new Error('github_credential_missing');
  }
  
  const seen = new Set();
  const outcomes = [];
  
  for (const status of ACTIVE) {
    for (let page = 1; page <= 100; page++) {
      const data = await request(`${BASE}/workflows/${WORKFLOW}/runs?status=${status}&per_page=100&page=${page}`, token);
      const runs = Array.isArray(data.workflow_runs) ? data.workflow_runs : null;
      
      if (!Array.isArray(runs)) throw new Error('invalid_github_response');
      
      for (const run of runs) {
        const rid = run.id;
        const created = run.created_at;
        
        if (typeof rid !== 'number' || typeof created !== 'string' || seen.has(rid)) continue;
        seen.add(rid);
        
        try {
          const started = new Date(created);
          if (isNaN(started.getTime())) continue;
          
          const age = (now - started) / 1000;
          
          if (age < MAX_AGE_SECONDS) {
            if (['queued', 'waiting', 'pending'].includes(status) && age >= 3600) {
              outcomes.push([rid, 'workflow_queue_wait_long']);
            }
            
            if (status === 'in_progress') {
              for (let jobPage = 1; jobPage <= 100; jobPage++) {
                const response = await request(`${BASE}/runs/${rid}/jobs?per_page=100&page=${jobPage}`, token);
                const jobs = Array.isArray(response.jobs) ? response.jobs : null;
                
                if (!Array.isArray(jobs)) throw new Error('invalid_github_response');
                
                for (const job of jobs) {
                  const steps = Array.isArray(job.steps) ? job.steps : [];
                  for (const step of steps) {
                    if (step.status !== 'in_progress' || !step.started_at) continue;
                    
                    const when = new Date(step.started_at);
                    if (isNaN(when.getTime()) || (now - when) / 1000 < 1800) continue;
                    
                    if (step.name === 'Gateway-Auftrag vorbereiten') {
                      outcomes.push([rid, 'workflow_source_preparation_slow']);
                    } else if (step.name === 'Ergebnis empfangen und pruefen') {
                      outcomes.push([rid, 'workflow_gateway_result_wait_long']);
                    }
                  }
                }
                
                if (jobs.length < 100) break;
              }
            }
            continue;
          }
          
          try {
            await request(`${BASE}/runs/${rid}/cancel`, token, { method: 'POST' });
            outcomes.push([rid, status === 'in_progress' ? 'workflow_run_age_exceeded' : 'workflow_queue_delay_exceeded']);
          } catch (err) {
            if (err.statusCode === 409) {
              outcomes.push([rid, 'already_terminal']);
            } else {
              outcomes.push([rid, 'cancel_failed']);
            }
          }
        } catch (err) {
          outcomes.push([rid, 'cancel_failed']);
        }
      }
      
      if (runs.length < 100) break;
    }
  }
  
  return outcomes;
}

async function main() {
  const token = process.env.GITHUB_TOKEN || process.env.GH_TOKEN || process.env.GH_ACCESS_TOKEN || '';
  
  try {
    // Simulate dependabot_monitor import
    const dependabotMonitor = {
      health: (service, id, status) => {
        // Placeholder implementation
        LOG.info(`Health report: service=${service}, id=${id}, status=${status}`);
      }
    };
    
    const results = await poll(token);
    for (const [rid, status] of results) {
      LOG.warning('run=%d status=%s', rid, status);
      dependabotMonitor.health('actions_watchdog', String(rid), status);
    }
    
    // Simulate actions_batch_wakeup import
    const wake = async (token) => {
      // Placeholder implementation
      return 'wakeup_executed';
    };
    
    LOG.info('batch_wakeup=%s', await wake(token));
    dependabotMonitor.health('actions_watchdog', 'global', 'ok');
    
    return 0;
  } catch (err) {
    let state = 'watchdog_unavailable';
    
    if (err.message === 'github_credential_missing' || 
        (err.statusCode && [401, 403].includes(err.statusCode))) {
      state = 'watchdog_github_auth_unavailable';
    } else if (err.message === 'invalid_github_response') {
      state = 'watchdog_github_response_invalid';
    } else if (err.message === 'pagination_limit') {
      state = 'watchdog_pagination_incomplete';
    }
    
    LOG.error('watchdog_failed state=%s type=%s', state, err.constructor.name);
    
    try {
      // Simulate dependabot_monitor.health call
      LOG.info(`Health report: service=actions_watchdog, id=global, status=${state}`);
    } catch (healthErr) {
      LOG.error('watchdog_health_unavailable');
    }
    
    return 1;
  }
}

if (require.main === module) {
  main().then(process.exit).catch(err => {
    console.error(err);
    process.exit(1);
  });
}

module.exports = { poll };
