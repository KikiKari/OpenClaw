#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "6197ee740250790797fe7a7d51b00518bc3aef8cfda1cae302c0b92a6a7561e3", "source_sha256": "b32d66307e1a3da0f8c6d75edd5baa6dc5d44def64694504db90e3150bc4ac19", "target_language": "javascript"}
// sync_agent.py — portiert nach javascript
// Quelle: python, OpenClaw@gateway1:skills/clawhub-git-sync-agent/scripts/sync_agent.py
// Erzeugt: 2026-11-30 durch ABSTRACTIONS_MANAGER.py

/**
 * Permanenter ClawHub ↔ Git Sync Agent
 * Multi-Node fähig, stündliche Ausführung
 */

import fs from 'fs';
import path from 'path';
import { fileURLToPath } from 'url';
import { execSync } from 'child_process';
import { createGzip } from 'zlib';
import { pipeline } from 'stream/promises';
import { promisify } from 'util';
import { createWriteStream, mkdirSync, statSync, existsSync } from 'fs';
import { spawnSync } from 'child_process';

// Import sync functions (angenommen, sie sind in derselben Struktur verfügbar)
const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const scriptsDir = path.join('/home/openclaw/.openclaw/workspace/scripts');
import('./sync_clawhub_git.js').then(({ sync_to_git, sync_to_clawhub, log, validate_skill, get_file_hash }) => {
  const syncToGit = sync_to_git;
  const syncToClawhub = sync_to_clawhub;
  const logFunc = log;
  const validateSkill = validate_skill;
  const getFileHash = get_file_hash;

  const CLAWHUB_DIR = '/home/openclaw/.openclaw/workspace/skills';
  const GIT_DIR = '/home/openclaw/.openclaw/workspace/git/skills';
  const STATE_FILE = '/home/openclaw/.openclaw/workspace/db/sync_state.json';
  const BACKUP_ROOT = '/home/openclaw/.openclaw/workspace/backups/sync_agent';

  /**
   * Lädt den Sync-State
   */
  function loadState() {
    try {
      if (fs.existsSync(STATE_FILE)) {
        const data = fs.readFileSync(STATE_FILE, 'utf8');
        return JSON.parse(data);
      }
    } catch (err) {
      logFunc(`Fehler beim Laden des States: ${err}`, 'ERROR');
    }
    return { sync_history: [], pending: [] };
  }

  /**
   * Speichert den Sync-State
   */
  function saveState(state) {
    const dir = path.dirname(STATE_FILE);
    if (!fs.existsSync(dir)) {
      fs.mkdirSync(dir, { recursive: true });
    }
    fs.writeFileSync(STATE_FILE, JSON.stringify(state, null, 2));
  }

  /**
   * Findet nur valide Skill-Verzeichnisse in beiden Verzeichnissen.
   */
  function getAllSkills() {
    const readDirSafe = (dir) => {
      try {
        return fs.readdirSync(dir).filter(f => {
          const fullPath = path.join(dir, f);
          const stat = fs.statSync(fullPath);
          if (!stat.isDirectory()) return false;
          if (f.startsWith('.') || f.startsWith('_')) return false;
          const skillMd = path.join(fullPath, 'SKILL.md');
          return fs.existsSync(skillMd);
        });
      } catch (err) {
        return [];
      }
    };

    const clawhubSkills = new Set(readDirSafe(CLAWHUB_DIR));
    const gitSkills = new Set(readDirSafe(GIT_DIR));

    const all = new Set([...clawhubSkills, ...gitSkills]);
    return Array.from(all);
  }

  /**
   * Initialisiert Git-Repo wenn nötig
   */
  function initGitRepo(skillPath, skillName) {
    const gitDir = path.join(skillPath, '.git');
    if (!fs.existsSync(gitDir)) {
      try {
        process.chdir(skillPath);
        execSync('git init', { stdio: 'pipe' });
        execSync('git add .', { stdio: 'pipe' });
        execSync(`git commit -m "Initial commit: ${skillName} skill"`, { stdio: 'pipe' });
        logFunc(`Git initialized for ${skillName}`);
      } catch (err) {
        logFunc(`Git init failed for ${skillName}: ${err.message}`, 'ERROR');
      }
    }
  }

  /**
   * Creates a timestamped tar.gz backup of a skill directory.
   */
  async function backupSkillDir(skillPath, skillName) {
    if (!fs.existsSync(skillPath)) return;

    const timestamp = new Date().toISOString().replace(/[-:.]/g, '').split('T')[0] + new Date().toISOString().split('T')[1].split('.')[0];
    const backupDir = path.join(BACKUP_ROOT, timestamp);
    if (!fs.existsSync(backupDir)) {
      fs.mkdirSync(backupDir, { recursive: true });
    }

    const archiveName = `${skillName}_${timestamp}.tar.gz`;
    const archivePath = path.join(backupDir, archiveName);
    const output = createWriteStream(archivePath);
    const archive = spawnSync('tar', ['czf', '-', '-C', skillPath, '.'], { stdio: ['pipe', 'pipe', 'pipe'] });

    if (archive.error) {
      logFunc(`Backup failed for ${skillName}: ${archive.error.message}`, 'ERROR');
      return;
    }

    try {
      await pipeline(archive.stdout, output);
      logFunc(`Backup created for ${skillName} at ${archivePath}`);
    } catch (err) {
      logFunc(`Backup pipeline failed for ${skillName}: ${err.message}`, 'ERROR');
    }
  }

  /**
   * Erzeugt ein Dictionary von Datei-Hashes für einen Skill-Ordner.
   */
  function getHashes(skillDir) {
    const hashes = {};
    const walk = (dir) => {
      const files = fs.readdirSync(dir);
      files.forEach(file => {
        const filePath = path.join(dir, file);
        const relativePath = path.relative(skillDir, filePath);
        if (filePath.includes('.git')) return;
        if (fs.statSync(filePath).isDirectory()) {
          walk(filePath);
        } else {
          hashes[relativePath.replace(/\\/g, '/')] = getFileHash(filePath);
        }
      });
    };
    walk(skillDir);
    return hashes;
  }

  /**
   * Bidirektionale Synchronisation eines Skills
   */
  async function syncSkillBidirectional(skillName, dryRun = false) {
    const clawhubPath = path.join(CLAWHUB_DIR, skillName);
    const gitPath = path.join(GIT_DIR, skillName);

    // Fall 1: Nur in ClawHub → zu Git
    if (fs.existsSync(clawhubPath) && !fs.existsSync(gitPath)) {
      logFunc(`NEW in ClawHub: ${skillName} → syncing to Git`);
      if (!dryRun) {
        await backupSkillDir(clawhubPath, `${skillName}_clawhub`);
      }
      if (await syncToGit(skillName, { dry_run: dryRun })) {
        if (!dryRun) {
          initGitRepo(gitPath, skillName);
        }
        return 'synced_to_git';
      }

    // Fall 2: Nur in Git → zu ClawHub
    } else if (fs.existsSync(gitPath) && !fs.existsSync(clawhubPath)) {
      logFunc(`NEW in Git: ${skillName} → syncing to ClawHub`);
      if (!dryRun) {
        await backupSkillDir(gitPath, `${skillName}_git`);
      }
      if (await syncToClawhub(skillName, { dry_run: dryRun })) {
        return 'synced_to_clawhub';
      }

    // Fall 3: In beiden vorhanden → Vergleiche Timestamps
    } else if (fs.existsSync(clawhubPath) && fs.existsSync(gitPath)) {
      if (!validateSkill(clawhubPath)) {
        logFunc(`Validation failed for ClawHub skill: ${skillName}`, 'ERROR');
        return 'error';
      }
      if (!validateSkill(gitPath)) {
        logFunc(`Validation failed for Git skill: ${skillName}`, 'ERROR');
        return 'error';
      }

      const clawhubHashes = getHashes(clawhubPath);
      const gitHashes = getHashes(gitPath);

      if (JSON.stringify(clawhubHashes) !== JSON.stringify(gitHashes)) {
        logFunc(`Content difference detected for: ${skillName}`);

        const clawhubMtime = fs.statSync(clawhubPath).mtime.getTime();
        const gitMtime = fs.statSync(gitPath).mtime.getTime();
        const direction = clawhubMtime >= gitMtime ? 'to-git' : 'to-clawhub';
        logFunc(`UPDATE: ${skillName} → syncing ${direction}`);

        if (!dryRun) {
          await backupSkillDir(clawhubPath, `${skillName}_clawhub`);
          await backupSkillDir(gitPath, `${skillName}_git`);
        }

        const sync = direction === 'to-git' ? syncToGit : syncToClawhub;
        if (await sync(skillName, { dry_run: dryRun })) {
          if (!dryRun && direction === 'to-git') {
            process.chdir(gitPath);
            execSync('git add .', { stdio: 'pipe' });
            const now = new Date().toISOString().replace('T', ' ').split('.')[0];
            execSync(`git commit -m "Sync from ClawHub content diff: ${now}"`, { stdio: 'pipe' });
          }
          return direction === 'to-git' ? 'updated_git' : 'updated_clawhub';
        } else {
          logFunc(`Failed to sync ${skillName} to Git after content diff`, 'ERROR');
          return 'error';
        }
      } else {
        logFunc(`Content is identical for: ${skillName}`);
        return 'no_change';
      }
    }

    return 'no_change';
  }

  /**
   * Hauptfunktion des Sync-Agents
   */
  async function main() {
    const args = process.argv.slice(2);
    const dryRun = args.includes('--dry-run');
    logFunc('=== ClawHub ↔ Git Sync Agent gestartet ===');

    const state = loadState();
    const allSkills = getAllSkills();
    logFunc(`Gefundene Skills: ${allSkills.length}`);

    const results = {
      synced_to_git: [],
      synced_to_clawhub: [],
      updated_git: [],
      updated_clawhub: [],
      no_change: [],
      errors: []
    };

    for (const skill of allSkills.sort()) {
      try {
        const result = await syncSkillBidirectional(skill, dryRun);
        results[result].push(skill);
      } catch (e) {
        logFunc(`ERROR syncing ${skill}: ${e.message}`, 'ERROR');
        results.errors.push(skill);
      }
    }

    // Zusammenfassung
    logFunc('\n=== SYNC ZUSAMMENFASSUNG ===');
    logFunc(`Neu in Git: ${results.synced_to_git.length} - ${JSON.stringify(results.synced_to_git)}`);
    logFunc(`Neu in ClawHub: ${results.synced_to_clawhub.length} - ${JSON.stringify(results.synced_to_clawhub)}`);
    logFunc(`Git aktualisiert: ${results.updated_git.length} - ${JSON.stringify(results.updated_git)}`);
    logFunc(`ClawHub aktualisiert: ${results.updated_clawhub.length} - ${JSON.stringify(results.updated_clawhub)}`);
    logFunc(`Keine Änderung: ${results.no_change.length}`);
    logFunc(`Fehler: ${results.errors.length} - ${JSON.stringify(results.errors)}`);

    if (!dryRun) {
      if (!state.sync_history) state.sync_history = [];
      state.sync_history.push({
        timestamp: new Date().toISOString(),
        results: results
      });
      // Nur letzte 100 Einträge behalten
      state.sync_history = state.sync_history.slice(-100);
      saveState(state);
    }

    logFunc('=== Sync Agent beendet ===\n');
  }

  main();
}).catch(err => {
  console.error('Fehler beim Import der Sync-Funktionen:', err);
});
