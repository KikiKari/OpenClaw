#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "82254c35c2d05d168faa05486eac55539389f0aa9bfbed038d602f094425c88e", "source_sha256": "51f5b34ff6f398ed9eaabc321590a420a098ce02aa3fd8372b46d7bad8523c19", "target_language": "javascript"}
// check-nodes.ps1 — portiert nach javascript
// Quelle: powershell, OpenClaw@main:examples/check-nodes.ps1
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

const https = require('https');
const http = require('http');
const { URL } = require('url');

async function checkNode(node, timeoutSeconds) {
    return new Promise((resolve) => {
        const url = new URL(`${node}/health`);
        const client = url.protocol === 'https:' ? https : http;
        
        const req = client.get(url, {
            timeout: timeoutSeconds * 1000
        }, (res) => {
            let data = '';
            res.on('data', chunk => data += chunk);
            res.on('end', () => {
                resolve({ status: res.statusCode, success: true });
            });
        });

        req.on('error', (err) => {
            resolve({ error: err.message, success: false });
        });

        req.on('timeout', () => {
            req.destroy();
            resolve({ error: 'Request timeout', success: false });
        });
    });
}

async function main() {
    const nodes = process.argv.slice(2).length > 0 ? 
        process.argv.slice(2) : 
        ["http://localhost:8080", "http://localhost:8081"];
    
    const timeoutSeconds = 5;

    for (const node of nodes) {
        try {
            const result = await checkNode(node, timeoutSeconds);
            if (result.success) {
                console.log(`\x1b[32mOK   ${node} -> ${result.status}\x1b[0m`);
            } else {
                console.log(`\x1b[31mFAIL ${node} -> ${result.error}\x1b[0m`);
            }
        } catch (err) {
            console.log(`\x1b[31mFAIL ${node} -> ${err.message}\x1b[0m`);
        }
    }
}

main();
