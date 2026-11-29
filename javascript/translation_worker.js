#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "f669eaa7e5f84e57484d22d3f12661bb38c0fec13c178710f41539deac3dba94", "source_sha256": "50bb3fe2acd882b26beec86755b206d48c75bbe3836b8334e23872916c063ab9", "target_language": "javascript"}
// translation_worker.py — portiert nach javascript
// Quelle: python, workspace@local:plugins/abstractions-transport/translation_worker.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

/**
 * Experimental JSON/stdin translation worker; not the historical runner.
 *
 * The launcher must execute this process on the authorized node. --node is an
 * operator configuration check, not cryptographic proof of execution location.
 */

const fs = require('fs');
const path = require('path');
const https = require('https');
const http = require('http');
const os = require('os');
const { spawn } = require('child_process');

const { IDENTITY, INPUTS, MAX_REQUEST_BYTES, MAX_RESPONSE_BYTES } = require('./reconstructed_transport');
const { resolveModel } = require('./model_provider');

const API_URL = "https://openrouter.ai/api/v1/chat/completions";
const MODELS = [
    "qwen/qwen3-coder", "deepseek/deepseek-chat-v3.1", "z-ai/glm-4.6",
    "mistralai/codestral-2508", "qwen/qwen-2.5-coder-32b-instruct",
];
const ATTEMPTS = 3;
const MODEL_TIMEOUT = 240;

class TranslationFailure extends Error {
    /**
     * A sanitized, stable failure category; never contains provider text.
     */
    constructor(category) {
        super(category);
        this.category = category;
        this.name = 'TranslationFailure';
    }
}

function translate(job, node, apiKey, { request = httpRequest, sleep = promisifySleep } = {}) {
    if (!job || typeof job !== 'object' ||
        IDENTITY.concat(INPUTS).some(k => typeof job[k] !== 'string' || !job[k].trim())) {
        throw new TranslationFailure("worker_invalid_job");
    }
    if (job.selected_node !== node) {
        throw new TranslationFailure("worker_node_mismatch");
    }
    let hint = job.markup_hint || "";
    if (typeof hint !== 'string') {
        throw new TranslationFailure("worker_invalid_job");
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
        if (typeof settings !== 'object' || settings === null) {
            throw new TranslationFailure("worker_invalid_settings");
        }
        models = settings.models;
        attempts = settings.attempts;
        modelTimeout = settings.timeout_seconds;
        
        if (!Array.isArray(models) || !models.length || models.length > 16 ||
            models.some(model => typeof model !== 'string' || !model.trim()) ||
            !Number.isInteger(attempts) || attempts < 1 || attempts > 3 ||
            !Number.isInteger(modelTimeout) || modelTimeout < 1 || modelTimeout > MODEL_TIMEOUT) {
            throw new TranslationFailure("worker_invalid_settings");
        }
    }
    
    const failures = new Set();
    
    return new Promise((resolve, reject) => {
        let modelIndex = 0;
        
        function tryNextModel() {
            if (modelIndex >= models.length) {
                // Deterministic precedence keeps billing and credentials visible when several models fail.
                const precedence = [
                    "provider_usage_limit", "provider_billing", "provider_authentication", "provider_permission", "provider_rate_limit",
                    "provider_invalid_request", "provider_model_unavailable", "provider_server_error",
                    "provider_timeout", "provider_transport", "provider_response_too_large", "provider_invalid_json",
                    "provider_missing_fields", "provider_incomplete_finish", "provider_empty_content",
                    "provider_invalid_response", "provider_http_error"
                ];
                const reason = precedence.find(name => failures.has(name)) || "worker_failed";
                return reject(new TranslationFailure(reason));
            }
            
            const model = models[modelIndex++];
            const [url, providerModel, credential, provider] = resolveModel(model, apiKey);
            
            if ((provider === "openai" || provider === "openrouter") && !credential) {
                failures.add("provider_authentication");
                return tryNextModel();
            }
            
            let attempt = 0;
            
            function tryAttempt() {
                attempt++;
                if (attempt > attempts) {
                    return tryNextModel();
                }
                
                const payload = {
                    model: providerModel,
                    messages: [
                        { role: "system", content: job.system_prompt },
                        { role: "user", content: prompt }
                    ],
                    temperature: 0.1,
                    max_tokens: 8000
                };
                
                const headers = { "Content-Type": "application/json" };
                if (credential && (provider === "openai" || provider === "openrouter")) {
                    headers.Authorization = "Bearer " + credential;
                }
                if (provider === "openrouter") {
                    headers["HTTP-Referer"] = "https://github.com/KikiKari/Projects";
                    headers["X-Title"] = "Abstractions Manager";
                }
                
                request(url, {
                    method: 'POST',
                    headers: headers,
                    body: JSON.stringify(payload),
                    timeout: modelTimeout * 1000
                })
                .then(async (result) => {
                    if (result.length > MAX_RESPONSE_BYTES) {
                        throw new TranslationFailure("provider_response_too_large");
                    }
                    
                    let document;
                    try {
                        document = JSON.parse(result);
                    } catch (e) {
                        throw new TranslationFailure("provider_invalid_json");
                    }
                    
                    try {
                        const choice = document.choices[0];
                        const code = choice.message.content;
                        const finish = choice.finish_reason;
                        
                        if (finish !== "stop") {
                            throw new TranslationFailure("provider_incomplete_finish");
                        }
                        if (typeof code !== 'string' || !code.trim()) {
                            throw new TranslationFailure("provider_empty_content");
                        }
                        
                        const response = {};
                        IDENTITY.forEach(key => response[key] = job[key]);
                        response.status = "ok";
                        response.code = code;
                        resolve(response);
                    } catch (e) {
                        if (e instanceof TranslationFailure) {
                            throw e;
                        }
                        throw new TranslationFailure("provider_missing_fields");
                    }
                })
                .catch(async (error) => {
                    if (error instanceof TranslationFailure) {
                        failures.add(error.category);
                        if (["provider_invalid_request", "provider_authentication", "provider_billing", 
                             "provider_model_unavailable"].includes(error.category)) {
                            return tryNextModel(); // Don't retry these errors
                        }
                    } else if (error.statusCode) {
                        const status = error.statusCode;
                        const message = (error.body || "").toLowerCase();
                        if (message.includes("usage limit exceeded")) {
                            failures.add("provider_usage_limit");
                        }
                        const statusMap = {
                            400: "provider_invalid_request",
                            401: "provider_authentication",
                            402: "provider_billing",
                            403: "provider_permission",
                            404: "provider_model_unavailable",
                            429: "provider_rate_limit"
                        };
                        const reason = statusMap[status] || 
                                      (status >= 500 ? "provider_server_error" : "provider_http_error");
                        failures.add(reason);
                        if ([400, 401, 402, 404].includes(status)) {
                            return tryNextModel(); // Don't retry these errors
                        }
                    } else if (error.code === 'ECONNRESET' || error.code === 'ENOTFOUND' || 
                               error.code === 'EAI_AGAIN' || error.type === 'request-timeout') {
                        failures.add("provider_transport");
                    } else if (error.type === 'request-timeout') {
                        failures.add("provider_timeout");
                    } else {
                        failures.add("provider_invalid_response");
                    }
                    
                    // Retry with exponential backoff
                    await sleep(Math.min(2 ** attempt * 1000, 20000));
                    tryAttempt();
                });
            }
            
            tryAttempt();
        }
        
        tryNextModel();
    });
}

function httpRequest(url, options) {
    return new Promise((resolve, reject) => {
        const parsedUrl = new URL(url);
        const lib = parsedUrl.protocol === 'https:' ? https : http;
        
        const req = lib.request(url, options, (res) => {
            let data = Buffer.alloc(0);
            
            res.on('data', (chunk) => {
                data = Buffer.concat([data, chunk]);
                if (data.length > MAX_RESPONSE_BYTES + 1) {
                    res.destroy();
                    reject(new TranslationFailure("provider_response_too_large"));
                }
            });
            
            res.on('end', () => {
                resolve(data.toString('utf8'));
            });
        });
        
        req.on('error', reject);
        req.on('timeout', () => {
            req.destroy();
            reject({ type: 'request-timeout' });
        });
        
        if (options.body) {
            req.write(options.body);
        }
        
        req.end();
    });
}

function promisifySleep(ms) {
    return new Promise(resolve => setTimeout(resolve, ms));
}

function loadProviderEnvironment(filePath = null) {
    /**
     * Load missing provider settings from the existing node environment file.
     */
    if (!filePath) {
        const stateDir = process.env.OPENCLAW_STATE_DIR || path.join(os.homedir(), '.openclaw');
        filePath = path.join(stateDir, '.env');
    }
    
    const allowed = new Set([
        'OPENROUTER_API_KEY', 'OPENAI_API_KEY', 'OLLAMA_API_KEY',
        'ABSTRACTIONS_LOCAL_PROVIDER', 'ABSTRACTIONS_LOCAL_API_BASE'
    ]);
    
    try {
        const content = fs.readFileSync(filePath, 'utf8');
        const lines = content.split(/\r?\n/);
        
        lines.forEach(line => {
            line = line.trim();
            if (!line || line.startsWith('#')) return;
            
            const match = line.match(/^([^#=]+)=(.*)$/);
            if (match) {
                const key = match[1].trim();
                let value = match[2].trim();
                
                // Handle quoted values
                if ((value.startsWith('"') && value.endsWith('"')) ||
                    (value.startsWith("'") && value.endsWith("'"))) {
                    value = value.substring(1, value.length - 1);
                }
                
                if (allowed.has(key) && value && !process.env[key]) {
                    process.env[key] = value;
                }
            }
        });
    } catch (err) {
        if (err.code !== 'ENOENT') {
            console.warn(`Warning: Could not read environment file ${filePath}: ${err.message}`);
        }
    }
}

async function main() {
    const args = process.argv.slice(2);
    const nodeArgIndex = args.indexOf('--node');
    
    if (nodeArgIndex === -1 || nodeArgIndex + 1 >= args.length) {
        console.error('Error: --node argument is required');
        process.exit(1);
    }
    
    const node = args[nodeArgIndex + 1];
    
    try {
        if (node === 'node5' && process.platform === 'win32' && process.env.LOCALAPPDATA) {
            const envPath = path.join(process.env.LOCALAPPDATA, 'OpenClawNode5Abstractions', '.env');
            loadProviderEnvironment(envPath);
        } else {
            loadProviderEnvironment();
        }
        
        let rawData = Buffer.alloc(0);
        process.stdin.on('data', (chunk) => {
            rawData = Buffer.concat([rawData, chunk]);
            if (rawData.length > MAX_REQUEST_BYTES + 1) {
                process.stdin.destroy();
                throw new Error("request exceeds limit");
            }
        });
        
        process.stdin.on('end', async () => {
            if (rawData.length > MAX_REQUEST_BYTES) {
                throw new Error("request exceeds limit");
            }
            
            const job = JSON.parse(rawData.toString('utf8'));
            const apiKey = process.env.OPENROUTER_API_KEY || "";
            
            try {
                const response = await translate(job, node, apiKey);
                response.diagnostic_contract = "provider-errors-v2";
                
                const encoded = JSON.stringify(response);
                const encodedBuffer = Buffer.from(encoded, 'utf8');
                
                if (encodedBuffer.length > MAX_RESPONSE_BYTES) {
                    throw new Error("response exceeds limit");
                }
                
                process.stdout.write(encodedBuffer);
                process.stdout.write('\n');
                process.exit(0);
            } catch (error) {
                const reason = error instanceof TranslationFailure ? error.category : "worker_input_or_system";
                const errorResponse = {
                    status: "error",
                    reason: reason,
                    diagnostic_contract: "provider-errors-v2"
                };
                console.log(JSON.stringify(errorResponse));
                process.exit(1);
            }
        });
        
        process.stdin.setEncoding('binary');
        process.stdin.resume();
    } catch (error) {
        const reason = error instanceof TranslationFailure ? error.category : "worker_input_or_system";
        const errorResponse = {
            status: "error",
            reason: reason,
            diagnostic_contract: "provider-errors-v2"
        };
        console.log(JSON.stringify(errorResponse));
        process.exit(1);
    }
}

if (require.main === module) {
    main().catch(err => {
        console.error(err);
        process.exit(1);
    });
}

module.exports = { translate, TranslationFailure };
