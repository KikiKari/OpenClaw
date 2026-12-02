#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "ec7c10c6ce7464fcdd25562d23144576986ba73ae3b77495f2f305adfc2e47f8", "source_sha256": "114fbf96a97520dcaaa500856f24e0a322ef5d74f968eb5c209a1df6a3b39a06", "target_language": "javascript"}
// cluster-manage.ps1 — portiert nach javascript
// Quelle: powershell, OpenClaw@main:examples/cluster-manage.ps1
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

// OpenClaw cluster management — Node.js

const https = require('https');
const http = require('http');
const { URL } = require('url');

const args = process.argv.slice(2);
let action = 'Health';
let nodes = ['http://localhost:8080', 'http://localhost:8081'];
let timeoutSec = 5;

// Simple argument parsing
for (let i = 0; i < args.length; i++) {
  switch (args[i]) {
    case '-Action':
      action = args[++i];
      break;
    case '-Nodes':
      nodes = args[++i].split(',');
      break;
    case '-TimeoutSec':
      timeoutSec = parseInt(args[++i], 10);
      break;
  }
}

function invokeNodeRequest(uri, method = 'GET') {
  return new Promise((resolve) => {
    const url = new URL(uri);
    const lib = url.protocol === 'https:' ? https : http;
    
    const options = {
      hostname: url.hostname,
      port: url.port,
      path: url.pathname + url.search,
      method: method,
      timeout: timeoutSec * 1000
    };

    const req = lib.request(options, (res) => {
      let data = '';
      res.on('data', (chunk) => {
        data += chunk;
      });
      res.on('end', () => {
        resolve({ success: true, statusCode: res.statusCode, body: data });
      });
    });

    req.on('error', (err) => {
      resolve({ success: false, statusCode: 0, error: err.message });
    });

    req.on('timeout', () => {
      req.destroy();
      resolve({ success: false, statusCode: 0, error: 'Request timeout' });
    });

    req.end();
  });
}

async function healthCheck() {
  const results = [];
  for (const node of nodes) {
    const r = await invokeNodeRequest(`${node}/health`);
    results.push({
      node: node,
      status: r.success ? 'OK' : 'FAIL',
      code: r.statusCode
    });
  }

  // Print table-like output
  console.log('Node                 Status Code');
  console.log('----                 ------ ----');
  results.forEach(r => {
    console.log(`${r.node.padEnd(20)} ${r.status.padEnd(6)} ${r.code || ''}`);
  });

  const failed = results.filter(r => r.status === 'FAIL').length;
  if (failed > 0) {
    console.warn(`${failed} node(s) unreachable`);
    process.exit(1);
  }
}

async function restartNodes() {
  for (const node of nodes) {
    console.log(`Restarting ${node}...`);
    const r = await invokeNodeRequest(`${node}/admin/restart`, 'POST');
    console.log(r.success ? '  OK' : `  WARN: ${r.error}`);
  }
}

async function statusCheck() {
  for (const node of nodes) {
    const r = await invokeNodeRequest(`${node}/status`);
    console.log(`${node}: ${r.success ? r.body : r.error}`);
  }
}

// Main execution
(async () => {
  switch (action) {
    case 'Health':
      await healthCheck();
      break;
    case 'Restart':
      await restartNodes();
      break;
    case 'Status':
      await statusCheck();
      break;
    default:
      console.log('Invalid action. Use Health, Restart, or Status.');
      process.exit(1);
  }
})();
