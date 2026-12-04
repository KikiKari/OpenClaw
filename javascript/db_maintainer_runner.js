#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "9f3c40b60f1cb89afd012f87017122c07d166b864b2d86647d909898bd65abec", "source_sha256": "1d99e732c8cf55678334e740a059dc0c89a67c6ac733361e0ea1ea7b4e2de14f", "target_language": "javascript"}
// db_maintainer_runner.py — portiert nach javascript
// Quelle: python, OpenClaw@gateway2:db_maintainer_runner.py
// Erzeugt: 2026-12-04 durch ABSTRACTIONS_MANAGER.py

/**
 * Database Maintainer Sub-Agent (Sandbox Edition)
 * Geklont/modifiziert für Sandbox-Ausführung mit find-fallback.
 */

const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const { spawn } = require('child_process');
const { mkdirSync, existsSync, copyFileSync, unlinkSync, readFileSync, writeFileSync } = fs;

const WORKSPACE = path.resolve("/workspace");
const DB_DIR = path.join(WORKSPACE, "db");
const BACKUP_DIR = path.join(DB_DIR, "backups");
const LOG_DIR = path.join(WORKSPACE, "logs", "db-maintainer");
const IMPORTANT_DIR = path.join(WORKSPACE, "important");

// Verzeichnisse erstellen
[BACKUP_DIR, LOG_DIR].forEach(dir => {
    if (!existsSync(dir)) {
        mkdirSync(dir, { recursive: true });
    }
});

class Logger {
    constructor() {
        const today = new Date().toISOString().split('T')[0];
        this.logFile = path.join(LOG_DIR, `${today}.log`);
    }

    log(level, message) {
        const timestamp = new Date().toISOString().replace('T', ' ').substring(0, 19);
        const line = `[${timestamp}] [${level}] ${message}`;
        console.log(line);
        writeFileSync(this.logFile, line + '\n', { flag: 'a' });
    }

    info(msg) { this.log('INFO', msg); }
    warn(msg) { this.log('WARN', msg); }
    error(msg) { this.log('ERROR', msg); }
}

class DatabaseMaintainer {
    constructor() {
        this.logger = new Logger();
        this.stateFile = path.join(DB_DIR, "maintainer_state.json");
        this.retentionDays = 3;
    }

    loadState() {
        if (existsSync(this.stateFile)) {
            try {
                return JSON.parse(readFileSync(this.stateFile, 'utf8'));
            } catch (e) {
                this.logger.error(`Fehler beim Laden des State-Files: ${e.message}`);
            }
        }
        return {
            last_check: null,
            last_backup: null,
            last_tree_update: null,
            file_hashes: {}
        };
    }

    saveState(state) {
        writeFileSync(this.stateFile, JSON.stringify(state, null, 2));
    }

    getFileHash(filepath) {
        try {
            if (!existsSync(filepath) || fs.lstatSync(filepath).isSymbolicLink()) {
                return null;
            }
            const content = readFileSync(filepath);
            return crypto.createHash('md5').update(content).digest('hex');
        } catch (e) {
            return null;
        }
    }

    runTreeCommand() {
        return new Promise((resolve) => {
            // Versuche zuerst tree
            const treeProc = spawn('tree', ['-a', '-L', '6', WORKSPACE], {
                stdio: ['pipe', 'pipe', 'pipe'],
                timeout: 60000
            });

            let treeOutput = '';
            let treeError = '';

            treeProc.stdout.on('data', data => treeOutput += data.toString());
            treeProc.stderr.on('data', data => treeError += data.toString());

            treeProc.on('close', (code) => {
                if (code === 0) {
                    this.logger.info("tree -a -L 6 erfolgreich");
                    resolve(treeOutput);
                    return;
                }

                // Fallback: find
                this.logger.info("tree nicht verfügbar, verwende find-fallback");
                const findProc = spawn('find', [
                    WORKSPACE,
                    '-maxdepth', '6',
                    '-not', '-path', '*/node_modules/*',
                    '-not', '-path', '*/.git/*',
                    '-not', '-path', '*/db/backups/*'
                ], {
                    stdio: ['pipe', 'pipe', 'pipe'],
                    timeout: 60000
                });

                let findOutput = '';
                let findError = '';

                findProc.stdout.on('data', data => findOutput += data.toString());
                findProc.stderr.on('data', data => findError += data.toString());

                findProc.on('close', (code) => {
                    if (code === 0) {
                        const lines = [];
                        const sortedLines = findOutput.trim().split('\n').sort();
                        for (const line of sortedLines) {
                            const rel = line.replace(WORKSPACE + '/', '');
                            if (!rel) continue;
                            const depth = (rel.match(/\//g) || []).length;
                            const indent = '    '.repeat(depth);
                            const name = rel.split('/').pop();
                            const prefix = depth > 0 ? '├── ' : '';
                            lines.push(`${indent}${prefix}${name}`);
                        }
                        resolve(lines.join('\n'));
                    } else {
                        this.logger.error(`find-fallback fehlgeschlagen: ${findError}`);
                        resolve(null);
                    }
                });

                findProc.on('error', (err) => {
                    this.logger.error(`find-fallback Exception: ${err.message}`);
                    resolve(null);
                });
            });

            treeProc.on('error', (err) => {
                this.logger.error(`tree Exception: ${err.message}`);
                // Fallback direkt aufrufen
                this.logger.info("tree nicht verfügbar, verwende find-fallback");
                const findProc = spawn('find', [
                    WORKSPACE,
                    '-maxdepth', '6',
                    '-not', '-path', '*/node_modules/*',
                    '-not', '-path', '*/.git/*',
                    '-not', '-path', '*/db/backups/*'
                ], {
                    stdio: ['pipe', 'pipe', 'pipe'],
                    timeout: 60000
                });

                let findOutput = '';
                let findError = '';

                findProc.stdout.on('data', data => findOutput += data.toString());
                findProc.stderr.on('data', data => findError += data.toString());

                findProc.on('close', (code) => {
                    if (code === 0) {
                        const lines = [];
                        const sortedLines = findOutput.trim().split('\n').sort();
                        for (const line of sortedLines) {
                            const rel = line.replace(WORKSPACE + '/', '');
                            if (!rel) continue;
                            const depth = (rel.match(/\//g) || []).length;
                            const indent = '    '.repeat(depth);
                            const name = rel.split('/').pop();
                            const prefix = depth > 0 ? '├── ' : '';
                            lines.push(`${indent}${prefix}${name}`);
                        }
                        resolve(lines.join('\n'));
                    } else {
                        this.logger.error(`find-fallback fehlgeschlagen: ${findError}`);
                        resolve(null);
                    }
                });

                findProc.on('error', (err) => {
                    this.logger.error(`find-fallback Exception: ${err.message}`);
                    resolve(null);
                });
            });
        });
    }

    updateTreeFile(treeOutput) {
        if (!treeOutput) return false;
        const treeFile = path.join(IMPORTANT_DIR, "openclaw-tree.txt");
        const header = `# OpenClaw Workspace Tree
# Generiert: ${new Date().toISOString()}
# Befehl: tree -a -L 6 ${WORKSPACE} (find-fallback)
# Diese Datei wird automatisch von db-maintainer aktualisiert

`;
        try {
            writeFileSync(treeFile, header + treeOutput);
            this.logger.info(`openclaw-tree.txt aktualisiert: ${treeFile}`);
            return true;
        } catch (e) {
            this.logger.error(`Fehler beim Schreiben von openclaw-tree.txt: ${e.message}`);
            return false;
        }
    }

    scanDocumentations() {
        const docs = [];
        const patterns = ['*.md', '**/*.md'];
        const workspacePath = WORKSPACE;

        // Einfache glob-Implementierung für die benötigten Muster
        const glob = (pattern, baseDir) => {
            const results = [];
            const walk = (dir) => {
                try {
                    const entries = fs.readdirSync(dir, { withFileTypes: true });
                    for (const entry of entries) {
                        const fullPath = path.join(dir, entry.name);
                        if (entry.isDirectory()) {
                            if (!entry.name.startsWith('.')) {
                                walk(fullPath);
                            }
                        } else if (entry.isFile()) {
                            const relativePath = fullPath.replace(baseDir + '/', '');
                            if (pattern === '*.md' && entry.name.endsWith('.md') && !entry.name.includes('/')) {
                                results.push(fullPath);
                            } else if (pattern === '**/*.md' && entry.name.endsWith('.md')) {
                                results.push(fullPath);
                            }
                        }
                    }
                } catch (e) {
                    // ignore
                }
            };
            walk(baseDir);
            return results;
        };

        for (const pattern of patterns) {
            const files = glob(pattern, workspacePath);
            for (const mdFile of files) {
                const s = mdFile;
                if (s.includes('db/backups') || s.includes('node_modules') || s.includes('.openclaw/sandbox-skills')) {
                    continue;
                }
                if (fs.existsSync(mdFile) && !fs.lstatSync(mdFile).isSymbolicLink()) {
                    docs.push({
                        path: mdFile.replace(workspacePath + '/', ''),
                        hash: this.getFileHash(mdFile),
                        mtime: fs.statSync(mdFile).mtimeMs
                    });
                }
            }
        }
        return docs;
    }

    async checkForChanges() {
        const state = this.loadState();
        const currentDocs = this.scanDocumentations();
        const changes = [];
        const currentHashes = {};

        for (const doc of currentDocs) {
            const path = doc.path;
            currentHashes[path] = doc.hash;
            if (!(path in state.file_hashes)) {
                changes.push(`NEW: ${path}`);
            } else if (state.file_hashes[path] !== doc.hash) {
                changes.push(`CHANGED: ${path}`);
            }
        }

        for (const oldPath in state.file_hashes) {
            if (!(oldPath in currentHashes)) {
                changes.push(`DELETED: ${oldPath}`);
            }
        }

        return { changes, currentHashes };
    }

    updateDatabases() {
        return new Promise((resolve) => {
            const updateScript = path.join(WORKSPACE, 'scripts', 'update_docs_db.py');
            if (!existsSync(updateScript)) {
                this.logger.warn(`update_docs_db.py nicht gefunden: ${updateScript}`);
                resolve(false);
                return;
            }

            const proc = spawn('python3', [updateScript], {
                stdio: ['pipe', 'pipe', 'pipe'],
                timeout: 60000
            });

            let stdout = '';
            let stderr = '';

            proc.stdout.on('data', data => stdout += data.toString());
            proc.stderr.on('data', data => stderr += data.toString());

            proc.on('close', (code) => {
                if (code === 0) {
                    this.logger.info("docs.db aktualisiert");
                    resolve(true);
                } else {
                    this.logger.error(`DB-Update fehlgeschlagen: ${stderr}`);
                    resolve(false);
                }
            });

            proc.on('error', (err) => {
                this.logger.error(`DB-Update Exception: ${err.message}`);
                resolve(false);
            });
        });
    }

    updateTreeDbV2() {
        return new Promise((resolve) => {
            const treeScript = path.join(WORKSPACE, 'scripts', 'tree_indexer_v2.py');
            if (!existsSync(treeScript)) {
                this.logger.warn(`tree_indexer_v2.py nicht gefunden: ${treeScript}`);
                resolve(false);
                return;
            }

            const proc = spawn('python3', [treeScript], {
                stdio: ['pipe', 'pipe', 'pipe'],
                timeout: 120000
            });

            let stdout = '';
            let stderr = '';

            proc.stdout.on('data', data => stdout += data.toString());
            proc.stderr.on('data', data => stderr += data.toString());

            proc.on('close', (code) => {
                if (code === 0) {
                    this.logger.info("tree.db v2 aktualisiert");
                    resolve(true);
                } else {
                    this.logger.error(`Tree-DB v2 fehlgeschlagen: ${stderr}`);
                    resolve(false);
                }
            });

            proc.on('error', (err) => {
                this.logger.error(`Tree-DB v2 Exception: ${err.message}`);
                resolve(false);
            });
        });
    }

    createBackup() {
        const timestamp = new Date().toISOString().replace(/[:.]/g, '-').replace('T', '_').substring(0, 16);
        for (const dbName of ['docs.db', 'tree.db']) {
            const source = path.join(DB_DIR, dbName);
            if (existsSync(source)) {
                const backupName = `${timestamp}_${dbName}.bak`;
                const backupPath = path.join(BACKUP_DIR, backupName);
                copyFileSync(source, backupPath);
                this.logger.info(`Backup erstellt: ${backupName}`);
            }
        }
        return timestamp;
    }

    cleanupOldBackups() {
        const cutoff = new Date();
        cutoff.setDate(cutoff.getDate() - this.retentionDays);
        let deleted = 0;

        for (const dbName of ['docs.db', 'tree.db']) {
            const backups = fs.readdirSync(BACKUP_DIR)
                .filter(f => f.endsWith(`_${dbName}.bak`))
                .map(f => path.join(BACKUP_DIR, f));

            for (const backup of backups) {
                try {
                    const parts = path.basename(backup).split('_');
                    const dateStr = parts[0];
                    const timeStr = parts[1].replace('.bak', '');
                    const backupTime = new Date(`${dateStr}T${timeStr}`);
                    if (backupTime < cutoff) {
                        unlinkSync(backup);
                        deleted++;
                        this.logger.info(`Altes Backup gelöscht: ${path.basename(backup)}`);
                    }
                } catch (e) {
                    this.logger.warn(`Konnte Backup-Datum nicht parsen: ${path.basename(backup)}`);
                }
            }
        }

        if (deleted === 0) {
            this.logger.info("Keine alten Backups zum Löschen");
        } else {
            this.logger.info(`${deleted} alte Backups gelöscht (< 3 Tage)`);
        }
    }

    async runCycle() {
        this.logger.info("=".repeat(60));
        this.logger.info("DB MAINTAINER CYCLE START");
        this.logger.info("=".repeat(60));

        const state = this.loadState();

        // 1. Tree
        this.logger.info("Führe tree/find aus...");
        const treeOutput = await this.runTreeCommand();
        if (treeOutput) {
            this.updateTreeFile(treeOutput);
            state.last_tree_update = new Date().toISOString();
        }

        // 2. tree.db
        this.logger.info("Aktualisiere tree.db v2...");
        await this.updateTreeDbV2();

        // 3. Changes
        this.logger.info("Prüfe auf Dokumentations-Änderungen...");
        const { changes, currentHashes } = await this.checkForChanges();
        if (changes.length > 0) {
            this.logger.info(`${changes.length} Änderungen gefunden:`);
            for (let i = 0; i < Math.min(10, changes.length); i++) {
                this.logger.info(`  - ${changes[i]}`);
            }
            if (changes.length > 10) {
                this.logger.info(`  ... und ${changes.length - 10} weitere`);
            }
            this.logger.info("Aktualisiere docs.db...");
            if (await this.updateDatabases()) {
                state.last_check = new Date().toISOString();
                state.file_hashes = currentHashes;
            }
        } else {
            this.logger.info("Keine Dokumentations-Änderungen gefunden");
        }

        // 4. Backup
        const lastBackup = state.last_backup;
        let doBackup = true;
        if (lastBackup) {
            const lastBackupTime = new Date(lastBackup);
            const now = new Date();
            const diffHours = (now - lastBackupTime) / (1000 * 60 * 60);
            doBackup = diffHours >= 1;
        }

        if (doBackup) {
            this.logger.info("Erstelle stündliches Backup...");
            this.createBackup();
            state.last_backup = new Date().toISOString();
            this.logger.info("Räume alte Backups auf (3 Tage Retention)...");
            this.cleanupOldBackups();
        } else {
            this.logger.info("Backup nicht nötig (letztes < 1h)");
        }

        this.saveState(state);

        this.logger.info("=".repeat(60));
        this.logger.info("DB MAINTAINER CYCLE END");
        this.logger.info("=".repeat(60));
    }
}

async function main() {
    const maintainer = new DatabaseMaintainer();
    try {
        await maintainer.runCycle();
    } catch (e) {
        maintainer.logger.error(`CRITICAL ERROR: ${e.message}`);
        process.exit(1);
    }
}

main();
