#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "f00860ca0ce3f4c75400c5b0c3724de21ba394b3b4eba7eadc0d1c0a7138503d", "source_sha256": "a31945a81504b911c77559a9bed77b74bf3d3be4f62892c7c85a3398598ddd53", "target_language": "javascript"}
// db_maintainer_mod.py — portiert nach javascript
// Quelle: python, OpenClaw@gateway2:tmp/db_maintainer_mod.py
// Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

"use strict";

/**
 * Database Maintainer Sub-Agent
 * Automatisierte Datenbank-Wartung mit 30-Minuten-Checks, stuendlichen Backups
 * (3 Tage Aufbewahrung), Ausfuehrung des band-tree-Befehls fuer
 * important/openclaw-tree.txt
 */

const fs = require("fs");
const path = require("path");
const crypto = require("crypto");
const { spawnSync } = require("child_process");

const WORKSPACE = "/workspace";
const DB_DIR = path.join(WORKSPACE, "db");
const BACKUP_DIR = path.join(DB_DIR, "backups");
const LOG_DIR = path.join(WORKSPACE, "logs", "db-maintainer");
const IMPORTANT_DIR = path.join(WORKSPACE, "important");

const CHECK_INTERVAL_MS = 30 * 60 * 1000;
const BACKUP_INTERVAL_MS = 60 * 60 * 1000;
const RETENTION_DAYS = 3;
const DB_EXTENSIONS = new Set([".db", ".sqlite", ".sqlite3"]);

// Verzeichnisse erstellen
fs.mkdirSync(BACKUP_DIR, { recursive: true });
fs.mkdirSync(LOG_DIR, { recursive: true });
fs.mkdirSync(IMPORTANT_DIR, { recursive: true });

function pad(value) {
  return String(value).padStart(2, "0");
}

function formatDate(date) {
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}`;
}

function formatDateTime(date) {
  return (
    `${formatDate(date)} ` +
    `${pad(date.getHours())}:${pad(date.getMinutes())}:${pad(date.getSeconds())}`
  );
}

function timestampForFile(date) {
  return (
    `${date.getFullYear()}${pad(date.getMonth() + 1)}${pad(date.getDate())}_` +
    `${pad(date.getHours())}${pad(date.getMinutes())}${pad(date.getSeconds())}`
  );
}

class Logger {
  /** Einfacher Logger mit Datei-Ausgabe */
  constructor() {
    const today = formatDate(new Date());
    this.logFile = path.join(LOG_DIR, `${today}.log`);
  }

  log(level, message) {
    const timestamp = formatDateTime(new Date());
    const line = `[${timestamp}] [${level}] ${message}`;
    console.log(line);
    try {
      fs.appendFileSync(this.logFile, line + "\n", "utf8");
    } catch (err) {
      console.error(`[${timestamp}] [ERROR] Logdatei nicht schreibbar: ${err.message}`);
    }
  }
}

let sqliteModule = null;
let sqliteChecked = false;

function getSqliteModule() {
  if (!sqliteChecked) {
    sqliteChecked = true;
    try {
      sqliteModule = require("node:sqlite");
    } catch (err) {
      sqliteModule = null;
    }
  }
  return sqliteModule;
}

function runSql(dbPath, sql) {
  const mod = getSqliteModule();
  if (mod && typeof mod.DatabaseSync === "function") {
    const db = new mod.DatabaseSync(dbPath);
    try {
      const statement = db.prepare(sql);
      const rows = statement.all();
      return rows
        .map((row) => Object.values(row).map((value) => String(value)).join("|"))
        .join("\n");
    } finally {
      db.close();
    }
  }

  const result = spawnSync("sqlite3", [dbPath, sql], {
    encoding: "utf8",
    maxBuffer: 64 * 1024 * 1024,
  });
  if (result.error) {
    throw result.error;
  }
  if (result.status !== 0) {
    const detail = (result.stderr || "").trim();
    throw new Error(detail || `sqlite3 wurde mit Status ${result.status} beendet`);
  }
  return result.stdout;
}

function listDatabases() {
  let entries;
  try {
    entries = fs.readdirSync(DB_DIR, { withFileTypes: true });
  } catch (err) {
    return [];
  }
  return entries
    .filter((entry) => entry.isFile() && DB_EXTENSIONS.has(path.extname(entry.name).toLowerCase()))
    .map((entry) => path.join(DB_DIR, entry.name))
    .sort();
}

function sha256File(filePath) {
  const hash = crypto.createHash("sha256");
  hash.update(fs.readFileSync(filePath));
  return hash.digest("hex");
}

function checkDatabases(logger) {
  const databases = listDatabases();
  if (databases.length === 0) {
    logger.log("INFO", "Keine Datenbanken zur Pruefung gefunden");
    return;
  }

  for (const dbPath of databases) {
    try {
      const integrity = runSql(dbPath, "PRAGMA integrity_check;").trim();
      if (integrity.toLowerCase() === "ok") {
        logger.log("INFO", `Integritaetspruefung OK: ${dbPath}`);
      } else {
        logger.log("WARN", `Integritaetspruefung fehlgeschlagen: ${dbPath} -> ${integrity}`);
      }
    } catch (err) {
      logger.log("ERROR", `Integritaetspruefung nicht moeglich fuer ${dbPath}: ${err.message}`);
      continue;
    }

    try {
      runSql(dbPath, "PRAGMA optimize;");
      logger.log("INFO", `Optimierung ausgefuehrt: ${dbPath}`);
    } catch (err) {
      logger.log("WARN", `Optimierung fehlgeschlagen fuer ${dbPath}: ${err.message}`);
    }
  }
}

function backupDatabases(logger) {
  const databases = listDatabases();
  if (databases.length === 0) {
    logger.log("INFO", "Keine Datenbanken zum Sichern gefunden");
    return;
  }

  const stamp = timestampForFile(new Date());
  const manifest = {
    created: new Date().toISOString(),
    files: [],
  };

  for (const dbPath of databases) {
    const base = path.basename(dbPath);
    const target = path.join(BACKUP_DIR, `${base}.${stamp}.bak`);
    try {
      fs.copyFileSync(dbPath, target);
      const hash = sha256File(target);
      const size = fs.statSync(target).size;
      manifest.files.push({ source: dbPath, backup: target, sha256: hash, size });
      logger.log("INFO", `Backup erstellt: ${target} (sha256=${hash})`);
    } catch (err) {
      logger.log("ERROR", `Backup fehlgeschlagen fuer ${dbPath}: ${err.message}`);
    }
  }

  const manifestPath = path.join(BACKUP_DIR, `manifest_${stamp}.json`);
  try {
    fs.writeFileSync(manifestPath, JSON.stringify(manifest, null, 2), "utf8");
    logger.log("INFO", `Backup-Manifest geschrieben: ${manifestPath}`);
  } catch (err) {
    logger.log("ERROR", `Backup-Manifest nicht schreibbar: ${err.message}`);
  }
}

function cleanupBackups(logger) {
  const cutoff = Date.now() - RETENTION_DAYS * 24 * 60 * 60 * 1000;
  let entries;
  try {
    entries = fs.readdirSync(BACKUP_DIR, { withFileTypes: true });
  } catch (err) {
    logger.log("ERROR", `Backup-Verzeichnis nicht lesbar: ${err.message}`);
    return;
  }

  let removed = 0;
  for (const entry of entries) {
    if (!entry.isFile()) {
      continue;
    }
    const filePath = path.join(BACKUP_DIR, entry.name);
    try {
      const stats = fs.statSync(filePath);
      if (stats.mtimeMs < cutoff) {
        fs.unlinkSync(filePath);
        removed += 1;
        logger.log("INFO", `Altes Backup entfernt: ${filePath}`);
      }
    } catch (err) {
      logger.log("WARN", `Backup konnte nicht geprueft/entfernt werden: ${filePath}: ${err.message}`);
    }
  }

  logger.log("INFO", `Backup-Bereinigung abgeschlossen, ${removed} Datei(en) entfernt`);
}

function runBandTree(logger) {
  const target = path.join(IMPORTANT_DIR, "openclaw-tree.txt");
  const result = spawnSync("band", ["tree"], {
    encoding: "utf8",
    maxBuffer: 64 * 1024 * 1024,
  });

  if (result.error) {
    logger.log("ERROR", `band tree konnte nicht gestartet werden: ${result.error.message}`);
    return;
  }
  if (result.status !== 0) {
    const detail = (result.stderr || "").trim();
    logger.log("ERROR", `band tree beendet mit Status ${result.status}: ${detail}`);
    return;
  }

  try {
    fs.writeFileSync(target, result.stdout, "utf8");
    logger.log("INFO", `Band-Tree geschrieben: ${target} (${Buffer.byteLength(result.stdout, "utf8")} Bytes)`);
  } catch (err) {
    logger.log("ERROR", `Band-Tree nicht schreibbar (${target}): ${err.message}`);
  }
}

function runCycle(logger, state) {
  try {
    checkDatabases(logger);
  } catch (err) {
    logger.log("ERROR", `Datenbankpruefung fehlgeschlagen: ${err && err.stack ? err.stack : err}`);
  }

  try {
    runBandTree(logger);
  } catch (err) {
    logger.log("ERROR", `band tree fehlgeschlagen: ${err && err.stack ? err.stack : err}`);
  }

  const now = Date.now();
  if (now - state.lastBackup >= BACKUP_INTERVAL_MS) {
    try {
      backupDatabases(logger);
      cleanupBackups(logger);
      state.lastBackup = now;
    } catch (err) {
      logger.log("ERROR", `Backup-Lauf fehlgeschlagen: ${err && err.stack ? err.stack : err}`);
    }
  }
}

function main() {
  const logger = new Logger();
  const once = process.argv.includes("--once");
  const state = { lastBackup: 0 };

  logger.log("INFO", "Database Maintainer gestartet");

  runCycle(logger, state);

  if (once) {
    logger.log("INFO", "Einmaliger Lauf beendet");
    return;
  }

  const timer = setInterval(() => runCycle(logger, state), CHECK_INTERVAL_MS);

  const shutdown = (signal) => {
    logger.log("INFO", `Signal ${signal} empfangen, Database Maintainer wird beendet`);
    clearInterval(timer);
    process.exit(0);
  };

  process.on("SIGINT", () => shutdown("SIGINT"));
  process.on("SIGTERM", () => shutdown("SIGTERM"));
}

main();
