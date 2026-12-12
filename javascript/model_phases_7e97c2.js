#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "2e12be92534cb92ab92916b71c84a2a49056a450d4f30bc458a5087af80ec537", "source_sha256": "7e97c2943a2a98c7793d10409722083d11d54efdb0bda40c99be12efcff72f21", "target_language": "javascript"}
// model_phases.py — portiert nach javascript
// Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/model_phases.py
// Erzeugt: 2026-12-12 durch ABSTRACTIONS_MANAGER.py

'use strict';

const PHASE_MODELS = {
  external: [
    'openrouter/deepseek/deepseek-v4.1-flash-1017',
    'openrouter/z-ai/glm-5.3',
    'openrouter/qwen/qwen3-coder-next',
    'openrouter/nvidia/nemotron-3-ultra-550b-a55b:free',
    'openai/gpt-6-luna',
  ],
  hybrid: [
    'ollama/gemma4:12b',
    'ollama/qwen3.5:9b',
    'openai/gpt-6-luna',
    'openrouter/nvidia/nemotron-3-ultra-550b-a55b:free',
    'openrouter/auto-code',
  ],
  local: [
    'ollama/mimo-v2.6:9b',
    'ollama/qwen3.5:9b',
    'ollama/gemma4:12b',
    'ollama/qwen3.5:4b',
    'ollama/gemma4:e4b',
  ],
};

function models_for_phase(phase, override = null) {
  if (!Object.prototype.hasOwnProperty.call(PHASE_MODELS, phase)) {
    throw new Error('unknown translation phase');
  }
  return override ? [override] : [...PHASE_MODELS[phase]];
}

function next_phase(node_state, cycle_end, now) {
  if (now >= cycle_end) {
    return null;
  }
  if (!node_state.external_finished) {
    return 'external';
  }
  if (!node_state.hybrid_finished) {
    return 'hybrid';
  }
  return 'local';
}

function finish_phase(node_state, phase) {
  if (phase === 'external') {
    node_state.external_finished = true;
  } else if (phase === 'hybrid') {
    if (!node_state.external_finished) {
      throw new Error('external phase has not finished');
    }
    node_state.hybrid_finished = true;
  } else if (phase !== 'local') {
    throw new Error('unknown translation phase');
  }
}

function can_retry_failed(entry, phase, now = null) {
  if (!entry || typeof entry !== 'object' || Array.isArray(entry) || entry.status !== 'failed') {
    return false;
  }
  const job = entry.job;
  if (!job || typeof job !== 'object' || Array.isArray(job)) {
    return false;
  }
  const old = job.model_phase;
  if ((old === 'external' && phase === 'hybrid') || (old === 'hybrid' && phase === 'local')) {
    return true;
  }
  const failed_at = entry.failed_at;
  // A capacity rejection happens before a worker is started. Once the
  // rejected attempt has been released by the transport it can be retried
  // in the same phase after the normal cooldown.
  const retryable_capacity = entry.failure_reason === 'worker_capacity';
  return (
    old === phase &&
    (phase === 'local' || retryable_capacity) &&
    typeof failed_at === 'number' &&
    (now == null ? Date.now() / 1000 : now) - failed_at >= 300
  );
}

function defaultSleep(seconds) {
  const ms = Math.max(0, seconds * 1000);
  Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, ms);
}

function run_gateway_cycle(state, nodes, local_nodes, run_pass, save, options = {}) {
  const {
    clock = () => Date.now() / 1000,
    sleep = defaultSleep,
    duration = 6 * 60 * 60,
    pending_collection = 'auftraege',
    priority = null,
  } = options;

  if (duration <= 0) {
    throw new Error('cycle duration must be positive');
  }
  const now = clock();
  let cycle = state.modellzyklus;
  if (!cycle || typeof cycle !== 'object' || Array.isArray(cycle) || now >= (cycle.ende ?? 0)) {
    cycle = {
      start: now,
      ende: now + duration,
      nodes: [...new Set(nodes)],
      status: {},
    };
    if (priority !== null) {
      cycle.prioritaet = priority;
    }
    state.modellzyklus = cycle;
    save(state);
  }

  const totals = { erzeugt: 0, uebersprungen: 0, verworfen: 0, dateien: 0 };
  let unassigned = 0;

  function add(result) {
    for (const key of Object.keys(totals)) {
      totals[key] += result[key] ?? 0;
    }
    unassigned += result.nicht_zugeordnet ?? 0;
  }

  function finish() {
    let unresolved = 0;
    const pending = state[pending_collection] ?? {};
    for (const entry of Object.values(pending)) {
      if (!entry || typeof entry !== 'object' || Array.isArray(entry)) {
        continue;
      }
      const job = entry.job;
      if (!job || typeof job !== 'object' || Array.isArray(job)) {
        continue;
      }
      if (job.model_cycle !== cycle.start) {
        continue;
      }
      if (entry.status !== 'completed' || !entry.accepted) {
        unresolved += 1;
      }
    }

    let unfinished_nodes = 0;
    for (const node of cycle.nodes) {
      const nodeStatus = cycle.status[node] ?? {};
      const allFinished = ['external', 'hybrid'].every(
        (phase) => nodeStatus[phase + '_finished']
      );
      if (!allFinished) {
        unfinished_nodes += 1;
      }
    }

    totals.verworfen = unassigned + unresolved + unfinished_nodes;
    return totals;
  }

  while (clock() < cycle.ende) {
    for (const phase of ['external', 'hybrid']) {
      for (const node of cycle.nodes) {
        if (clock() >= cycle.ende) {
          return finish();
        }
        if (!(node in cycle.status)) {
          cycle.status[node] = {};
        }
        const node_state = cycle.status[node];
        if (node_state[phase + '_finished']) {
          continue;
        }
        if (phase === 'hybrid' && !node_state.external_finished) {
          continue;
        }
        const result = run_pass(node, phase, cycle.ende);
        add(result);
        if (result.zeitfenster_abgelaufen) {
          return finish();
        }
        if (!result.node_nicht_verfuegbar && (result.gestartet ?? 1) > 0) {
          finish_phase(node_state, phase);
          save(state);
        }
      }
    }

    let progress = 0;
    let failed = false;
    for (const node of cycle.nodes) {
      if (clock() >= cycle.ende) {
        break;
      }
      const isLocal = local_nodes instanceof Set ? local_nodes.has(node) : local_nodes.includes(node);
      if (!isLocal || !(cycle.status[node] ?? {}).hybrid_finished) {
        continue;
      }
      const result = run_pass(node, 'local', cycle.ende);
      add(result);
      progress += result.erzeugt ?? 0;
      failed = failed || Boolean(result.verworfen || result.node_nicht_verfuegbar);
      if (result.zeitfenster_abgelaufen) {
        return finish();
      }
    }

    if (!progress) {
      const pending = Object.values(state[pending_collection] ?? {}).some((entry) => {
        if (!entry || typeof entry !== 'object' || Array.isArray(entry)) {
          return false;
        }
        if (entry.status !== 'failed') {
          return false;
        }
        const job = entry.job;
        if (!job || typeof job !== 'object' || Array.isArray(job)) {
          return false;
        }
        if (!['external', 'hybrid', 'local'].includes(job.model_phase)) {
          return false;
        }
        const failed_at = entry.failed_at;
        if (!(typeof failed_at === 'number' || typeof failed_at === 'boolean')) {
          return false;
        }
        return failed_at >= cycle.start;
      });

      // A missing node is retained as unfinished, but must not hold the
      // manager lock for hours when no runnable work remains.
      if (!(failed || pending)) {
        break;
      }
      const remaining = cycle.ende - clock();
      if (remaining <= 0) {
        break;
      }
      sleep(Math.min(300, remaining));
    }
  }

  return finish();
}

module.exports = {
  PHASE_MODELS,
  models_for_phase,
  next_phase,
  finish_phase,
  can_retry_failed,
  run_gateway_cycle,
};
