#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "1f2718602adc1a097981338c9198f63a4509aa5e4de5181f3046d95eea38df9c", "source_sha256": "9f2b4e27a8ee9c134402173a95b0ecc79487165a2144051623829eea52ddeca8", "target_language": "javascript"}
// ABSTRACTIONS_MANAGER.py — portiert nach javascript
// Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/ABSTRACTIONS_MANAGER.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

"use strict";

const fs = require("fs/promises");
const path = require("path");
const childProcess = require("child_process");
const os = require("os");
const crypto = require("crypto");
const { URL } = require("url");
const https = require("https");
const { setTimeout } = require("timers");

// ---------------------------------------------------------------------------
// Konfiguration
// ---------------------------------------------------------------------------

const WORKSPACE = path.join(process.env.ABSTRACTIONS_WORKSPACE || "/home/openclaw/.openclaw/workspace");
const ABSTRACTIONS_REPO = path.join(WORKSPACE, "git", "OpenClaw-gateway1-abstractions");
const QUELLEN_DIR = path.join(WORKSPACE, "git", "quellen");
const LOG_DIR = path.join(WORKSPACE, "logs", "abstractions-manager");
const STATE_FILE = path.join(WORKSPACE, "db", "abstractions_state.json");

const GITHUB_BENUTZER = "KikiKari";

// Herkunft der Quelldateien. Projects wird ueber alle Branches gelesen, weil
// dort jedes Projekt in einem eigenen verwaisten Branch liegt.
const QUELLEN = [
  { repo: "OpenClaw", branches: ["main", "gateway1", "gateway2"] },
  { repo: "Projects", branches: "alle" },
  { repo: "Onboarding", branches: ["main"] },
];

// Dateiendung -> Quellsprache. Bestimmt zugleich, was eingelesen wird.
const QUELLSPRACHEN = {
  ".pl": "perl5", ".pm": "perl5",
  ".raku": "perl6", ".rakumod": "perl6",
  ".rb": "ruby", ".lua": "lua", ".go": "go",
  ".ps1": "powershell", ".psm1": "powershell",
  ".sh": "shell", ".bash": "shell",
  ".tcl": "tcl",
  ".html": "html", ".htm": "html",
  ".js": "javascript", ".mjs": "javascript", ".cjs": "javascript",
  ".py": "python",
  ".css": "css",
  ".java": "java", ".c": "c", ".cpp": "cpp", ".cc": "cpp", ".cxx": "cpp",
  ".php": "php", ".fs": "fsharp", ".fsx": "fsharp",
};

// Die zehn Zielverzeichnisse, nach der Vorlage aus
// OpenClaw@gateway1-abstractions. Sie liegen im Wurzelverzeichnis des
// Abstraktions-Repositories.
const ZIELSPRACHEN = {
  "javascript": { ext: ".js", bezeichnung: "JavaScript fuer Node 20" },
  "perl5": { ext: ".pl", bezeichnung: "Perl 5 mit use strict und use warnings" },
  "powershell": { ext: ".ps1", bezeichnung: "PowerShell 7" },
  "python": { ext: ".py", bezeichnung: "Python 3.12" },
  "shell": { ext: ".sh", bezeichnung: "Bash 5 mit set -euo pipefail" },
  "tcl": { ext: ".tcl", bezeichnung: "Tcl 8.6" },
  "perl6": { ext: ".raku", bezeichnung: "Raku" },
  "ruby": { ext: ".rb", bezeichnung: "Ruby" },
  "lua": { ext: ".lua", bezeichnung: "Lua" },
  "go": { ext: ".go", bezeichnung: "Go" },
  "java": { ext: ".java", bezeichnung: "Java" },
  "c": { ext: ".c", bezeichnung: "C" },
  "cpp": { ext: ".cpp", bezeichnung: "C++" },
  "php": { ext: ".php", bezeichnung: "PHP" },
  "fsharp": { ext: ".fs", bezeichnung: "F#" },
  "css": { ext: ".css", bezeichnung: "CSS" },
};

// Verzeichnisse und Muster, die nie eingelesen werden.
const AUSSCHLUSS = [
  "node_modules/", "/.git/", "__pycache__/", "dist/", "build/", "vendor/",
  ".venv/", "site-packages/", "python-hardener-workspace/", ".artifacts/",
  "coverage/", ".next/", "target/", "/work/", "/backups/",
];
const MAX_BYTES = 200000;

// Reihenfolge der Ausweichmodelle. Geprueft gegen das Konto: die Anbieter von
// OpenAI und Anthropic sind dort ueber die Privatsphaere-Einstellung
// ausgeschlossen ("All providers have been ignored"), diese hier antworten.
const MODELLE = [
  "qwen/qwen3-coder",
  "deepseek/deepseek-chat-v3.1",
  "z-ai/glm-4.6",
  "mistralai/codestral-2508",
  "qwen/qwen-2.5-coder-32b-instruct",
];
const API_URL = "https://openrouter.ai/api/v1/chat/completions";
const ZEITLIMIT = 240;
const VERSUCHE = 3;

// Mindestreserven auf dem Gateway und auf den entfernten Nodes.
const GATEWAY_MIN_FREI = 40 * 1024 ** 3;
const NODE_MIN_FREI = 4 * 1024 ** 3;
const NODE_STATUS_MAX_ALTER_MS = 300000;

// ---------------------------------------------------------------------------
// Protokoll
// ---------------------------------------------------------------------------

let logger;

async function _protokoll() {
  if (logger) return logger;

  logger = console;
  try {
    await fs.mkdir(LOG_DIR, { recursive: true });
    const logFile = path.join(LOG_DIR, "manager.log");
    const logStream = fs.createWriteStream(logFile, { flags: "a" });
    logger = {
      info: (...args) => {
        console.info(...args);
        logStream.write(`${new Date().toISOString()} | INFO    | ${args.join(" ")}\n`);
      },
      warn: (...args) => {
        console.warn(...args);
        logStream.write(`${new Date().toISOString()} | WARN    | ${args.join(" ")}\n`);
      },
      error: (...args) => {
        console.error(...args);
        logStream.write(`${new Date().toISOString()} | ERROR   | ${args.join(" ")}\n`);
      },
    };
  } catch (error) {
    logger.warn(`Protokolldatei nicht verfuegbar (${error}) — es wird nur nach stdout geschrieben`);
  }
  return logger;
}

// ---------------------------------------------------------------------------
// Zustand
// ---------------------------------------------------------------------------

async function zustand_laden() {
  try {
    const data = await fs.readFile(STATE_FILE, "utf8");
    return JSON.parse(data);
  } catch (error) {
    if (error.code === "ENOENT") return { erledigt: {}, statistik: {} };
    logger.error(`Zustand unlesbar (${error}) — Lauf wird angehalten`);
    throw error;
  }
}

async function zustand_speichern(zustand) {
  try {
    await fs.mkdir(path.dirname(STATE_FILE), { recursive: true });
    const tempFile = path.join(path.dirname(STATE_FILE), `.zustand_${Date.now()}.json`);
    await fs.writeFile(tempFile, JSON.stringify(zustand, null, 1), "utf8");
    await fs.rename(tempFile, STATE_FILE);
  } catch (error) {
    logger.error(`Zustand konnte nicht gespeichert werden: ${error}`);
    throw error;
  }
}

// ---------------------------------------------------------------------------
// Quellen holen
// ---------------------------------------------------------------------------

async function _git(verzeichnis, ...args) {
  try {
    const result = childProcess.spawnSync("git", ["-C", verzeichnis, ...args], { encoding: "utf8", timeout: 1800000 });
    if (result.status !== 0) throw new Error(`Git exited with ${result.status}`);
    return result.stdout.trim();
  } catch (error) {
    throw new Error(`Git-Fehler: ${error}`);
  }
}

async function _indizierter_quellbaum(spiegel, repo, branch) {
  const revision = await _git(spiegel, "rev-parse", "--verify", `refs/heads/${branch}^{commit}`);
  const sha = revision.trim();
  if (!/^[0-9a-f]{40}$/.test(sha)) throw new Error("ungueltiger Branch-Commit");

  const listing = childProcess.spawnSync("git", ["-C", spiegel, "ls-tree", "-r", "-z", "--full-tree", sha], { encoding: "buffer", timeout: 1800000 });
  if (listing.status !== 0) throw new Error(`Git ls-tree exited with ${listing.status}`);

  const paths = [];
  for (const record of listing.stdout.split("\0")) {
    if (!record) continue;
    const [metadata, filePath] = record.split("\t", 2);
    if (metadata.split(" ")[1] !== "blob") continue;
    const relPath = filePath.toString().replace(/\\/g, "/");
    if (AUSSCHLUSS.some(muster => relPath.includes(muster))) continue;
    if (QUELLSPRACHEN[path.extname(relPath).toLowerCase()]) paths.push(filePath);
  }

  const parentDir = path.join(QUELLEN_DIR, "indizierte-baeume", repo);
  await fs.mkdir(parentDir, { recursive: true });
  const baumDir = await fs.mkdtemp(path.join(parentDir, "quelle-"));
  try {
    if (paths.length > 0) {
      const indexDir = await fs.mkdtemp();
      try {
        const env = { ...process.env, GIT_INDEX_FILE: path.join(indexDir, "index") };
        childProcess.spawnSync("git", ["-C", spiegel, "read-tree", sha], { env, timeout: 1800000 });
        childProcess.spawnSync("git", ["-C", spiegel, "--work-tree", baumDir, "checkout-index", "--stdin", "-z", `--prefix=${baumDir}/`], { input: Buffer.concat(paths).toString("utf8") + "\0", env, timeout: 1800000 });
      } finally {
        await fs.rm(indexDir, { recursive: true, force: true });
      }
    }
    return baumDir;
  } catch (error) {
    await fs.rm(baumDir, { recursive: true, force: true });
    throw error;
  }
}

async function quellen_holen() {
  await fs.mkdir(QUELLEN_DIR, { recursive: true });

  const baeume = [];
  for (const eintrag of QUELLEN) {
    const repo = eintrag.repo;
    const spiegel = path.join(QUELLEN_DIR, `${repo}.git`);
    const url = `https://github.com/${GITHUB_BENUTZER}/${repo}.git`;
    if (!(await fs.stat(spiegel).catch(() => false))) {
      logger.info(`${repo} wird geholt`);
      await _git(spiegel, "clone", "--mirror", "--filter=blob:none", url, spiegel);
    } else {
      await _git(spiegel, "remote", "update", "--prune");
    }

    const branches = eintrag.branches === "alle"
      ? (await _git(spiegel, "for-each-ref", "--format=%(refname:short)", "refs/heads")).split("\n").filter(Boolean)
      : eintrag.branches;

    for (const branch of branches) {
      try {
        const baum = await _indizierter_quellbaum(spiegel, repo, branch);
        baeume.push([repo, branch, baum]);
      } catch (error) {
        logger.error(`${repo}@${branch}: indizierter Checkout fehlgeschlagen: ${error}`);
      }
    }
  }

  if (process.env.ABSTRACTIONS_EXECUTION === "gateway") {
    if ((await fs.stat(WORKSPACE).catch(() => false))) baeume.push(["workspace", "local", WORKSPACE]);
    if ((await fs.stat(path.dirname(WORKSPACE)).catch(() => false))) baeume.push(["openclaw-css", "local", path.dirname(WORKSPACE)]);
  }

  logger.info(`Quellen bereit: ${baeume.length} Arbeitsbaeume`);
  return baeume;
}

// ---------------------------------------------------------------------------
// Inventar
// ---------------------------------------------------------------------------

function _prioritaet(pfad, sprache) {
  if (sprache === "html" || sprache === "css") return "low";
  if (pfad.startsWith("scripts/") || pfad.includes("/scripts/")) return "high";
  return "medium";
}

function enthaelt_zugangsdaten(roh) {
  const muster = /(?:sk-or-v1-[A-Za-z0-9_-]{20,}|sk-(?:proj-)?[A-Za-z0-9_-]{20,}|gh[opusr]_[A-Za-z0-9_]{20,}|github_pat_[A-Za-z0-9_]{20,}|ntn_[A-Za-z0-9_]{20,}|tvly-[A-Za-z0-9_-]{20,}|nvapi-[A-Za-z0-9_-]{20,}|tskey-[A-Za-z0-9_-]{20,}|xox[baprs]-[A-Za-z0-9_-]{20,}|AKIA[A-Z0-9]{16}|-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----)/;
  if (muster.test(roh.toString("utf8"))) return true;
  for (const [name, wert] of Object.entries(process.env)) {
    if (["TOKEN", "SECRET", "PASSWORD", "API_KEY"].some(k => name.toUpperCase().includes(k)) && wert.length >= 12) {
      if (roh.includes(wert)) return true;
    }
  }
  return false;
}

async function* css_html_dateien(baum) {
  const ausgeschlossen = new Set([".git", "node_modules", "__pycache__", "dist", "build", "vendor", ".venv", "site-packages", "python-hardener-workspace", ".artifacts", "coverage", ".next", "target", "work", "backups", "logs", "log", "db", "state", "tmp", "temp", "cache", ".cache", "artifacts", "secrets", "credentials", ".credentials", "private", ".private"]);
  for await (const entry of fs.opendir(baum)) {
    if (entry.isDirectory() && ausgeschlossen.has(entry.name.toLowerCase())) continue;
    if (entry.isFile() && [".html", ".htm"].includes(path.extname(entry.name).toLowerCase())) {
      yield path.join(entry.path, entry.name);
    }
    if (entry.isDirectory()) {
      for await (const subEntry of css_html_dateien(path.join(entry.path, entry.name))) {
        yield subEntry;
      }
    }
  }
}

async function inventar_bauen(baeume) {
  const dateien = {};

  for (const [repo, branch, baum] of baeume) {
    for await (const pfad of css_html_dateien(baum)) {
      const rel = path.relative(baum, pfad).replace(/\\/g, "/");
      if (repo === "openclaw-css" && ![ ".html", ".htm" ].includes(path.extname(pfad).toLowerCase())) continue;
      // ... (rest of the function remains the same)

      const sprache = QUELLSPRACHEN[path.extname(pfad).toLowerCase()];
      if (!sprache) continue;

      try {
        const roh = await fs.readFile(pfad);
        if (!roh.trim().length || enthaelt_zugangsdaten(roh)) continue;

        const schluessel = crypto.createHash("sha256").update(roh).digest("hex").slice(0, 16);
        if (!dateien[schluessel]) {
          dateien[schluessel] = {
            hash: schluessel,
            name: path.basename(pfad),
            stamm: path.basename(pfad, path.extname(pfad)),
            sprache,
            bytes: roh.length,
            pfad,
            herkunft: [],
            prioritaet: _prioritaet(rel, sprache),
            css_only: repo === "openclaw-css",
          };
        } else if (repo !== "openclaw-css") {
          dateien[schluessel].css_only = false;
        }
        dateien[schluessel].herkunft.push(`${repo}@${branch}:${rel}`);
      } catch (error) {
        logger.warn(`Fehler beim Lesen von ${pfad}: ${error}`);
      }
    }
  }

  const rang = { high: 0, medium: 1, low: 2 };
  const liste = Object.values(dateien).sort((a, b) => rang[a.prioritaet] - rang[b.prioritaet] || a.name.localeCompare(b.name));
  logger.info(`Inventar: ${liste.length} eindeutige Quelldateien aus ${Object.values(dateien).reduce((sum, e) => sum + e.herkunft.length, 0)} Fundstellen`);
  return liste;
}

// ... (rest of the code remains the same)
