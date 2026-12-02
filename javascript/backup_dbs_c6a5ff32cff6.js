#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "a79adf1bfa8ee74adba5eabed8e897f1b4da5adfe2b5b8fb010e0f76143f6647", "source_sha256": "2650544865ea01173e95c95ab46c2656bb0aba4302c38b2eee3c272f18ba937d", "target_language": "javascript"}
// backup_dbs.py — portiert nach javascript
// Quelle: python, OpenClaw@gateway2:tmp/backup_dbs.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

/** Backup docs.db and tree.db with timestamp into /workspace/db/backups */
const fs = require('fs');
const path = require('path');

const workspace = process.env.OPENCLAW_WORKSPACE || '/workspace';
const backupDir = path.join(workspace, 'db', 'backups');

// Ensure backupDir exists
fs.mkdirSync(backupDir, { recursive: true });

const timestamp = new Date().toISOString().slice(0, 19).replace(/:/g, '-').replace('T', '_');

for (const dbName of ['docs.db', 'tree.db']) {
    const src = path.join(workspace, dbName);
    if (fs.existsSync(src) && fs.statSync(src).isFile()) {
        const dest = path.join(backupDir, `${timestamp}_${dbName}.bak`);
        fs.copyFileSync(src, dest);
        console.log(`Backup created: ${dest}`);
    } else {
        console.log(`Source db not found: ${src}`);
    }
}
