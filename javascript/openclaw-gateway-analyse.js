#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "87f8540c0a46bcaf0f26727a403c73cf6d29e386ca2f25b04ad039c7d3ac94cc", "source_sha256": "a4d351e4c3dad9a919cecf089b6b2af2edbda15d418fad836696f0ce9c8250d3", "target_language": "javascript"}
// openclaw-gateway-analyse.py — portiert nach javascript
// Quelle: python, Manager: openclaw-gateway-analyse.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

import * as fs from 'fs';
import * as path from 'path';
import { fileURLToPath } from 'url';
import { dirname, join } from 'path';

const __filename = fileURLToPath(import.meta.url);
const __dirname = dirname(__filename);

const args = process.argv.slice(2);
const filePath = args.length > 0 ? args[0] : '/home/openclaw/.openclaw/workspace/OPENCLAW-GATEWAY-DIAGNOSE.md';

const p = path.resolve(filePath);

if (fs.lstatSync(p).isSymbolicLink() || !fs.existsSync(p) || !fs.statSync(p).isFile()) {
    console.error('Kein regulärer Bericht');
    process.exit(1);
}

let s;
try {
    s = fs.readFileSync(p, 'utf-8', { encoding: 'utf-8', fs: fs }).replace(/\uFFFD/g, '?');
} catch (e) {
    console.error('Kein regulärer Bericht');
    process.exit(1);
}

const headerRegex = /^## (\d\d) /gm;
const footerRegex = /\n## Diagnose abgeschlossen\s+\*\*Endzeit:\*\* [0-9T:+-]+\s*$/;

const headers = s.match(headerRegex);
if (!headers || headers.length !== 42) {
    console.error('Bericht unvollständig oder Format unbekannt');
    process.exit(1);
}

const expectedHeaders = Array.from({ length: 42 }, (_, i) => (i + 1).toString().padStart(2, '0'));
if (headers.some((h, i) => h !== expectedHeaders[i])) {
    console.error('Bericht unvollständig oder Format unbekannt');
    process.exit(1);
}

if (!footerRegex.test(s)) {
    console.error('Bericht unvollständig oder Format unbekannt');
    process.exit(1);
}

const sections = s.split(/^## \d\d /gm);

console.log('42 Abschnitte', s.trim().split('\n').pop());

for (const i of [3, 42]) {
    for (const line of sections[i].split('\n')) {
        if (line.startsWith(('top -', '%Cpu', 'Mem:', 'Swap:')) || line.endsWith(' llama-server')) {
            console.log(line.substring(0, 170));
        }
    }
}

for (const i of [17, 18, 19]) {
    const matches = sections[i].match(/OLLAMA_KEEP_ALIVE=([0-9a-z.]+)/g);
    console.log(i, matches ? matches.map(m => m.replace('OLLAMA_KEEP_ALIVE=', '')) : []);
}

const chatLines = sections[26].split('\n').filter(l => l.includes('[GIN]') && l.includes('"/api/chat"'));
const counts = new Map();

for (const line of chatLines) {
    const parts = line.split('|').map(v => v.trim());
    if (parts.length >= 5) {
        const key = [parts[3], parts[1], parts[2]].join('\t');
        const current = counts.get(key) || 0;
        counts.set(key, current + 1);
    }
}

console.log('Ollama /api/chat', counts.size);

const uniqueKeys = Array.from(counts.keys()).sort();
for (const key of uniqueKeys) {
    const [ip, status, time] = key.split('\t');
    const count = counts.get(key);
    console.log(ip, status, count, time);
}

const nodeInvokeMatches = sections[30].match(/node.invoke 600\d{3}ms/g);
console.log('node.invoke um 600 s', nodeInvokeMatches ? nodeInvokeMatches.length : 0);

const oomMatches = sections[40].match(/oom-kill|killed process|out of memory/gi);
console.log('OOM-Treffer', oomMatches ? oomMatches.length : 0);
