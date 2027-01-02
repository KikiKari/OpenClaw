#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "69840d51e38a6f413633e5359c1415c11918a656553a7a012652f8bc42196a4b", "source_sha256": "9a02368feb4b40247cc2a7c2e71d047169b5d166305b73f4d3fb5b7a4b46af0e", "target_language": "javascript"}
// run_sync_agent.sh — portiert nach javascript
// Quelle: shell, Manager: run_sync_agent.sh
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

const path = require('path');

const src = '/workspace/skills/clawhub-git-sync-agent/scripts/sync_agent.py';
const sysPath = ['/workspace/scripts'];
sysPath.unshift('/workspace/scripts');

let code;
try {
    const stream = fs.openSync(src, 'r');
    code = fs.readFileSync(stream);
    fs.closeSync(stream);
    code = code.replace('/home/openclaw/.openclaw/workspace', '/workspace');
} catch (e) {
    process.exit(1);
}

const args = [src, ...process.argv.slice(2)];

eval(code, { __name__: '__main__', __file__: src }, args);
