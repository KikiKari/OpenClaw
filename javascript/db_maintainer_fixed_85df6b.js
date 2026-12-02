#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "22b7787fb0af67b9bf0502571f31fab58eb548b935d66bc947c48eface042ae1", "source_sha256": "85df6bc74a52c2dd1977cbff1fc1709e56dd7f91c0d7a8ca8ab566fe4e2759ca", "target_language": "javascript"}
// db_maintainer_fixed.py — portiert nach javascript
// Quelle: python, OpenClaw@gateway2: .openclaw/tmp/db_maintainer_fixed.py
// Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

/**
 * Database Maintainer Sub-Agent (Fixed)
 * Automated database maintenance with hourly checks, backups (3 days retention),
 * and tree command execution for important/openclaw-tree.txt.
 */

'use strict';

const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const { spawnSync } = require('child_process');

// Use OPENCLAW_WORKSPACE env variable if set, otherwise default to /workspace
const WORKSPACE = path.resolve(process.env.OPENCLAW_WORKSPACE || '/workspace');
const DB_DIR = path.join(WORKSPACE, 'db');
const BACKUP_DIR = path.join(DB_DIR, 'backups');
const LOG_DIR = path.join(WORKSPACE, 'logs', 'db-maintainer');
const IMPORTANT_DIR = path.join(WORKSPACE, 'important');

// Ensure directories exist (create if missing)
fs.mkdirSync(BACKUP_DIR, { recursive: true });
fs.mkdirSync(LOG_DIR, { recursive: true });

const MAX_BUFFER = 64 * 1024 * 1024;

function pad(value, width = 2) {
    return String(value).padStart(width, '0');
}

// Equivalent of strftime('%Y-%m-%d')
function formatDate(d) {
    return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
}

// Equivalent of strftime('%Y-%m-%d %H:%M:%S')
function formatDateTime(d) {
    return `${formatDate(d)} ${pad(d.getHours())}:${pad(d.getMinutes())}:${pad(d.getSeconds())}`;
}

// Equivalent of strftime('%Y-%m-%d_%H-%M')
function formatStamp(d) {
    return `${formatDate(d)}_${pad(d.getHours())}-${pad(d.getMinutes())}`;
}

// Equivalent of datetime.now().isoformat() (local time, no timezone suffix)
function isoLocal(d) {
    return `${formatDate(d)}T${pad(d.getHours())}:${pad(d.getMinutes())}:${pad(d.getSeconds())}.${pad(d.getMilliseconds(), 3)}`;
}

// Parse a backup timestamp of the form 'YYYY-MM-DD_HH-MM'
function parseStamp(value) {
    const m = /^(\d{4})-(\d{1,2})-(\d{1,2})_(\d{1,2})-(\d{1,2})$/.exec(value);
    if (!m) {
        throw new Error(`invalid timestamp: ${value}`);
    }
    return new Date(
        Number(m[1]),
        Number(m[2]) - 1,
        Number(m[3]),
        Number(m[4]),
        Number(m[5]),
        0,
        0
    );
}

function readDirSafe(dir) {
    try {
        return fs.readdirSync(dir, { withFileTypes: true });
    } catch (e) {
        return [];
    }
}

// Equivalent of Path.glob('*.md') on the workspace root
function globTopLevelMarkdown(root) {
    const result = [];
    for (const entry of readDirSafe(root)) {
        if (entry.name.endsWith('.md')) {
            result.push(path.join(root, entry.name));
        }
    }
    return result;
}

// Equivalent of Path.glob('**/*.md') on the workspace root
function globRecursiveMarkdown(root) {
    const result = [];
    const walk = (dir) => {
        for (const entry of readDirSafe(dir)) {
            const full = path.join(dir, entry.name);
            if (entry.isDirectory()) {
                walk(full);
            } else if (entry.name.endsWith('.md')) {
                result.push(full);
            }
        }
    };
    walk(root);
    return result;
}

class Logger {
    /** Simple logger that writes to stdout and a daily log file. */
    constructor() {
        const today = formatDate(new Date());
        this.logFile = path.join(LOG_DIR, `${today}.log`);
    }

    log(level, message) {
        const timestamp = formatDateTime(new Date());
        const line = `[${timestamp}] [${level}] ${message}`;
        console.log(line);
        fs.appendFileSync(this.logFile, line + '\n', 'utf8');
    }

    info(msg) { this.log('INFO', msg); }
    warn(msg) { this.log('WARN', msg); }
    error(msg) { this.log('ERROR', msg); }
}

class DatabaseMaintainer {
    constructor() {
        this.logger = new Logger();
        this.stateFile = path.join(DB_DIR, 'maintainer_state.json');
        this.retentionDays = 3;
    }

    loadState() {
        if (fs.existsSync(this.stateFile)) {
            return JSON.parse(fs.readFileSync(this.stateFile, 'utf8'));
        }
        return {
            last_check: null,
            last_backup: null,
            last_tree_update: null,
            file_hashes: {}
        };
    }

    saveState(state) {
        fs.writeFileSync(this.stateFile, JSON.stringify(state, null, 2), 'utf8');
    }

    getFileHash(filepath) {
        try {
            return crypto.createHash('md5').update(fs.readFileSync(filepath)).digest('hex');
        } catch (e) {
            return null;
        }
    }

    /**
     * Execute 'tree -a -L 6' on the workspace. If the 'tree' binary is missing,
     * fallback to 'find' for a similar listing.
     */
    runTreeCommand() {
        try {
            const result = spawnSync('tree', ['-a', '-L', '6', WORKSPACE], {
                encoding: 'utf8',
                timeout: 60000,
                maxBuffer: MAX_BUFFER
            });
            if (result.error) {
                if (result.error.code === 'ENOENT') {
                    this.logger.warn('tree binary not found, falling back to find');
                } else {
                    this.logger.error(`tree command exception: ${result.error.message}`);
                }
            } else if (result.status === 0) {
                this.logger.info('tree command succeeded');
                return result.stdout;
            } else {
                this.logger.warn(`tree command failed (code ${result.status}): ${(result.stderr || '').trim()}`);
            }
        } catch (e) {
            this.logger.error(`tree command exception: ${e.message}`);
        }

        // Fallback using find to list up to depth 6
        try {
            const findResult = spawnSync('find', [WORKSPACE, '-maxdepth', '6', '-print'], {
                encoding: 'utf8',
                timeout: 120000,
                maxBuffer: MAX_BUFFER
            });
            if (findResult.error) {
                throw findResult.error;
            }
            if (findResult.status === 0) {
                this.logger.info('fallback find command succeeded');
                return findResult.stdout;
            }
            this.logger.error(`fallback find failed: ${(findResult.stderr || '').trim()}`);
        } catch (e) {
            this.logger.error(`fallback find exception: ${e.message}`);
        }

        return null;
    }

    updateTreeFile(treeOutput) {
        if (!treeOutput) {
            return false;
        }
        const treeFile = path.join(IMPORTANT_DIR, 'openclaw-tree.txt');
        const header =
            `# OpenClaw Workspace Tree\n` +
            `# Generated: ${isoLocal(new Date())}\n` +
            `# Command: tree -a -L 6 ${WORKSPACE}\n` +
            `# This file is auto‑generated by db‑maintainer\n\n`;
        try {
            fs.writeFileSync(treeFile, header + treeOutput, 'utf8');
            this.logger.info(`openclaw-tree.txt updated: ${treeFile}`);
            return true;
        } catch (e) {
            this.logger.error(`Failed to write openclaw-tree.txt: ${e.message}`);
            return false;
        }
    }

    scanDocumentations() {
        const docs = [];
        const candidates = [
            ...globTopLevelMarkdown(WORKSPACE),
            ...globRecursiveMarkdown(WORKSPACE)
        ];
        for (const mdFile of candidates) {
            let linkStat;
            try {
                linkStat = fs.lstatSync(mdFile);
            } catch (e) {
                continue;
            }
            if (linkStat.isSymbolicLink()) {
                continue;
            }
            let stat;
            try {
                stat = fs.statSync(mdFile);
            } catch (e) {
                continue;
            }
            if (!stat.isFile()) {
                continue;
            }
            const asString = String(mdFile);
            if (asString.includes('db/backups') || asString.includes('node_modules')) {
                continue;
            }
            docs.push({
                path: path.relative(WORKSPACE, mdFile),
                hash: this.getFileHash(mdFile),
                mtime: stat.mtimeMs / 1000
            });
        }
        return docs;
    }

    checkForChanges() {
        const state = this.loadState();
        const currentDocs = this.scanDocumentations();
        const changes = [];
        const currentHashes = {};
        const stateHashes = state.file_hashes || {};

        for (const doc of currentDocs) {
            const docPath = doc.path;
            currentHashes[docPath] = doc.hash;
            if (!Object.prototype.hasOwnProperty.call(stateHashes, docPath)) {
                changes.push(`NEW: ${docPath}`);
            } else if (stateHashes[docPath] !== doc.hash) {
                changes.push(`CHANGED: ${docPath}`);
            }
        }

        for (const oldPath of Object.keys(stateHashes)) {
            if (!Object.prototype.hasOwnProperty.call(currentHashes, oldPath)) {
                changes.push(`DELETED: ${oldPath}`);
            }
        }

        return [changes, currentHashes];
    }

    updateDatabases() {
        // Run the scripts that refresh docs.db and tree.db
        const scripts = [
            path.join(WORKSPACE, 'scripts', 'update_docs_db.py'),
            path.join(WORKSPACE, 'scripts', 'tree_indexer_v2.py')
        ];
        for (const script of scripts) {
            const scriptName = path.basename(script);
            try {
                const result = spawnSync('python3', [script], {
                    encoding: 'utf8',
                    timeout: 120000,
                    maxBuffer: MAX_BUFFER
                });
                if (result.error) {
                    throw result.error;
                }
                if (result.status === 0) {
                    this.logger.info(`${scriptName} succeeded`);
                } else {
                    this.logger.error(`${scriptName} failed: ${(result.stderr || '').trim()}`);
                    return false;
                }
            } catch (e) {
                this.logger.error(`Exception running ${scriptName}: ${e.message}`);
                return false;
            }
        }
        return true;
    }

    createBackup() {
        const timestamp = formatStamp(new Date());
        for (const dbName of ['docs.db', 'tree.db']) {
            const source = path.join(DB_DIR, dbName);
            if (fs.existsSync(source)) {
                const backupName = `${timestamp}_${dbName}.bak`;
                const backupPath = path.join(BACKUP_DIR, backupName);
                fs.copyFileSync(source, backupPath);
                this.logger.info(`Backup created: ${backupName}`);
            }
        }
        return timestamp;
    }

    cleanupOldBackups() {
        const cutoff = new Date(Date.now() - this.retentionDays * 24 * 60 * 60 * 1000);
        let deleted = 0;

        for (const dbName of ['docs.db', 'tree.db']) {
            const suffix = `_${dbName}.bak`;
            let entries;
            try {
                entries = fs.readdirSync(BACKUP_DIR);
            } catch (e) {
                entries = [];
            }
            for (const name of entries) {
                if (!name.endsWith(suffix)) {
                    continue;
                }
                try {
                    const parts = name.split('_');
                    const datePart = parts[0];
                    const timePart = parts[1];
                    const backupTime = parseStamp(`${datePart}_${timePart}`);
                    if (backupTime < cutoff) {
                        fs.unlinkSync(path.join(BACKUP_DIR, name));
                        deleted += 1;
                        this.logger.info(`Deleted old backup: ${name}`);
                    }
                } catch (e) {
                    this.logger.warn(`Could not parse backup date: ${name}`);
                }
            }
        }

        if (deleted === 0) {
            this.logger.info('No old backups to delete');
        } else {
            this.logger.info(`Deleted ${deleted} old backups (> ${this.retentionDays} days)`);
        }
    }

    runCycle() {
        this.logger.info('='.repeat(60));
        this.logger.info('DB Maintenance cycle start');
        this.logger.info('='.repeat(60));

        const state = this.loadState();

        // Tree command and update file
        this.logger.info('Running tree command (depth 6)...');
        const treeOutput = this.runTreeCommand();
        if (treeOutput) {
            this.updateTreeFile(treeOutput);
            state.last_tree_update = isoLocal(new Date());
        }

        // DB updates
        this.logger.info('Updating docs.db and tree.db...');
        if (this.updateDatabases()) {
            this.logger.info('Databases updated');
        }

        // Check for docs changes and maybe trigger DB update (already done above)
        const [changes, currentHashes] = this.checkForChanges();
        if (changes.length > 0) {
            this.logger.info(`Found ${changes.length} docs changes`);
            for (const c of changes.slice(0, 10)) {
                this.logger.info(`  ${c}`);
            }
        } else {
            this.logger.info('No docs changes detected');
        }

        state.file_hashes = currentHashes;
        state.last_check = isoLocal(new Date());

        // Backups
        this.logger.info('Creating database backups...');
        this.createBackup();
        state.last_backup = isoLocal(new Date());

        this.cleanupOldBackups();

        this.saveState(state);

        this.logger.info('DB Maintenance cycle complete');
    }
}

if (require.main === module) {
    const maintainer = new DatabaseMaintainer();
    maintainer.runCycle();
}

module.exports = { DatabaseMaintainer, Logger };
