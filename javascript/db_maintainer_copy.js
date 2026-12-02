#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "5ebdefe158bfa17e181e706227393b1c43722496b68c6727396f1fff8438b13d", "source_sha256": "0e331fcce8e53114bd811a13976aac289aa7bb7dfc0cd5e0656ade58fb6555c7", "target_language": "javascript"}
// db_maintainer_copy.py — portiert nach javascript
// Quelle: python, OpenClaw@gateway2:db_maintainer_copy.py
// Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

/**
 * Database Maintainer Sub-Agent
 * Automated database maintenance with 30min checks, hourly backups (3 days retention),
 * band tree command execution for important/openclaw-tree.txt
 */

const fs = require('fs');
const path = require('path');
const { execFile } = require('child_process');
const { promisify } = require('util');
const crypto = require('crypto');

const pStat = promisify(fs.stat);
const pReadFile = promisify(fs.readFile);
const pWriteFile = promisify(fs.writeFile);
const pUnlink = promisify(fs.unlink);
const pCopyFile = promisify(fs.copyFile);

const WORKSPACE = path.resolve('.');
const DB_DIR = path.join(WORKSPACE, 'db');
const BACKUP_DIR = path.join(DB_DIR, 'backups');
const LOG_DIR = path.join(WORKSPACE, 'logs', 'db-maintainer');
const IMPORTANT_DIR = path.join(WORKSPACE, 'important');

// Verzeichnisse erstellen
[BACKUP_DIR, LOG_DIR].forEach(dir => {
    if (!fs.existsSync(dir)) {
        fs.mkdirSync(dir, { recursive: true });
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

    async loadState() {
        if (fs.existsSync(this.stateFile)) {
            const content = await pReadFile(this.stateFile, 'utf8');
            return JSON.parse(content);
        }
        return {
            last_check: null,
            last_backup: null,
            last_tree_update: null,
            file_hashes: {}
        };
    }

    async saveState(state) {
        await pWriteFile(this.stateFile, JSON.stringify(state, null, 2));
    }

    getFileSync(filepath) {
        try {
            const content = fs.readFileSync(filepath);
            return crypto.createHash('md5').update(content).digest('hex');
        } catch {
            return null;
        }
    }

    async runTreeCommand() {
        return new Promise((resolve) => {
            execFile('tree', ['-a', '-L', '6', WORKSPACE], {
                timeout: 60000,
                maxBuffer: 1024 * 1024 * 10
            }, (error, stdout, stderr) => {
                if (error) {
                    this.logger.error(`tree command fehlgeschlagen: ${stderr}`);
                    resolve(null);
                } else {
                    this.logger.info("tree -a -L 6 erfolgreich ausgeführt");
                    resolve(stdout);
                }
            });
        });
    }

    async updateTreeFile(treeOutput) {
        if (!treeOutput) return false;

        const treeFile = path.join(IMPORTANT_DIR, "openclaw-tree.txt");
        const header = `# OpenClaw Workspace Tree
# Generiert: ${new Date().toISOString()}
# Befehl: tree -a -L 6 ${WORKSPACE}
# Diese Datei wird automatisch von db-maintainer aktualisiert

`;

        try {
            await pWriteFile(treeFile, header + treeOutput);
            this.logger.info(`openclaw-tree.txt aktualisiert: ${treeFile}`);
            return true;
        } catch (e) {
            this.logger.error(`Fehler beim Schreiben von openclaw-tree.txt: ${e.message}`);
            return false;
        }
    }

    async scanDocumentations() {
        const docs = [];
        const patterns = ['*.md', '**/*.md'];

        // Glob-Muster simulieren mit rekursivem Scan
        const scanDir = async (dir, pattern) => {
            const files = fs.readdirSync(dir);
            for (const file of files) {
                const fullPath = path.join(dir, file);
                const relativePath = path.relative(WORKSPACE, fullPath);
                const stat = await pStat(fullPath);

                if (stat.isDirectory()) {
                    if (file !== 'node_modules' && !relativePath.includes('db/backups')) {
                        await scanDir(fullPath, pattern);
                    }
                } else if (stat.isFile() && !stat.isSymbolicLink()) {
                    if (pattern === '*.md' && file.endsWith('.md') && dir === WORKSPACE) {
                        if (!relativePath.includes('db/backups') && !relativePath.includes('node_modules')) {
                            docs.push({
                                path: relativePath,
                                hash: this.getFileSync(fullPath),
                                mtime: stat.mtimeMs
                            });
                        }
                    } else if (pattern === '**/*.md' && file.endsWith('.md')) {
                        if (!relativePath.includes('db/backups') && !relativePath.includes('node_modules')) {
                            docs.push({
                                path: relativePath,
                                hash: this.getFileSync(fullPath),
                                mtime: stat.mtimeMs
                            });
                        }
                    }
                }
            }
        };

        for (const pattern of patterns) {
            await scanDir(WORKSPACE, pattern);
        }

        return docs;
    }

    async checkForChanges() {
        const state = await this.loadState();
        const currentDocs = await this.scanDocumentations();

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

        // Prüfe auf gelöschte Dateien
        for (const oldPath in state.file_hashes) {
            if (!(oldPath in currentHashes)) {
                changes.push(`DELETED: ${oldPath}`);
            }
        }

        return [changes, currentHashes];
    }

    async updateDatabases() {
        return new Promise((resolve) => {
            execFile('python3', [path.join(WORKSPACE, 'scripts', 'update_docs_db.py')], {
                timeout: 60000,
                maxBuffer: 1024 * 1024 * 10
            }, (error, stdout, stderr) => {
                if (error) {
                    this.logger.error(`DB-Update fehlgeschlagen: ${stderr}`);
                    resolve(false);
                } else {
                    this.logger.info("docs.db aktualisiert");
                    resolve(true);
                }
            });
        });
    }

    async updateTreeDbV2() {
        return new Promise((resolve) => {
            execFile('python3', [path.join(WORKSPACE, 'scripts', 'tree_indexer_v2.py')], {
                timeout: 120000,
                maxBuffer: 1024 * 1024 * 10
            }, (error, stdout, stderr) => {
                if (error) {
                    this.logger.error(`Tree-DB v2 fehlgeschlagen: ${stderr}`);
                    resolve(false);
                } else {
                    this.logger.info("tree.db v2 aktualisiert");
                    resolve(true);
                }
            });
        });
    }

    async createBackup() {
        const timestamp = new Date().toISOString().replace(/[:.]/g, '-').substring(0, 19);
        const timestampSafe = timestamp.replace('T', '_');

        for (const dbName of ['docs.db', 'tree.db']) {
            const source = path.join(DB_DIR, dbName);
            if (fs.existsSync(source)) {
                const backupName = `${timestampSafe}_${dbName}.bak`;
                const backupPath = path.join(BACKUP_DIR, backupName);
                await pCopyFile(source, backupPath);
                this.logger.info(`Backup erstellt: ${backupName}`);
            }
        }

        return timestamp;
    }

    async cleanupOldBackups() {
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
                    if (parts.length < 3) {
                        this.logger.warn(`Konnte Backup-Datum nicht parsen: ${path.basename(backup)}`);
                        continue;
                    }
                    const dateStr = parts[0];
                    const timeStr = parts[1];
                    const backupTime = new Date(`${dateStr}T${timeStr}`);
                    
                    if (backupTime < cutoff) {
                        await pUnlink(backup);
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

        const state = await this.loadState();

        // 1. Tree-Befehl ausführen und in openclaw-tree.txt schreiben
        this.logger.info("Führe tree -a -L 8 aus...");
        const treeOutput = await this.runTreeCommand();
        if (treeOutput) {
            await this.updateTreeFile(treeOutput);
            state.last_tree_update = new Date().toISOString();
        }

        // 2. tree.db aktualisieren (intern v2)
        this.logger.info("Aktualisiere tree.db v2...");
        await this.updateTreeDbV2();

        // 3. Änderungen prüfen
        this.logger.info("Prüfe auf Dokumentations-Änderungen...");
        const [changes, currentHashes] = await this.checkForChanges();

        if (changes.length > 0) {
            this.logger.info(`${changes.length} Änderungen gefunden:`);
            for (let i = 0; i < Math.min(10, changes.length); i++) {
                this.logger.info(`  - ${changes[i]}`);
            }
            if (changes.length > 10) {
                this.logger.info(`  ... und ${changes.length - 10} weitere`);
            }

            // 4. docs.db aktualisieren
            this.logger.info("Aktualisiere docs.db...");
            if (await this.updateDatabases()) {
                state.last_check = new Date().toISOString();
                state.file_hashes = currentHashes;
            }
        } else {
            this.logger.info("Keine Dokumentations-Änderungen gefunden");
        }

        // 5. Prüfe ob Backup fällig (stündlich)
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
            await this.createBackup();
            state.last_backup = new Date().toISOString();

            // 6. Alte Backups aufräumen (3 Tage Retention)
            this.logger.info("Räume alte Backups auf (3 Tage Retention)...");
            await this.cleanupOldBackups();
        } else {
            this.logger.info("Backup nicht nötig (letztes < 1h)");
        }

        await this.saveState(state);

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
