#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "739be96e9af4c5b5e6fea24e460f1a76f5891cb36c17be419886b809b665509f", "source_sha256": "0ddf6eb5c981851b5be274e42b67906239d67dd8aa2d938e70eea7372f07c614", "target_language": "javascript"}
// cluster-ops.sh — portiert nach javascript
// Quelle: shell, OpenClaw@main:examples/cluster-ops.sh
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

// OpenClaw cluster operations — health check, restart, log tail

const http = require('http');
const https = require('https');
const { URL } = require('url');

const NODES = process.env.OPENCLAW_NODES ? process.env.OPENCLAW_NODES.split(' ') : ['localhost:8080', 'localhost:8081'];
const TIMEOUT = 5000;

function usage() {
  console.error(`Usage: ${process.argv[1]} [health|restart|logs]`);
  process.exit(1);
}

async function health() {
  let ok = 0;
  let fail = 0;
  
  for (const node of NODES) {
    try {
      await new Promise((resolve, reject) => {
        const url = new URL(`http://${node}/health`);
        const client = url.protocol === 'https:' ? https : http;
        
        const req = client.get(url, { timeout: TIMEOUT }, (res) => {
          if (res.statusCode >= 200 && res.statusCode < 300) {
            resolve();
          } else {
            reject(new Error(`HTTP ${res.statusCode}`));
          }
        });
        
        req.on('error', reject);
        req.on('timeout', () => {
          req.destroy();
          reject(new Error('Timeout'));
        });
      });
      
      console.log(`  OK    ${node}`);
      ok++;
    } catch (err) {
      console.log(`  FAIL  ${node}`);
      fail++;
    }
  }
  
  console.log(`--- ${ok} OK / ${fail} FAIL`);
  return fail === 0;
}

async function restart() {
  for (const node of NODES) {
    console.log(`Restarting ${node}...`);
    try {
      await new Promise((resolve, reject) => {
        const url = new URL(`http://${node}/admin/restart`);
        const client = url.protocol === 'https:' ? https : http;
        
        const req = client.request(url, {
          method: 'POST',
          timeout: TIMEOUT
        }, (res) => {
          if (res.statusCode >= 200 && res.statusCode < 300) {
            resolve();
          } else {
            reject(new Error(`HTTP ${res.statusCode}`));
          }
        });
        
        req.on('error', reject);
        req.on('timeout', () => {
          req.destroy();
          reject(new Error('Timeout'));
        });
        
        req.end();
      });
    } catch (err) {
      console.log(`  WARNING: ${node} did not respond`);
    }
  }
}

function logs(node = NODES[0]) {
  console.log(`Streaming logs from ${node} (Ctrl+C to stop)...`);
  
  const url = new URL(`http://${node}/logs/stream`);
  const client = url.protocol === 'https:' ? https : http;
  
  const req = client.get(url, {
    timeout: 0 // No timeout for streaming
  }, (res) => {
    res.on('data', (chunk) => {
      process.stdout.write(chunk);
    });
    
    res.on('end', () => {
      process.exit(0);
    });
  });
  
  req.on('error', (err) => {
    console.error(`Error streaming logs: ${err.message}`);
    process.exit(1);
  });
}

async function main() {
  const command = process.argv[2] || 'health';
  
  switch (command) {
    case 'health':
      const success = await health();
      process.exit(success ? 0 : 1);
      break;
    case 'restart':
      await restart();
      break;
    case 'logs':
      logs(process.argv[3]);
      break;
    default:
      usage();
  }
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
