#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "8768de7ec81181eeb71a2fd6db20191c7b8cbf05aad57086620feae8fffa38d3", "source_sha256": "aa67f29c7f3ab14acadb3b50dfdc01a3cba1e787603c25ae49b36deaae886831", "target_language": "javascript"}
// redmi-node-pair.sh — portiert nach javascript
// Quelle: shell, Manager: redmi-node-pair.sh
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

process.env.OPENCLAW_GATEWAY_TOKEN = 'ea2d5990baf1cdb7e54c4d7c15fd2a1846ff98c9b741c1e5';

const { exec } = require('child_process');

exec(
  'openclaw',
  [
    'node',
    'run',
    '--host', '100.64.80.9',
    '--port', '18790',
    '--display-name', 'redmi-note-11s',
    '--auth-from-env',
  ],
  (error, stdout, stderr) => {
    if (error) {
      console.error(`exec error: ${error.message}`);
      return;
    }
    if (stderr) {
      process.stderr.write(stderr);
    }
    if (stdout) {
      process.stdout.write(stdout);
    }
  },
);
