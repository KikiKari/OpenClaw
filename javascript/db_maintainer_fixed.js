#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "45a511e9bc169f4e9fa440ac86e9ddf33b281d1e076478ff910f37e1a82d448e", "source_sha256": "099880ca3659e8eed309414d8fe92794760659c816c830a403caac4d126b7766", "target_language": "javascript"}
// db_maintainer_fixed.py — portiert nach javascript
// Quelle: python, OpenClaw@gateway2:tmp/db_maintainer_fixed.py
// Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

/**
 * Database Maintainer Sub-Agent
 * Automated database maintenance with 30min checks, hourly backups (3 days retention),
 * band tree command execution for important/openclaw-tree.txt
 */

const fs = require('fs');
const path = require('path');
const { execSync, exec } = require('child_process');
const crypto = require('crypto');

const WORKSPACE = path.resolve("/workspace");
const DB_DIR = path.join(WORKSPACE, "db");
const BACKUP_DIR = path.join(DB_DIR, "backups");
const LOG_DIR = path.join(WORKSPACE, "logs", "db-maintainer");
const IMPORTANT_DIR = path.join(WORKSPACE, "important");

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
        this.stateFile = path.join(DB_DIR, "maintainer_state.json");
        this.retentionDays = 3; // 3 Tage Backup-Aufbewahrung
    }

    loadState() {
        if (fs.existsSync(this.stateFile)) {
            try {
                return JSON.parse(fs.readFileSync(this.stateFile, 'utf8'));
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
        try {
            fs.writeFileSync(this.stateFile, JSON.stringify(state, null, 2));
        } catch (e) {
            this.logger.error(`Fehler beim Speichern des State-Files: ${e.message}`);
        }
    }

    getFileHash(filepath) {
        try {
            if (!fs.existsSync(filepath)) return null;
            const content = fs.readFileSync(filepath);
            return crypto.createHash('md5').update(content).digest('hex');
        } catch (e) {
            return null;
        }
    }

    runTreeCommand() {
        return new Promise((resolve) => {
            const cmd = `tree -a -L 6 "${WORKSPACE}"`;
            exec(cmd, { timeout: 60000 }, (error, stdout, stderr) => {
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
            if (!fs.existsSync(IMPORTANT_DIR)) {
                fs.mkdirSync(IMPORTANT_DIR, { recursive: true });
            }
            fs.writeFileSync(treeFile, header + treeOutput);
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

        for (const pattern of patterns) {
            const globPath = path.join(WORKSPACE, pattern);
            // Node.js native glob support ab v20
            const files = globSync(globPath, { nodir: true, cwd: WORKSPACE });

            for (const relativePath of files) {
                const fullPath = path.join(WORKSPACE, relativePath);
                if (fs.existsSync(fullPath) && !fs.lstatSync(fullPath).isSymbolicLink()) {
                    if (!relativePath.includes('db/backups') && !relativePath.includes('node_modules')) {
                        docs.push({
                            path: relativePath,
                            hash: this.getFileHash(fullPath),
                            mtime: fs.statSync(fullPath).mtimeMs
                        });
                    }
                }
            }
        }

        return docs;
    }

    checkForChanges() {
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

        // Prüfe auf gelöschte Dateien
        for (const oldPath in state.file_hashes) {
            if (!(oldPath in currentHashes)) {
                changes.push(`DELETED: ${oldPath}`);
            }
        }

        return [changes, currentHashes];
    }

    updateDatabases() {
        return new Promise((resolve) => {
            const scriptPath = path.join(WORKSPACE, 'scripts', 'update_docs_db.py');
            if (!fs.existsSync(scriptPath)) {
                this.logger.error(`update_docs_db.py nicht gefunden: ${scriptPath}`);
                resolve(false);
                return;
            }

            const cmd = `python3 "${scriptPath}"`;
            exec(cmd, { timeout: 60000 }, (error, stdout, stderr) => {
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

    updateTreeDbV2() {
        return new Promise((resolve) => {
            const scriptPath = path.join(WORKSPACE, 'scripts', 'tree_indexer_v2.py');
            if (!fs.existsSync(scriptPath)) {
                this.logger.error(`tree_indexer_v2.py nicht gefunden: ${scriptPath}`);
                resolve(false);
                return;
            }

            const cmd = `python3 "${scriptPath}"`;
            exec(cmd, { timeout: 120000 }, (error, stdout, stderr) => {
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

    createBackup() {
        const timestamp = new Date().toISOString().replace(/[:.]/g, '-').substring(0, 19).replace('T', '_');
        const createdBackups = [];

        for (const dbName of ['docs.db', 'tree.db']) {
            const source = path.join(DB_DIR, dbName);
            if (fs.existsSync(source)) {
                const backupName = `${timestamp}_${dbName}.bak`;
                const backupPath = path.join(BACKUP_DIR, backupName);
                fs.copyFileSync(source, backupPath);
                this.logger.info(`Backup erstellt: ${backupName}`);
                createdBackups.push(backupName);
            }
        }

        return timestamp;
    }

    cleanupOldBackups() {
        const cutoff = new Date();
        cutoff.setDate(cutoff.getDate() - this.retentionDays);
        let deleted = 0;

        for (const dbName of ['docs.db', 'tree.db']) {
            const backupFiles = fs.readdirSync(BACKUP_DIR)
                .filter(file => file.endsWith(`_${dbName}.bak`));

            for (const backup of backupFiles) {
                try {
                    const parts = backup.split('_');
                    const dateStr = parts[0];
                    const timeStr = parts[1];
                    const backupTime = new Date(`${dateStr}T${timeStr.replace('-', ':')}`);

                    if (backupTime < cutoff) {
                        fs.unlinkSync(path.join(BACKUP_DIR, backup));
                        deleted++;
                        this.logger.info(`Altes Backup gelöscht: ${backup}`);
                    }
                } catch (e) {
                    this.logger.warn(`Konnte Backup-Datum nicht parsen: ${backup}`);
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
        const [changes, currentHashes] = this.checkForChanges();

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
            const timestamp = this.createBackup();
            state.last_backup = new Date().toISOString();

            // 6. Alte Backups aufräumen (3 Tage Retention)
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

// Glob-Support für Node.js < 20 (optional, aber hier für Kompatibilität)
function globSync(pattern, options = {}) {
    const { glob } = require('glob');
    return glob(pattern, options);
}

async function main() {
    const maintainer = new DatabaseMaintainer();

    try {
        await maintainer.runCycle();
    } catch (e) {
        console.error(`CRITICAL ERROR: ${e.message}`);
        process.exit(1);
    }
}

main();
