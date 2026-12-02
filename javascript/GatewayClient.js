#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "7961985fcb76b53c905f04f9e65b29cad44391164983f46f295a7fb17bea18f6", "source_sha256": "e37f86bf135ec7685b3aee809685730d12a735e55676f7f30ad0e2a955dad0ef", "target_language": "javascript"}
// GatewayClient.fs — portiert nach javascript
// Quelle: fsharp, OpenClaw@main:examples/GatewayClient.fs
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

// OpenClaw Gateway Client (JavaScript)
const http = require('http');
const https = require('https');

// Create HTTP client with 5 second timeout
const createRequest = (url, callback) => {
    const parsedUrl = new URL(url);
    const options = {
        hostname: parsedUrl.hostname,
        port: parsedUrl.port,
        path: parsedUrl.pathname,
        method: 'GET',
        timeout: 5000
    };

    const protocol = parsedUrl.protocol === 'https:' ? https : http;
    
    const req = protocol.request(options, (res) => {
        callback(null, res.statusCode);
    });

    req.on('error', (err) => {
        callback(err, null);
    });

    req.on('timeout', () => {
        req.destroy();
        callback(new Error('Request timeout'), null);
    });

    req.end();
};

const checkHealth = (baseUrl) => {
    return new Promise((resolve, reject) => {
        createRequest(baseUrl + '/health', (err, statusCode) => {
            if (err) {
                reject(err);
            } else {
                resolve(statusCode);
            }
        });
    });
};

async function main() {
    const url = process.argv.length > 2 ? process.argv[2] : 'http://localhost:8080';
    
    try {
        const status = await checkHealth(url);
        console.log(`Gateway ${url} -> HTTP ${status}`);
        process.exit(0);
    } catch (error) {
        console.error(`Error checking gateway ${url}:`, error.message);
        process.exit(1);
    }
}

if (require.main === module) {
    main();
}

module.exports = { checkHealth };
