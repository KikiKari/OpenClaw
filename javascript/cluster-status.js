#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "78d411f4802d29adf517e933341cb0b423b13dfdf938257862cb131f72b0b8e5", "source_sha256": "4014e0481a6bcdf0b187f24f14803d9cc8965cd80dd501cbf5b9be069c10712a", "target_language": "javascript"}
// cluster-status.rb — portiert nach javascript
// Quelle: ruby, OpenClaw@main:examples/cluster-status.rb
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

const http = require('http');
const https = require('https');
const url = require('url');

const NODES = (process.env.OPENCLAW_NODES || 'localhost:8080,localhost:8081').split(',');

function checkNode(host, port) {
  return new Promise((resolve) => {
    const options = {
      hostname: host,
      port: parseInt(port),
      path: '/health',
      method: 'GET',
      timeout: 3000
    };

    const req = http.request(options, (res) => {
      resolve({
        node: `${host}:${port}`,
        status: res.statusCode,
        ok: res.statusCode === 200
      });
    });

    req.on('error', (e) => {
      resolve({
        node: `${host}:${port}`,
        status: 0,
        ok: false,
        error: e.message
      });
    });

    req.on('timeout', () => {
      req.destroy();
      resolve({
        node: `${host}:${port}`,
        status: 0,
        ok: false,
        error: 'Timeout'
      });
    });

    req.end();
  });
}

async function main() {
  const promises = NODES.map(n => {
    const [host, port = '8080'] = n.split(':');
    return checkNode(host, port);
  });

  const results = await Promise.all(promises);
  
  results.forEach(r => {
    console.log(`${r.ok ? '✓' : '✗'} ${r.node} — ${r.status}`);
  });
}

main();
