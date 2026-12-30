#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "c21dd4750631c3bc2429c3e8e51abd60dab50d1f8737e829059701a728fb16f6", "source_sha256": "facf6bb54fcde84e25cd756a9234dc124fd68f3d9f0f68da5c77c0d64f0dea9a", "target_language": "javascript"}
// model_phases.py — portiert nach javascript
// Quelle: python, workspace@local:skills/script-abstractions-manager/scripts/model_phases.py
// Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

"use strict";

const PHASE_MODELS = {
  external: Object.freeze([
    "openrouter/deepseek/deepseek-v4.1-flash-1017",
    "openrouter/z-ai/glm-5.3",
    "openrouter/qwen/qwen3-coder-next",
    "openai/gpt-6-luna",
  ]),
  hybrid: Object.freeze([
    "ollama/gemma4:12b",
    "ollama/qwen3.5:9b",
    "openai/gpt-6-luna",
    "openrouter/auto-code",
  ]),
  local: Object.freeze([
    "ollama/mimo-v2.6:9b",
    "ollama/qwen3.5:9b",
    "ollama/gemma4:12b",
    "ollama/qwen3.5:4b",
    "ollama/gemma4:e4b",
  ]),
};

function isDict(value) {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}

function getValue(object, key, defaultValue) {
  if (object instanceof Map) {
    return object.has(key) ? object.get(key) : defaultValue;
  }
  return object != null && Object.prototype.hasOwnProperty.call(object, key)
    ? object[key]
    : defaultValue;
}

function setValue(object, key, value) {
  if (object instanceof Map) {
    object.set(key, value);
  } else {
    object[key] = value;
  }
}

function pyTruthy(value) {
  if (value === null || value === undefined || value === false) return false;
  if (typeof value === "number") return value !== 0;
  if (typeof value === "string" || Array.isArray(value)) return value.length !== 0;
  if (value instanceof Map || value instanceof Set) return value.size !== 0;
  if (isDict(value)) return Object.keys(value).length !== 0;
  return true;
}

function models_for_phase(phase, override = null) {
  if (!Object.prototype.hasOwnProperty.call(PHASE_MODELS, phase)) {
    throw new Error("unknown translation phase");
  }
  return pyTruthy(override) ? [override] : [...PHASE_MODELS[phase]];
}

function next_phase(node_state, cycle_end, now) {
  if (now >= cycle_end) {
    return null;
  }
  if (!pyTruthy(getValue(node_state, "external_finished", false))) {
    return "external";
  }
  if (!pyTruthy(getValue(node_state, "hybrid_finished", false))) {
    return "hybrid";
  }
  return "local";
}

function finish_phase(node_state, phase) {
  if (phase === "external") {
    setValue(node_state, "external_finished", true);
  } else if (phase === "hybrid") {
    if (!pyTruthy(getValue(node_state, "external_finished", false))) {
      throw new Error("external phase has not finished");
    }
    setValue(node_state, "hybrid_finished", true);
  } else if (phase !== "local") {
    throw new Error("unknown translation phase");
  }
}

function can_retry_failed(entry, phase, now = null) {
  if (!isDict(entry) || getValue(entry, "status", undefined) !== "failed") {
    return false;
  }

  const job = getValue(entry, "job", undefined);
  if (!isDict(job)) {
    return false;
  }

  const old = getValue(job, "model_phase", undefined);
  if ((old === "external" && phase === "hybrid") ||
      (old === "hybrid" && phase === "local")) {
    return true;
  }

  const failedAt = getValue(entry, "failed_at", undefined);
  const retryableCapacity = getValue(entry, "failure_reason", undefined) === "worker_capacity";
  return old === phase &&
    (phase === "local" || retryableCapacity) &&
    typeof failedAt === "number" &&
    (now === null || now === undefined ? Date.now() / 1000 : now) - failedAt >= 300;
}

function defaultClock() {
  return Date.now() / 1000;
}

function defaultSleep(seconds) {
  if (seconds <= 0) return;
  const shared = new Int32Array(new SharedArrayBuffer(4));
  Atomics.wait(shared, 0, 0, seconds * 1000);
}

function contains(collection, value) {
  if (collection instanceof Set || collection instanceof Map) {
    return collection.has(value);
  }
  if (Array.isArray(collection) || typeof collection === "string") {
    return collection.includes(value);
  }
  return false;
}

function valuesOf(mapping) {
  if (mapping instanceof Map) return mapping.values();
  if (mapping != null && typeof mapping === "object") {
    return Object.values(mapping);
  }
  return [];
}

function run_gateway_cycle(
  state,
  nodes,
  local_nodes,
  run_pass,
  save,
  {
    clock = defaultClock,
    sleep = defaultSleep,
    duration = 6 * 60 * 60,
    pending_collection = "auftraege",
    priority = null,
    repeat_external = [],
  } = {},
) {
  if (duration <= 0) {
    throw new Error("cycle duration must be positive");
  }

  const now = clock();
  let cycle = getValue(state, "modellzyklus", undefined);
  if (!isDict(cycle) || now >= getValue(cycle, "ende", 0)) {
    cycle = {
      start: now,
      ende: now + duration,
      nodes: [...new Set(nodes)],
      status: Object.create(null),
    };
    if (priority !== null && priority !== undefined) {
      cycle.prioritaet = priority;
    }
    setValue(state, "modellzyklus", cycle);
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
      totals[key] += getValue(result, key, 0);
    }
    unassigned += getValue(result, "nicht_zugeordnet", 0);
  }

  function finish() {
    let unresolved = 0;
    for (const entry of valuesOf(getValue(state, pending_collection, undefined))) {
      if (!isDict(entry) || !isDict(getValue(entry, "job", undefined))) {
        continue;
      }
      const job = getValue(entry, "job", undefined);
      if (getValue(job, "model_cycle", undefined) !== cycle.start) {
        continue;
      }
      if (getValue(entry, "status", undefined) !== "completed" ||
          !pyTruthy(getValue(entry, "accepted", false))) {
        unresolved += 1;
      }
    }

    let unfinishedNodes = 0;
    for (const node of cycle.nodes) {
      const nodeState = getValue(cycle.status, node, undefined);
      const finished = ["external", "hybrid"].every((phase) =>
        pyTruthy(getValue(nodeState, `${phase}_finished`, false)),
      );
      if (!finished) unfinishedNodes += 1;
    }

    totals.verworfen = unassigned + unresolved + unfinishedNodes;
    return totals;
  }

  let idleRounds = 0;
  while (clock() < cycle.ende) {
    let started = 0;

    for (const phase of ["external", "hybrid"]) {
      for (const node of cycle.nodes) {
        if (clock() >= cycle.ende) {
          return finish();
        }

        let nodeState = getValue(cycle.status, node, undefined);
        if (nodeState === undefined) {
          nodeState = {};
          setValue(cycle.status, node, nodeState);
        }

        if (pyTruthy(getValue(nodeState, `${phase}_finished`, false))) {
          continue;
        }
        if (phase === "hybrid" &&
            !pyTruthy(getValue(nodeState, "external_finished", false))) {
          continue;
        }

        const result = run_pass(node, phase, cycle.ende);
        started += getValue(result, "gestartet", 0);
        add(result);

        if (pyTruthy(getValue(result, "zeitfenster_abgelaufen", false))) {
          return finish();
        }
        if (!pyTruthy(getValue(result, "node_nicht_verfuegbar", false))) {
          finish_phase(nodeState, phase);
          save(state);
        }
      }
    }

    let progress = 0;
    for (const node of cycle.nodes) {
      if (clock() >= cycle.ende) {
        break;
      }

      if ((!contains(local_nodes, node) && !contains(repeat_external, node)) ||
          !pyTruthy(getValue(
            getValue(cycle.status, node, undefined),
            "hybrid_finished",
            false,
          ))) {
        continue;
      }

      const phase = contains(local_nodes, node) ? "local" : "external";
      const result = run_pass(node, phase, cycle.ende);
      started += getValue(result, "gestartet", 0);
      add(result);
      progress += getValue(result, "erzeugt", 0);

      if (pyTruthy(getValue(result, "zeitfenster_abgelaufen", false))) {
        return finish();
      }
    }

    if (progress) {
      idleRounds = 0;
    }
    if (!progress) {
      // Historische Fehler ignorieren. Für verspätete Ergebnisse einen weiteren Durchlauf zulassen.
      idleRounds = started ? 0 : idleRounds + 1;
      if (idleRounds >= 2) {
        break;
      }
      if (!started) {
        sleep(Math.min(15, Math.max(0, cycle.ende - clock())));
        continue;
      }
      const remaining = cycle.ende - clock();
      if (remaining <= 0) {
        break;
      }
      sleep(Math.min(30, remaining));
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
