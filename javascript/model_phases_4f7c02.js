#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "294613d0def2f23d47ba0a664248809f16f129de96b5d259dfe9722bce8ae783", "source_sha256": "4f7c02e40f39e055582e8bf8c5fdbe0a2ca122768754bf98dad962b82951d657", "target_language": "javascript"}
// model_phases.py — portiert nach javascript
// Quelle: python, Manager: model_phases.py
// Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

"use strict";

const PHASE_MODELS = {
  external: [
    "openrouter/deepseek/deepseek-v4.1-flash-1017",
    "openrouter/z-ai/glm-5.3",
    "openrouter/qwen/qwen3-coder-next",
    "openai/gpt-6-luna",
  ],
  hybrid: [
    "ollama/gemma4:e4b",
    "ollama/qwen3.5:9b",
    "openai/gpt-6-luna",
    "openrouter/auto-code",
  ],
  local: [
    "ollama/mimo-v2.6:9b",
    "ollama/qwen3.5:9b",
    "ollama/gemma4:e4b",
    "ollama/qwen3.5:4b",
  ],
};

function isDict(value) {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}

function pyTruthy(value) {
  if (value === null || value === undefined || value === false) return false;
  if (typeof value === "number") return value !== 0 && !Number.isNaN(value);
  if (typeof value === "string" || Array.isArray(value)) return value.length > 0;
  if (isDict(value)) return Object.keys(value).length > 0;
  return true;
}

function valueError(message) {
  const error = new Error(message);
  error.name = "ValueError";
  return error;
}

function models_for_phase(phase, override = null) {
  if (!Object.prototype.hasOwnProperty.call(PHASE_MODELS, phase)) {
    throw valueError("unknown translation phase");
  }
  return pyTruthy(override) ? [override] : [...PHASE_MODELS[phase]];
}

function next_phase(node_state, cycle_end, now) {
  if (now >= cycle_end) return null;
  if (!node_state.external_finished) return "external";
  if (!node_state.hybrid_finished) return "hybrid";
  return "local";
}

function finish_phase(node_state, phase) {
  if (phase === "external") {
    node_state.external_finished = true;
  } else if (phase === "hybrid") {
    if (!node_state.external_finished) {
      throw valueError("external phase has not finished");
    }
    node_state.hybrid_finished = true;
  } else if (phase !== "local") {
    throw valueError("unknown translation phase");
  }
}

function can_retry_failed(entry, phase, now = null) {
  if (!isDict(entry) || entry.status !== "failed") return false;

  const job = entry.job;
  if (!isDict(job)) return false;

  const old = job.model_phase;
  if ((old === "external" && phase === "hybrid") ||
      (old === "hybrid" && phase === "local")) {
    return true;
  }

  const failedAt = entry.failed_at;
  const retryableCapacity = entry.failure_reason === "worker_capacity";
  return old === phase &&
    (phase === "local" || retryableCapacity) &&
    typeof failedAt === "number" &&
    (now === null ? Date.now() / 1000 : now) - failedAt >= 300;
}

function defaultSleep(seconds) {
  if (seconds <= 0) return;
  const shared = new SharedArrayBuffer(Int32Array.BYTES_PER_ELEMENT);
  Atomics.wait(new Int32Array(shared), 0, 0, seconds * 1000);
}

function run_gateway_cycle(
  state,
  nodes,
  local_nodes,
  run_pass,
  save,
  {
    clock = () => Date.now() / 1000,
    sleep = defaultSleep,
    duration = 6 * 60 * 60,
    pending_collection = "auftraege",
    priority = null,
    repeat_external = [],
  } = {},
) {
  void repeat_external;

  if (duration <= 0) {
    throw valueError("cycle duration must be positive");
  }

  const now = clock();
  let cycle = state.modellzyklus;
  if (!isDict(cycle) || now >= (cycle.ende ?? 0)) {
    cycle = {
      start: now,
      ende: now + duration,
      nodes: [...new Set(nodes)],
      status: {},
    };
    if (priority !== null && priority !== undefined) {
      cycle.prioritaet = priority;
    }
    state.modellzyklus = cycle;
    save(state);
  }

  const totals = {
    erzeugt: 0,
    uebersprungen: 0,
    verworfen: 0,
    dateien: 0,
  };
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
      if (!isDict(entry) || !isDict(entry.job)) continue;
      const job = entry.job;
      if (job.model_cycle !== cycle.start) continue;
      if (entry.status !== "completed" || !pyTruthy(entry.accepted)) {
        unresolved += 1;
      }
    }

    let unfinishedNodes = 0;
    for (const node of cycle.nodes) {
      const nodeState = cycle.status[node] ?? {};
      if (!["external", "hybrid"].every(
        (phase) => pyTruthy(nodeState[`${phase}_finished`]),
      )) {
        unfinishedNodes += 1;
      }
    }

    totals.verworfen = unassigned + unresolved + unfinishedNodes;
    return totals;
  }

  while (clock() < cycle.ende) {
    let started = 0;

    for (const phase of ["external", "hybrid"]) {
      for (const node of cycle.nodes) {
        if (clock() >= cycle.ende) return finish();

        if (!Object.prototype.hasOwnProperty.call(cycle.status, node)) {
          cycle.status[node] = {};
        }
        const nodeState = cycle.status[node];

        if (pyTruthy(nodeState[`${phase}_finished`])) continue;
        if (phase === "hybrid" && !pyTruthy(nodeState.external_finished)) {
          continue;
        }

        const result = run_pass(node, phase, cycle.ende);
        started += result.gestartet ?? 0;
        add(result);

        if (pyTruthy(result.zeitfenster_abgelaufen)) return finish();

        if (!pyTruthy(result.node_nicht_verfuegbar)) {
          finish_phase(nodeState, phase);
          save(state);
        }
      }
    }

    let progress = 0;
    let failed = false;

    for (const node of cycle.nodes) {
      if (clock() >= cycle.ende) break;
      if (!pyTruthy(cycle.status[node]?.hybrid_finished)) continue;

      const phase = local_nodes.includes(node) ? "local" : "collect";
      if (phase === "collect") {
        const pending = state[pending_collection] ?? {};
        const hasCollectable = Object.values(pending).some((entry) => {
          const job = entry?.job ?? {};
          return job.selected_node === node &&
            job.model_cycle === cycle.start &&
            (entry.status === "submitted" ||
              (entry.status === "completed" && !pyTruthy(entry.accepted)));
        });
        if (!hasCollectable) continue;
      }

      const result = run_pass(node, phase, cycle.ende);
      started += result.gestartet ?? 0;
      add(result);
      progress += result.erzeugt ?? 0;
      failed = failed ||
        pyTruthy(result.verworfen) ||
        pyTruthy(result.node_nicht_verfuegbar);

      if (pyTruthy(result.zeitfenster_abgelaufen)) return finish();
    }

    void started;
    void failed;

    if (!pyTruthy(progress)) {
      sleep(Math.min(30, Math.max(0, cycle.ende - clock())));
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
