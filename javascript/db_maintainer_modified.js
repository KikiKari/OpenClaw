#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "9da4fc6ce0858751ba3e34f22b92c638e64663f94f2108cde1be064dec9b9829", "source_sha256": "28dc4d8a4fae9b52f4c819847295d39a8cb5619addbeacc425d2c9f4a32fa1c9", "target_language": "javascript"}
// db_maintainer_modified.py — portiert nach javascript
// Quelle: python, OpenClaw@gateway2:db_maintainer_modified.py
// auch in: OpenClaw@gateway2:db_maintainer_fixed.py
// auch in: OpenClaw@gateway2:skills/db-maintainer/scripts/db_maintainer.py
// Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

/**
 * Database Maintainer Sub-Agent
 * Automated database maintenance with 30min checks, hourly backups (3 days retention),
 * band tree command execution for important/openclaw-tree.txt
 */

const fs = require('fs');
const path = require('path');
const { execSync, execFileSync } = require('child_process');
const crypto = require('crypto');

const WORKSPACE = path.resolve("/home/openclaw/.openclaw/workspace");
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
                this.logger.error(`Fehler beim Laden des Status: ${e.message}`);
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
        fs.writeFileSync(this.stateFile, JSON.stringify(state, null, 2));
    }

    getFileHash(filepath) {
        try {
            const content = fs.readFileSync(filepath);
            return crypto.createHash('md5').update(content).digest('hex');
        } catch (e) {
            return null;
        }
    }

    runTreeCommand() {
        try {
            const result = execFileSync('tree', ['-a', '-L', '6', WORKSPACE], {
                encoding: 'utf8',
                timeout: 60000,
                stdio: ['ignore', 'pipe', 'pipe']
            });
            if (result) {
                this.logger.info("tree -a -L 6 erfolgreich ausgeführt");
                return result;
            } else {
                this.logger.error("tree command fehlgeschlagen (leere Ausgabe)");
                return null;
            }
        } catch (e) {
            if (e.status !== null && e.status !== 0) {
                this.logger.error(`tree command fehlgeschlagen: ${e.stderr || e.stdout || e.message}`);
            } else {
                this.logger.error(`tree command Exception: ${e.message}`);
            }
            return null;
        }
    }

    updateTreeFile(treeOutput) {
        if (!treeOutput) return false;

        const treeFile = path.join(IMPORTANT_DIR, "openclaw-tree.txt");
        const header = `# OpenClaw Workspace Tree
# Generiert: ${new Date().toISOString()}
# Befehl: tree -a -L 6 ${WORKSPACE}
# Diese Datei wird automatisch von db-maintainer aktualisiert

`;

        try {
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
        const workspacePath = path.resolve(WORKSPACE);

        // Glob-Muster für .md Dateien
        const patterns = ['*.md', '**/*.md'];

        for (const pattern of patterns) {
            const globPath = path.join(WORKSPACE, pattern);
            // Node.js 20 unterstützt keine native glob, daher manuelle Rekursion
            const files = this.glob(globPath, workspacePath);
            for (const mdFile of files) {
                if (fs.statSync(mdFile).isFile() && !fs.existsSync(mdFile + '.lnk')) {
                    const relPath = path.relative(WORKSPACE, mdFile);
                    if (!relPath.includes('db/backups') && !relPath.includes('node_modules')) {
                        docs.push({
                            path: relPath,
                            hash: this.getFileHash(mdFile),
                            mtime: fs.statSync(mdFile).mtimeMs
                        });
                    }
                }
            }
        }

        return docs;
    }

    glob(pattern, baseDir) {
        const results = [];
        const dir = path.dirname(pattern);
        const base = path.basename(pattern);

        if (!fs.existsSync(dir)) return results;

        const entries = fs.readdirSync(dir, { withFileTypes: true });
        for (const entry of entries) {
            const fullPath = path.join(dir, entry.name);
            if (entry.isDirectory() && base.startsWith('**')) {
                results.push(...this.glob(path.join(baseDir, '**', base.slice(3)), baseDir));
            } else if (entry.isFile() && this.matchGlob(base, entry.name)) {
                results.push(fullPath);
            }
        }
        return results;
    }

    matchGlob(pattern, filename) {
        if (pattern === '*') return filename.endsWith('.md');
        if (pattern.startsWith('**')) {
            const rest = pattern.slice(2);
            return filename.endsWith(rest) || filename.includes(path.sep + rest);
        }
        return filename === pattern;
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
        try {
            const updateScript = path.join(WORKSPACE, 'scripts', 'update_docs_db.py');
            const result = execFileSync('python3', [updateScript], {
                encoding: 'utf8',
                timeout: 60000,
                stdio: ['ignore', 'pipe', 'pipe']
            });
            if (result) {
                this.logger.info("docs.db aktualisiert");
                return true;
            } else {
                this.logger.error("DB-Update fehlgeschlagen (leere Ausgabe)");
                return false;
            }
        } catch (e) {
            if (e.status !== null && e.status !== 0) {
                this.logger.error(`DB-Update fehlgeschlagen: ${e.stderr || e.stdout || e.message}`);
            } else {
                this.logger.error(`DB-Update Exception: ${e.message}`);
            }
            return false;
        }
    }

    updateTreeDbV2() {
        try {
            const indexerScript = path.join(WORKSPACE, 'scripts', 'tree_indexer_v2.py');
            const result = execFileSync('python3', [indexerScript], {
                encoding: 'utf8',
                timeout: 120000,
                stdio: ['ignore', 'pipe', 'pipe']
            });
            if (result) {
                this.logger.info("tree.db v2 aktualisiert");
                return true;
            } else {
                this.logger.error("Tree-DB v2 fehlgeschlagen (leere Ausgabe)");
                return false;
            }
        } catch (e) {
            if (e.status !== null && e.status !== 0) {
                this.logger.error(`Tree-DB v2 fehlgeschlagen: ${e.stderr || e.stdout || e.message}`);
            } else {
                this.logger.error(`Tree-DB v2 Exception: ${e.message}`);
            }
            return false;
        }
    }

    createBackup() {
        const timestamp = new Date().toISOString().replace(/[:.]/g, '-').replace('T', '_').substring(0, 16);

        for (const dbName of ['docs.db', 'tree.db']) {
            const source = path.join(DB_DIR, dbName);
            if (fs.existsSync(source)) {
                const backupName = `${timestamp}_${dbName}.bak`;
                const backupPath = path.join(BACKUP_DIR, backupName);
                fs.copyFileSync(source, backupPath);
                this.logger.info(`Backup erstellt: ${backupName}`);
            }
        }

        return timestamp;
    }

    cleanupOldBackups() {
        const cutoff = Date.now() - this.retentionDays * 24 * 60 * 60 * 1000;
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
                    const backupTime = new Date(`${dateStr}T${timeStr}`).getTime();

                    if (backupTime < cutoff) {
                        fs.unlinkSync(backup);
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

    runCycle() {
        this.logger.info("=".repeat(60));
        this.logger.info("DB MAINTAINER CYCLE START");
        this.logger.info("=".repeat(60));

        const state = this.loadState();

        // 1. Tree-Befehl ausführen und in openclaw-tree.txt schreiben
        this.logger.info("Führe tree -a -L 8 aus...");
        const treeOutput = this.runTreeCommand();
        if (treeOutput) {
            this.updateTreeFile(treeOutput);
            state.last_tree_update = new Date().toISOString();
        }

        // 2. tree.db aktualisieren (intern v2)
        this.logger.info("Aktualisiere tree.db v2...");
        this.updateTreeDbV2();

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
            if (this.updateDatabases()) {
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
            const lastBackupTime = new Date(lastBackup).getTime();
            doBackup = Date.now() - lastBackupTime >= 60 * 60 * 1000;
        }

        if (doBackup) {
            this.logger.info("Erstelle stündliches Backup...");
            this.createBackup();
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

function main() {
    const maintainer = new DatabaseMaintainer();

    try {
        maintainer.runCycle();
    } catch (e) {
        maintainer.logger.error(`CRITICAL ERROR: ${e.message}`);
        process.exit(1);
    }
}

if (require.main === module) {
    main();
}
