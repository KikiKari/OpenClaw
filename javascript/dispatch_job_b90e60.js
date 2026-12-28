#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "45bb01b2f8a81eb829b15d82a6808a4ff46cbfd3b468c1f61cf8c87a1aae6f2e", "source_sha256": "b90e6088073aafc8bfc77b52ab627566c84180d458ce85805f058c9c9482dc0a", "target_language": "javascript"}
// dispatch_job.py — portiert nach javascript
// Quelle: python, workspace@local:skills/multi-nodes-utils/scripts/dispatch_job.py
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

"use strict";

/**
 * Job Dispatcher - Verteilt Jobs auf passende Nodes
 */

const fs = require("node:fs");
const { spawnSync } = require("node:child_process");
const { randomUUID } = require("node:crypto");

function _job_weight_bytes(scriptPath, targetLangsCount) {
  /** Arbeitsvolumen: Dateigröße × Anzahl der Zielsprachen. */
  return fs.statSync(scriptPath).size * targetLangsCount;
}

// Node-Konfiguration
const NODES = {
  node1: { always_available: true, capacity: "medium", priority: 3, description: "Gateway" },
  node2: { always_available: false, capacity: "high", priority: 1, description: "ARM Server" },
  node3: { always_available: false, capacity: "medium", priority: 4, description: "AMD Server" },
  node4: { always_available: false, capacity: "low", priority: 5, device: "Redmi Note 11S" },
  node5: { always_available: false, capacity: "high", priority: 2, device: "openclaw-node5-abstractions (Lenovo)" },
  node6: { always_available: false, device: "Lenovo (Docker)" },
};

const NODE_NAMES = {
  node2: new Set([
    "openclaw-node2",
    "arm64-node",
    "v2202604104722449961",
    "v2202604104722449961.taild25fea.ts.net",
    "100.82.198.122",
  ]),
  node3: new Set([
    "openclaw-node3",
    "openclaw-node3.taild25fea.ts.net",
    "100.73.154.125",
  ]),
  node4: new Set([
    "openclaw-node4",
    "redmi-note-11s",
    "redmi-note-11s.taild25fea.ts.net",
    "100.94.134.39",
  ]),
  node5: new Set([
    "openclaw-node5-abstractions",
    "7d874bdba2feb66572397b38f6749ac5f910c1e3ba28f85c27929a3ad9103202",
  ]),
  node6: new Set(["openclaw-node6"]),
};

function fetch_node_status() {
  /** Gibt zugeordnete OpenClaw-Verbindungszustände zurück; null bedeutet fehlgeschlagene Abfrage. */
  try {
    const result = spawnSync("openclaw", ["nodes", "status", "--json"], {
      encoding: "utf8",
      timeout: 10000,
      maxBuffer: 64 * 1024 * 1024,
    });

    if (result.error || result.status !== 0 || result.signal) {
      return null;
    }

    const payload = JSON.parse(result.stdout);
    if (
      payload === null ||
      typeof payload !== "object" ||
      Array.isArray(payload) ||
      !Array.isArray(payload.nodes)
    ) {
      return null;
    }

    const states = Object.fromEntries(
      Object.keys(NODE_NAMES).map((node) => [node, false]),
    );

    for (const item of payload.nodes) {
      if (
        item === null ||
        typeof item !== "object" ||
        Array.isArray(item)
      ) {
        continue;
      }

      const names = new Set(
        ["displayName", "nodeId", "remoteIp"].map((key) =>
          String(
            Object.prototype.hasOwnProperty.call(item, key)
              ? item[key]
              : "",
          ).toLowerCase(),
        ),
      );

      for (const [node, aliases] of Object.entries(NODE_NAMES)) {
        if ([...names].some((name) => aliases.has(name)) && item.connected === true) {
          states[node] = true;
        }
      }
    }

    states.node1 = true; // erfolgreiche Gateway-Statusabfrage
    return states;
  } catch {
    return null;
  }
}

class JobDispatcher {
  /** Verteilt Jobs anhand ihres Gewichts auf passende Nodes. */

  get_job_weight(scriptPath, targetLangsCount = 1) {
    /** Bewertet das Job-Gewicht. */
    if (!fs.existsSync(scriptPath)) {
      return "medium";
    }

    const totalWork = _job_weight_bytes(scriptPath, targetLangsCount);

    if (totalWork > 50000) {
      return "heavy";
    } else if (totalWork > 10000) {
      return "medium";
    } else {
      return "light";
    }
  }

  select_node(jobWeight) {
    /** Wählt den besten Node anhand des Job-Gewichts. */
    let preferred;

    if (jobWeight === "heavy") {
      preferred = ["node1", "node2", "node5", "node6"];
    } else if (jobWeight === "medium") {
      preferred = ["node1", "node2", "node3", "node6"];
    } else if (jobWeight === "light") {
      preferred = ["node2", "node1", "node3", "node4"];
    } else {
      throw new Error(`Unknown job weight: ${jobWeight}`);
    }

    const states = fetch_node_status();
    for (const nodeId of preferred) {
      if (states && states[nodeId]) {
        return nodeId;
      }
    }
    return null; // kein nachweislich erreichbarer Node
  }

  check_node_available(nodeId) {
    /** Verwendet den aktuellen Verbindungsstatus statt statischer Verfügbarkeit. */
    const states = fetch_node_status();
    return Boolean(states && states[nodeId]);
  }

  execute_translation(job, transport) {
    return execute_translation(job, transport);
  }

  _check_mobile_online() {
    /** Prüft Node4 (Redmi). */
    return this.check_node_available("node4");
  }

  dispatch(
    jobScript,
    targetLangs = ["perl5"],
    sourceText = null,
    sourceLanguage = null,
  ) {
    /** Verteilt einen Job und gibt Informationen dazu zurück. */
    const weight = this.get_job_weight(jobScript, targetLangs.length);
    const selectedNode = this.select_node(weight);
    const translationJobs = [];

    for (const language of targetLangs) {
      const job = {
        job_id: randomUUID(),
        source: String(jobScript),
        target_language: language,
        selected_node: selectedNode,
      };
      if (sourceText !== null && sourceText !== undefined) {
        job.source_text = sourceText;
      }
      if (sourceLanguage !== null && sourceLanguage !== undefined) {
        job.source_language = sourceLanguage;
      }
      translationJobs.push(job);
    }

    return {
      job: String(jobScript),
      weight,
      selected_node: selectedNode,
      target_langs: targetLangs,
      translation_jobs: translationJobs,
      status: selectedNode ? "selected" : "unavailable",
    };
  }
}

function execute_translation(job, transport) {
  /** Führt den Auftrag über einen bereitgestellten Transport aus und prüft das Ergebnis. */
  if (!job.selected_node || transport === null || transport === undefined) {
    throw new Error("no verified node or authorized translation transport");
  }

  const response = transport(job);
  if (
    response === null ||
    typeof response !== "object" ||
    Array.isArray(response)
  ) {
    throw new TypeError("invalid transport response");
  }

  for (const key of ["job_id", "selected_node", "target_language"]) {
    if (response[key] !== job[key]) {
      throw new TypeError("transport response does not match job");
    }
  }

  const code = response.code;
  if (
    response.status !== "ok" ||
    typeof code !== "string" ||
    !code.trim()
  ) {
    throw new TypeError("translation did not complete with code");
  }

  return code;
}

function dispatch_abstraction_job(jobScript, targetLangs) {
  /** Erstellt eine Node-Auswahl und je (Skript, Sprache) einen Auftrag. */
  const dispatcher = new JobDispatcher();
  return dispatcher.dispatch(jobScript, targetLangs);
}

function usage() {
  return [
    "usage: dispatch_job.js --job JOB [--langs LANGS] [--weight {light,medium,heavy}] [--execute]",
    "",
    "Dispatch job to optimal node",
    "",
    "options:",
    "  -h, --help            show this help message and exit",
    "  -j JOB, --job JOB     Path to job script",
    "  -l LANGS, --langs LANGS",
    "                        Comma-separated target languages",
    "  -w {light,medium,heavy}, --weight {light,medium,heavy}",
    "                        Force job weight",
    "  -x, --execute         Actually execute on selected node",
  ].join("\n");
}

function parseArgs(argv) {
  const args = {
    job: undefined,
    langs: "perl5",
    weight: undefined,
    execute: false,
  };

  const fail = (message) => {
    process.stderr.write(`dispatch_job.js: error: ${message}\n`);
    process.stderr.write(`${usage()}\n`);
    return null;
  };

  for (let i = 0; i < argv.length; i += 1) {
    const arg = argv[i];

    if (arg === "-h" || arg === "--help") {
      process.stdout.write(`${usage()}\n`);
      return { help: true };
    }
    if (arg === "-x" || arg === "--execute") {
      args.execute = true;
      continue;
    }

    let option;
    let value;
    if (arg.startsWith("--")) {
      const equalIndex = arg.indexOf("=");
      option = equalIndex === -1 ? arg : arg.slice(0, equalIndex);
      value = equalIndex === -1 ? undefined : arg.slice(equalIndex + 1);
    } else if (/^-[jlw].+/.test(arg)) {
      option = arg.slice(0, 2);
      value = arg.slice(2);
    } else {
      option = arg;
    }

    if (["-j", "--job", "-l", "--langs", "-w", "--weight"].includes(option)) {
      if (value === undefined) {
        if (i + 1 >= argv.length || argv[i + 1].startsWith("-")) {
          return fail(`argument ${option}: expected one argument`);
        }
        value = argv[++i];
      }

      if (option === "-j" || option === "--job") {
        args.job = value;
      } else if (option === "-l" || option === "--langs") {
        args.langs = value;
      } else {
        if (!["light", "medium", "heavy"].includes(value)) {
          return fail(
            `argument ${option}: invalid choice: '${value}' (choose from 'light', 'medium', 'heavy')`,
          );
        }
        args.weight = value;
      }
      continue;
    }

    if (arg === "--") {
      if (i + 1 < argv.length) {
        return fail(`unrecognized arguments: ${argv.slice(i + 1).join(" ")}`);
      }
      break;
    }

    return fail(`unrecognized arguments: ${arg}`);
  }

  if (args.job === undefined) {
    return fail("the following arguments are required: --job/-j");
  }
  return args;
}

function main() {
  const args = parseArgs(process.argv.slice(2));
  if (args === null) {
    return 2;
  }
  if (args.help) {
    return 0;
  }

  const jobPath = args.job;
  if (!fs.existsSync(jobPath)) {
    console.log(`❌ Job not found: ${jobPath}`);
    return 1;
  }

  const dispatcher = new JobDispatcher();
  const targetLangs = args.langs.split(",");

  const weight =
    args.weight || dispatcher.get_job_weight(jobPath, targetLangs.length);

  const selectedNode = dispatcher.select_node(weight);

  console.log("📦 Job Dispatch Information");
  console.log("=".repeat(50));
  console.log(`Job: ${jobPath}`);
  console.log(`Size: ${fs.statSync(jobPath).size} bytes`);
  console.log(`Target langs: ${targetLangs.join(", ")}`);
  console.log(`Job weight: ${weight}`);
  console.log(`Selected node: ${selectedNode === null ? "None" : selectedNode}`);
  console.log("=".repeat(50));

  if (args.execute) {
    process.stderr.write(
      `\nTranslation dispatch on ${selectedNode === null ? "None" : selectedNode} is not implemented.\n`,
    );
    return 1;
  }

  console.log(`\n💡 To execute: ${process.argv[1]} --job ${args.job} --execute`);
  return 0;
}

function gateway_pass_limit(node, available, current, busy) {
  /** Zählt nur aktuelle, gerätegebundene Versuche, niemals historische Abschlüsse. */
  if (!Object.prototype.hasOwnProperty.call(NODES, node) || available[node] !== true) {
    return 0;
  }

  const device =
    available.node_ids && typeof available.node_ids === "object"
      ? available.node_ids[node]
      : undefined;

  const isPythonInt =
    typeof busy === "number" ||
    typeof busy === "boolean";

  if (
    !device ||
    device !== current ||
    !isPythonInt ||
    (typeof busy === "number" && (!Number.isInteger(busy) || busy < 0))
  ) {
    return 0;
  }

  const count = typeof busy === "boolean" ? Number(busy) : busy;
  return Math.max(0, 4 - count);
}

module.exports = {
  NODES,
  NODE_NAMES,
  JobDispatcher,
  _job_weight_bytes,
  fetch_node_status,
  execute_translation,
  dispatch_abstraction_job,
  gateway_pass_limit,
  main,
};

if (require.main === module) {
  process.exitCode = main();
}
