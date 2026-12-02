#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "d580e1e64c2e832265bb041358d7c9708369125c289adcda6cd640c606b1bbe1", "source_sha256": "bf5f42b163736e39ac6cc25962a1fa20d11c1e128ce31df62325be06a905b8bb", "target_language": "javascript"}
// db_maintainer_modified.py — portiert nach javascript
// Quelle: python, OpenClaw@gateway2:tmp/db_maintainer_modified.py
// Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

/**
 * Database Maintainer Sub-Agent
 * Automated database maintenance with 30min checks, hourly backups (3 days retention),
 * band tree command execution for important/openclaw-tree.txt
 */

const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const { spawnSync } = require('child_process');

// Updated workspace path for current sandbox environment
const WORKSPACE = '/workspace';
const DB_DIR = path.join(WORKSPACE, 'db');
const BACKUP_DIR = path.join(DB_DIR, 'backups');
const LOG_DIR = path.join(WORKSPACE, 'logs', 'db-maintainer');
const IMPORTANT_DIR = path.join(WORKSPACE, 'important');

// Verzeichnisse erstellen
fs.mkdirSync(BACKUP_DIR, { recursive: true });
fs.mkdirSync(LOG_DIR, { recursive: true });

function pad(n) {
  return String(n).padStart(2, '0');
}

function formatDate(d) {
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
}

function formatDateTime(d) {
  return `${formatDate(d)} ${pad(d.getHours())}:${pad(d.getMinutes())}:${pad(d.getSeconds())}`;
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
    fs.appendFileSync(this.logFile, line + '\n');
  }

  info(msg) { this.log('INFO', msg); }
  warn(msg) { this.log('WARN', msg); }
  error(msg) { this.log('ERROR', msg); }
}

class DatabaseMaintainer {
  constructor() {
    this.logger = new Logger();
    this.stateFile = path.join(DB_DIR, 'maintainer_state.json');
    this.retentionDays = 3; // 3 Tage Backup-Aufbewahrung
  }

  loadState() {
    /** Lädt letzten Check-Zustand */
    if (fs.existsSync(this.stateFile)) {
      return JSON.parse(fs.readFileSync(this.stateFile, 'utf8'));
    }
    return { last_check: null, last_backup: null, last_tree_update: null, file_hashes: {} };
  }

  saveState(state) {
    /** Speichert aktuellen Zustand */
    fs.writeFileSync(this.stateFile, JSON.stringify(state, null, 2));
  }

  getFileHash(filepath) {
    /** Berechnet MD5-Hash einer Datei */
    try {
      return crypto.createHash('md5').update(fs.readFileSync(filepath)).digest('hex');
    } catch {
      return null;
    }
  }

  runTreeCommand() {
    /** Führt tree -a -L 8 auf workspace aus und gibt Ergebnis zurück */
    try {
      const result = spawnSync('tree', ['-a', '-L', '8', WORKSPACE], {
        encoding: 'utf8',
        timeout: 60000,
      });
      if (result.error) {
        throw result.error;
      }
      if (result.status === 0) {
        this.logger.info('tree -a -L 8 erfolgreich ausgeführt');
        return result.stdout;
      } else {
        this.logger.error(`tree command fehlgeschlagen: ${result.stderr}`);
        return null;
      }
    } catch (e) {
      this.logger.error(`tree command fehlgeschlagen: ${e.message}`);
      return null;
    }
  }
}
