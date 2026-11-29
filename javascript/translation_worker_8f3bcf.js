#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "0642dc1ae11d82880acefa170c8a720d00da45bd7ac23a34b7389ccc2fa49ed2", "source_sha256": "8f3bcfeb907857210afe8682d8b39371aa2b135cef0d4ae2ff8cc04bbf3eef79", "target_language": "javascript"}
// translation_worker.py — portiert nach javascript
// Quelle: python, workspace@local:abstraction-manager/development/translation_worker.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

/**
 * Experimental JSON/stdin translation worker; not the historical runner.
 *
 * The launcher must execute this process on the authorized node. --node is an
 * operator configuration check, not cryptographic proof of execution location.
 */

const fs = require('fs');
const https = require('https');
const readline = require('readline');
const { URL } = require('url');

const IDENTITY = ["id", "source_name", "source_language", "target_description"];
const INPUTS = ["system_prompt", "source_text"];
const MAX_REQUEST_BYTES = 1024 * 1024;
const MAX_RESPONSE_BYTES = 1024 * 1024;

const API_URL = "https://openrouter.ai/api/v1/chat/completions";
const MODELS = [
    "qwen/qwen3-coder", "deepseek/deepseek-chat-v3.1", "z-ai/glm-4.6",
    "mistralai/codestral-2508", "qwen/qwen-2.5-coder-32b-instruct",
];
const ATTEMPTS = 3;
const MODEL_TIMEOUT = 240;

function translate(job, node, apiKey, { request = httpsRequest, sleep = promisifySleep } = {}) {
    if (!job || typeof job !== 'object' || 
        [...IDENTITY, ...INPUTS].some(k => typeof job[k] !== 'string' || !job[k].trim())) {
        throw new Error("invalid job");
    }
    if (job.selected_node !== node) {
        throw new Error("job does not match configured node");
    }
    if (!apiKey || typeof apiKey !== 'string' || !apiKey.trim()) {
        throw new Error("OPENROUTER_API_KEY is missing");
    }
    
    const hint = job.markup_hint || "";
    if (typeof hint !== 'string') {
        throw new Error("invalid markup hint");
    }
    
    let prompt = `Portiere die folgende Datei ${job.source_name} von ${job.source_language} nach ${job.target_description}.\n`;
    if (hint) {
        prompt += hint + "\n";
    }
    prompt += `\n----- Beginn ${job.source_name} -----\n${job.source_text}\n----- Ende ${job.source_name} -----`;
    
    let models, attempts, modelTimeout;
    const settings = job.model_settings;
    if (settings === undefined || settings === null) {
        const override = process.env.ABSTRACTIONS_MODELL;
        models = override ? [override] : MODELS;
        attempts = ATTEMPTS;
        modelTimeout = MODEL_TIMEOUT;
    } else {
        if (!settings || typeof settings !== 'object') {
            throw new Error("invalid model settings");
        }
        models = settings.models;
        attempts = settings.attempts;
        modelTimeout = settings.timeout_seconds;
        
        if (!Array.isArray(models) || !models.length || models.length > 10 ||
            models.some(model => typeof model !== 'string' || !model.trim()) ||
            !Number.isInteger(attempts) || attempts < 1 || attempts > 3 ||
            !Number.isInteger(modelTimeout) || modelTimeout < 1 || modelTimeout > MODEL_TIMEOUT) {
            throw new Error("invalid model settings");
        }
    }
    
    return tryModels(models, attempts, modelTimeout, prompt, job, apiKey, request, sleep);
}

async function tryModels(models, attempts, modelTimeout, prompt, job, apiKey, request, sleep) {
    for (const model of models) {
        for (let attempt = 1; attempt <= attempts; attempt++) {
            const payload = {
                model: model,
                messages: [
                    { role: "system", content: job.system_prompt },
                    { role: "user", content: prompt }
                ],
                temperature: 0.1,
                max_tokens: 8000
            };
            
            const options = {
                method: 'POST',
                headers: {
                    'Authorization': 'Bearer ' + apiKey.trim(),
                    'Content-Type': 'application/json',
                    'HTTP-Referer': 'https://github.com/KikiKari/Projects',
                    'X-Title': 'Abstractions Manager'
                }
            };
            
            try {
                const raw = await request(API_URL, options, payload, modelTimeout);
                if (raw.length > MAX_RESPONSE_BYTES) {
                    throw new Error("model response exceeds limit");
                }
                
                const response = JSON.parse(raw);
                const choice = response.choices[0];
                const code = choice.message.content;
                
                if (choice.finish_reason !== "stop" || typeof code !== 'string' || !code.trim()) {
                    throw new Error("model response incomplete");
                }
                
                const result = {};
                for (const key of IDENTITY) {
                    result[key] = job[key];
                }
                result.status = "ok";
                result.code = code;
                return result;
                
            } catch (error) {
                if (error.statusCode && [400, 401, 402, 404].includes(error.statusCode)) {
                    break;
                }
                // For other errors, continue to next attempt
            }
            
            await sleep(Math.min(Math.pow(2, attempt), 20) * 1000);
        }
    }
    throw new Error("no model returned a complete response");
}

function httpsRequest(url, options, payload, timeout) {
    return new Promise((resolve, reject) => {
        const postData = JSON.stringify(payload);
        const urlObj = new URL(url);
        
        const requestOptions = {
            hostname: urlObj.hostname,
            port: urlObj.port,
            path: urlObj.pathname + urlObj.search,
            method: options.method,
            headers: options.headers,
            timeout: timeout * 1000
        };
        
        const req = https.request(requestOptions, (res) => {
            let data = [];
            let totalLength = 0;
            
            res.on('data', (chunk) => {
                totalLength += chunk.length;
                if (totalLength > MAX_RESPONSE_BYTES + 1) {
                    res.destroy();
                    reject(new Error("Response too large"));
                    return;
                }
                data.push(chunk);
            });
            
            res.on('end', () => {
                const buffer = Buffer.concat(data);
                if (buffer.length > MAX_RESPONSE_BYTES) {
                    reject(new Error("model response exceeds limit"));
                } else {
                    resolve(buffer.toString());
                }
            });
        });
        
        req.on('timeout', () => {
            req.destroy();
            reject(new Error('Request timeout'));
        });
        
        req.on('error', (error) => {
            if (error.code === 'ECONNRESET') {
                error.statusCode = 500; // Treat connection reset as server error
            }
            reject(error);
        });
        
        req.write(postData);
        req.end();
    });
}

function promisifySleep(ms) {
    return new Promise(resolve => setTimeout(resolve, ms));
}

async function main() {
    const args = process.argv.slice(2);
    let node = null;
    
    for (let i = 0; i < args.length; i++) {
        if (args[i] === '--node' && i + 1 < args.length) {
            node = args[i + 1];
            break;
        }
    }
    
    if (!node) {
        console.error('Missing required argument: --node');
        process.exit(1);
    }
    
    try {
        // Read from stdin
        let rawData = [];
        let totalLength = 0;
        
        process.stdin.setEncoding('utf8');
        
        for await (const chunk of readStdin()) {
            totalLength += chunk.length;
            if (totalLength > MAX_REQUEST_BYTES + 1) {
                throw new Error("request exceeds limit");
            }
            rawData.push(chunk);
        }
        
        const rawBuffer = Buffer.concat(rawData.map(s => Buffer.from(s)));
        if (rawBuffer.length > MAX_REQUEST_BYTES) {
            throw new Error("request exceeds limit");
        }
        
        const job = JSON.parse(rawBuffer.toString());
        const response = await translate(job, node, process.env.OPENROUTER_API_KEY || "");
        const encoded = JSON.stringify(response);
        
        if (Buffer.byteLength(encoded, 'utf8') > MAX_RESPONSE_BYTES) {
            throw new Error("response exceeds limit");
        }
        
        process.stdout.write(encoded + "\n");
        process.exit(0);
        
    } catch (error) {
        console.error("translation worker failed");
        process.exit(1);
    }
}

function readStdin() {
    return new Promise((resolve, reject) => {
        const chunks = [];
        process.stdin.on('data', (chunk) => {
            chunks.push(chunk);
        });
        process.stdin.on('end', () => {
            resolve(chunks);
        });
        process.stdin.on('error', reject);
        process.stdin.resume();
    });
}

if (require.main === module) {
    main().catch(() => process.exit(1));
}

module.exports = { translate };
