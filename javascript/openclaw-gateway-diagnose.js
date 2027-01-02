#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "431662960fc09174791ad4236e00a97a45ffdf81743d6b0c7abc2025d1ae89cb", "source_sha256": "3265332ed2789891488e9402a092afa948c2f4160934f167163583e2ef3569b6", "target_language": "javascript"}
// openclaw-gateway-diagnose.sh — portiert nach javascript
// Quelle: shell, Manager: openclaw-gateway-diagnose.sh
// Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

import { spawn, execSync } from 'child_process';
import { readFileSync, writeFileSync, existsSync, mkdirSync, statSync, lstatSync } from 'fs';
import { join, dirname } from 'path';
import { createInterface } from 'readline';
import { createHash } from 'crypto';
import { tmpdir } from 'os';
import { createWriteStream } from 'fs';
import { pipeline } from 'stream/promises';

// Konfiguration
const OC = '/home/openclaw/.openclaw';
const WS = join(OC, 'workspace');
const AM = join(WS, 'abstraction-manager');
const MODEL = '/usr/share/ollama/.ollama/models';
const REPORT = join(WS, 'OPENCLAW-GATEWAY-DIAGNOSE.md');
const OC_UID = parseInt(execSync('id -u openclaw', { encoding: 'utf8' }).trim());
const HELPER = '/usr/local/sbin/openclaw-ollama-environment';

// Umgebungsvariablen setzen
process.env.LC_ALL = 'C.UTF-8';
process.env.SYSTEMD_PAGER = 'cat';
process.env.PAGER = 'cat';
process.env.PATH = '/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin';

// Hilfsfunktionen
const sleep = (ms) => new Promise(resolve => setTimeout(resolve, ms));
const exec = (cmd, args = [], options = {}) => {
    return new Promise((resolve, reject) => {
        const child = spawn(cmd, args, { ...options, stdio: ['pipe', 'pipe', 'pipe'] });
        let stdout = '';
        let stderr = '';
        child.stdout.on('data', data => stdout += data);
        child.stderr.on('data', data => stderr += data);
        child.on('close', code => {
            if (code === 0) resolve(stdout);
            else reject(new Error(`Command failed: ${cmd} ${args.join(' ')}\nExit code: ${code}\nstderr: ${stderr}`));
        });
        child.on('error', reject);
    });
};

const execSafe = async (cmd, args = [], options = {}) => {
    try {
        return await exec(cmd, args, options);
    } catch (e) {
        return `DIAG_PRIV_ERROR ${cmd} ${args.join(' ')}: ${e.message}`;
    }
};

const execWithUser = async (cmd, args = []) => {
    const env = {
        ...process.env,
        XDG_RUNTIME_DIR: `/run/user/${OC_UID}`,
        DBUS_SESSION_BUS_ADDRESS: `unix:path=/run/user/${OC_UID}/bus`,
        PATH: `${join(OC, 'tools/node-current/bin')}:${join(OC, '.npm-global/bin')}:${join(OC, '.local/bin')}:${process.env.PATH}`
    };
    return await execSafe(cmd, args, { env });
};

const redact = (text) => {
    let result = text;
    // API keys, tokens, passwords, etc.
    result = result.replace(/((api[_-]?key|access[_-]?token|refresh[_-]?token|password|secret|authorization|cookie)[":=\s]+)[^\s,]+/gi, '$1[REDACTED]');
    // Bearer tokens
    result = result.replace(/Bearer [A-Za-z0-9._~+\/=-]+/gi, 'Bearer [REDACTED]');
    // OpenAI-style keys
    result = result.replace(/sk-[A-Za-z0-9_-]{12,}/g, '[REDACTED]');
    // GitHub tokens
    result = result.replace(/gh[pousr]_[A-Za-z0-9_]+/g, '[REDACTED]');
    return result;
};

const section = (title) => {
    const timestamp = new Date().toISOString().split('T')[1].split('.')[0];
    return `\n[${timestamp}] ${title}\n\n\`\`\`\n\n## ${title}\n\n\`\`\`\n`;
};

// Prüfungen
const checkUser = () => {
    const user = execSync('id -un', { encoding: 'utf8' }).trim();
    if (user !== 'openclaw') {
        console.error('Als openclaw ausführen');
        process.exit(1);
    }
};

const checkWorkingDir = () => {
    const cwd = process.cwd();
    if (cwd !== WS) {
        console.error('Falsches Arbeitsverzeichnis');
        process.exit(1);
    }
};

const checkHelper = async () => {
    if (existsSync(HELPER)) {
        const stat = lstatSync(HELPER);
        if (stat.isSymbolicLink()) return false;
        if (!stat.isFile()) return false;
        if (stat.mode & 0o022) return false;
        const uid = stat.uid;
        if (uid !== 0) return false;
        try {
            const env = await execSafe(HELPER, [], { sudo: true });
            if (!env.includes('OLLAMA_')) return false;
        } catch (e) {
            return false;
        }
    } else {
        return false;
    }
    return true;
};

const checkJournalctl = async () => {
    try {
        await execSafe('sudo', ['-n', '/usr/bin/journalctl', '-k', '--since', '-24h', '--no-pager']);
        return { journal: ['sudo', '-n', '/usr/bin/journalctl'], recent: '-2h', day: '-24h' };
    } catch (e) {
        try {
            await execSafe('sudo.ws', ['-n', '/usr/bin/journalctl', '-k', '--since', '-24h', '--no-pager']);
            return { journal: ['sudo.ws', '-n', '/usr/bin/journalctl'], recent: '2 hours ago', day: '24 hours ago' };
        } catch (e2) {
            return { journal: ['/usr/bin/journalctl'], recent: '-2h', day: '-24h' };
        }
    }
};

const readJournal = async (args) => {
    const { journal } = await checkJournalctl();
    return await execSafe(journal[0], [...journal.slice(1), ...args]);
};

const runCommand = async (cmd, args = [], options = {}) => {
    try {
        return await exec(cmd, args, options);
    } catch (e) {
        return `DIAG_PRIV_ERROR ${cmd} ${args.join(' ')}: ${e.message}`;
    }
};

const runCommandWithUser = async (cmd, args = []) => {
    return await execWithUser(cmd, args);
};

const runCommandWithSudo = async (cmd, args = []) => {
    return await execSafe('sudo', ['-n', cmd, ...args]);
};

const runCommandWithSudoWs = async (cmd, args = []) => {
    return await execSafe('sudo.ws', ['-n', cmd, ...args]);
};

// Hauptfunktion
const main = async () => {
    checkUser();
    checkWorkingDir();

    // Prüfen, ob Helper korrekt ist
    if (!await checkHelper()) {
        console.error('Helper-Datei fehlt oder ist nicht korrekt konfiguriert');
        process.exit(1);
    }

    // Prüfen, ob Diagnose bereits läuft
    const lockFile = join(WS, '.diagnose.lock');
    try {
        const fd = await import('fs').then(({ openSync }) => openSync(lockFile, 'wx'));
        await import('fs').then(({ closeSync }) => closeSync(fd));
    } catch (e) {
        console.error('Diagnose läuft bereits');
        process.exit(1);
    }

    // Journal-Konfiguration ermitteln
    const journalConfig = await checkJournalctl();

    // Bericht generieren
    let report = '';
    report += '# OpenClaw Gateway – Systemdiagnose\n\n';
    report += `**Erstellt:** ${new Date().toISOString()}\n\n`;
    report += `**Host:** ${execSync('hostname', { encoding: 'utf8' }).trim()}\n\n`;
    report += '**Ausführung:** root\n\n';
    report += '```text\n';

    // Hilfsfunktion für Abschnitte
    const addSection = async (title, content) => {
        report += section(title);
        report += content;
        report += '\n```\n\n';
    };

    // Abschnitt 01: System und Laufzeit
    await addSection('01 System und Laufzeit', [
        new Date().toISOString(),
        await runCommandWithSudo('hostnamectl'),
        await runCommand('uname', ['-a']),
        await runCommand('uptime'),
        await runCommand('who'),
        await runCommand('timedatectl')
    ].join('\n'));

    // Abschnitt 02: CPU und Hardware
    await addSection('02 CPU und Hardware', [
        await runCommand('lscpu'),
        await runCommand('nproc'),
        await runCommand('cat', ['/proc/loadavg']),
        await runCommand('cat', ['/proc/pressure/cpu'])
    ].join('\n'));

    // Abschnitt 03: CPU Live-Messung
    await addSection('03 CPU Live-Messung', await runCommand('top', ['-b', '-n', '3', '-d', '3', '-o', '%CPU', '-w', '180']));

    // Abschnitt 04: Arbeitsspeicher
    await addSection('04 Arbeitsspeicher', [
        await runCommand('free', ['-h']),
        await runCommand('cat', ['/proc/meminfo']),
        await runCommand('cat', ['/proc/pressure/memory']),
        await runCommand('swapon', ['--show']),
        await runCommand('zramctl'),
        await runCommand('vmstat', ['2', '6'])
    ].join('\n'));

    // Abschnitt 05: Datenträger
    await addSection('05 Datenträger', [
        await runCommand('df', ['-hT']),
        await runCommand('df', ['-ih']),
        await runCommand('lsblk', ['-o', 'NAME,SIZE,FSTYPE,TYPE,MOUNTPOINTS']),
        await runCommand('cat', ['/proc/pressure/io']),
        await runCommandWithSudo('iostat', ['-xz', '2', '3'])
    ].join('\n'));

    // Abschnitt 06: Speicherbelegung System
    await addSection('06 Speicherbelegung System', [
        await runCommandWithSudo('du', ['-xhd1', '/', '|', 'sort', '-hr']),
        await runCommandWithSudo('du', ['-xhd1', '/var', '|', 'sort', '-hr']),
        await runCommandWithSudo('du', ['-xhd1', '/var/log', '|', 'sort', '-hr']),
        await runCommandWithSudo('du', ['-xhd1', '/home/openclaw', '|', 'sort', '-hr'])
    ].join('\n'));

    // Abschnitt 07: OpenClaw Speicherbelegung
    await addSection('07 OpenClaw Speicherbelegung', [
        await runCommand('du', ['-xhd1', OC, '|', 'sort', '-hr']),
        await runCommand('du', ['-xhd1', WS, '|', 'sort', '-hr']),
        existsSync(AM) ? await runCommand('du', ['-xhd1', AM, '|', 'sort', '-hr']) : ''
    ].filter(Boolean).join('\n'));

    // Abschnitt 08: Ollama Modellverzeichnis
    await addSection('08 Ollama Modellverzeichnis', [
        await runCommandWithSudo('getfacl', ['-p', MODEL]),
        await runCommand('du', ['-xhd1', MODEL, '|', 'sort', '-hr']),
        await runCommand('du', ['-ah', join(MODEL, 'blobs'), '|', 'sort', '-hr', '|', 'head', '-40']),
        '\n--- Zugriff als openclaw ---',
        await runCommandWithUser('du', ['-sh', MODEL]),
        await runCommandWithUser('find', [MODEL, '-type', 'f', '!', '-readable', '-print']),
        await runCommandWithUser('find', [MODEL, '-writable', '-print'])
    ].join('\n'));

    // Abschnitt 09: Prozesse nach CPU
    await addSection('09 Prozesse nach CPU', await runCommand('ps', ['-eo', 'user,pid,ppid,etime,stat,%cpu,%mem,rss,comm', '--sort=-%cpu']));

    // Abschnitt 10: Prozesse nach RAM
    await addSection('10 Prozesse nach RAM', await runCommand('ps', ['-eo', 'user,pid,ppid,etime,stat,%cpu,%mem,rss,comm', '--sort=-rss']));

    // Abschnitt 11: OpenClaw Ollama und Worker-Prozesse
    await addSection('11 OpenClaw Ollama und Worker-Prozesse', await runCommand('ps', ['-eo', 'user,pid,ppid,etime,stat,%cpu,%mem,rss,args', '--sort=-%cpu', '|', 'grep', '-Ei', '[o]penclaw|[o]llama|[l]lama-server|[a]bstraction|[t]ranslation_worker|[c]ron']));

    // Abschnitt 12: Prozessbaum
    await addSection('12 Prozessbaum', await runCommand('pstree', ['-p']));

    // Abschnitt 13: Systemd-Dienste
    await addSection('13 Systemd-Dienste', [
        await runCommand('systemctl', ['--failed', '--no-pager']),
        await runCommand('systemctl', ['list-units', '--type=service', '--state=running', '--no-pager']),
        await runCommand('systemctl', ['list-timers', '--all', '--no-pager'])
    ].join('\n'));

    // Abschnitt 14: OpenClaw Benutzerdienste
    await addSection('14 OpenClaw Benutzerdienste', [
        await runCommandWithUser('systemctl', ['--user', '--failed', '--no-pager']),
        await runCommandWithUser('systemctl', ['--user', 'list-units', '--type=service', '--all', '--no-pager']),
        await runCommandWithUser('systemctl', ['--user', 'list-timers', '--all', '--no-pager']),
        await runCommandWithUser('systemctl', ['--user', 'status', 'openclaw-gateway.service', '--no-pager', '-l'])
    ].join('\n'));

    // Abschnitt 15: OpenClaw Gateway Ressourcen
    await addSection('15 OpenClaw Gateway Ressourcen', await runCommandWithUser('systemctl', ['--user', 'show', 'openclaw-gateway.service',
        '-p', 'ActiveState',
        '-p', 'SubState',
        '-p', 'MainPID',
        '-p', 'NRestarts',
        '-p', 'ActiveEnterTimestamp',
        '-p', 'MemoryCurrent',
        '-p', 'MemoryPeak',
        '-p', 'CPUUsageNSec',
        '-p', 'TasksCurrent',
        '-p', 'TasksMax',
        '-p', 'ExecMainStatus'
    ]));

    // Abschnitt 16: Ollama Dienst
    await addSection('16 Ollama Dienst', [
        await runCommand('systemctl', ['status', 'ollama.service', '--no-pager', '-l']),
        await runCommand('systemctl', ['show', 'ollama.service',
            '-p', 'ActiveState',
            '-p', 'SubState',
            '-p', 'MainPID',
            '-p', 'NRestarts',
            '-p', 'ActiveEnterTimestamp',
            '-p', 'MemoryCurrent',
            '-p', 'MemoryPeak',
            '-p', 'CPUUsageNSec',
            '-p', 'TasksCurrent',
            '-p', 'NeedDaemonReload'
        ])
    ].join('\n'));

    // Abschnitt 17: Ollama Systemd-Konfiguration
    await addSection('17 Ollama Systemd-Konfiguration', await runCommand('systemctl', ['show', 'ollama', '--property=Environment', '--value', '|', 'tr', "' '", "'\\n'", '|', 'grep', '-E', '^OLLAMA_(HOST|MAX_LOADED_MODELS|NUM_PARALLEL|KEEP_ALIVE|LOAD_TIMEOUT|FLASH_ATTENTION|KV_CACHE_TYPE|MAX_QUEUE|CONTEXT_LENGTH|MODELS)=']));

    // Abschnitt 18: Ollama gespeicherte Dienstkonfiguration
    await addSection('18 Ollama gespeicherte Dienstkonfiguration', await runCommand('systemctl', ['cat', 'ollama', '|', 'grep', '-E', '^# /|OLLAMA_(HOST|MAX_LOADED_MODELS|NUM_PARALLEL|KEEP_ALIVE|LOAD_TIMEOUT|FLASH_ATTENTION|KV_CACHE_TYPE|MAX_QUEUE|CONTEXT_LENGTH|MODELS)=']));

    // Abschnitt 19: Ollama tatsächliche Prozessumgebung
    await addSection('19 Ollama tatsächliche Prozessumgebung', await execSafe(HELPER, [], { sudo: true }));

    // Abschnitt 20: Ollama Version und Modelle
    await addSection('20 Ollama Version und Modelle', [
        await runCommand('ollama', ['--version']),
        await runCommand('ollama', ['list']),
        await runCommand('ollama', ['ps'])
    ].join('\n'));

    // Abschnitt 21: Ollama aktive Modelle
    await addSection('21 Ollama aktive Modelle', await runCommand('curl', ['-fsS', '--max-time', '10', 'http://127.0.0.1:11434/api/ps', '|', 'python3', '-B', '-m', 'json.tool']));

    // Abschnitt 22: Ollama Modellinformationen
    const modelNames = [
        "nemotron-3-nano:4b",
        "qwen3.5:4b",
        "qwen3.5:9b",
        "lfm2.5:8b",
        "gemma4:e4b",
        "hf.co/bartowski/MiMo-V2.6-Distill-Qwen-9B-GGUF:Q4_K_M",
        "mimo-v2.6:9b"
    ];
    let modelInfo = '';
    for (const name of modelNames) {
        modelInfo += `\n--- ${name} ---\n`;
        modelInfo += await runCommand('ollama', ['show', name]);
    }
    await addSection('22 Ollama Modellinformationen', modelInfo);

    // Abschnitt 23: Ollama Netzwerkverbindungen
    await addSection('23 Ollama Netzwerkverbindungen', [
        await runCommandWithSudo('ss', ['-lntp', '|', 'grep', '-E', ':11434|:18789|:18791']),
        await runCommandWithSudo('ss', ['-tnp', 'state', 'established', "'(sport", '=', ':11434', 'or', 'dport', '=', ':11434', ")'"])
    ].join('\n'));

    // Abschnitt 24: Ollama Verbindungen pro Client
    await addSection('24 Ollama Verbindungen pro Client', await runCommand('ss', ['-Htn', 'state', 'established', 'sport', '=', ':11434', '|', 'awk', "'{print $4}'", '|', 'sed', "-E", "'s/:[0-9]+$//'", '|', 'sort', '|', 'uniq', '-c', '|', 'sort', '-nr']));

    // Abschnitt 25: Ollama Journal letzte zwei Stunden
    await addSection('25 Ollama Journal letzte zwei Stunden', await readJournal(['-u', 'ollama.service', '--since', journalConfig.recent, '--no-pager', '-o', 'short-iso']));

    // Abschnitt 26: Ollama HTTP-Anfragen und Laufzeiten
    await addSection('26 Ollama HTTP-Anfragen und Laufzeiten', await readJournal(['-u', 'ollama.service', '--since', journalConfig.recent, '--no-pager', '-o', 'short-iso', '|', 'grep', '-E', '/api/chat|/api/generate|/api/embed|/v1/chat|/v1/responses']));

    // Abschnitt 27: Ollama Fehler und Timeouts
    await addSection('27 Ollama Fehler und Timeouts', await readJournal(['-u', 'ollama.service', '--since', journalConfig.recent, '--no-pager', '-o', 'short-iso', '|', 'grep', '-Ei', 'error|warn|timeout|cancel|failed|stopping|unload|out of memory|context exceeded| 500 | 503 | 504 ']));

    // Abschnitt 28: OpenClaw Version Gateway und Nodes
    await addSection('28 OpenClaw Version Gateway und Nodes', [
        await runCommandWithUser('openclaw', ['--version']),
        await runCommandWithUser('openclaw', ['gateway', 'status', '--deep']),
        await runCommandWithUser('openclaw', ['nodes', 'status']),
        await runCommandWithUser('openclaw', ['nodes', 'list'])
    ].join('\n'));

    // Abschnitt 29: OpenClaw Chatmodellkonfiguration
    const configPath = join(OC, 'openclaw.json');
    let configContent = '';
    if (existsSync(configPath)) {
        try {
            const config = JSON.parse(readFileSync(configPath, 'utf8'));
            const agents = config.agents || {};
            const defaults = agents.defaults || {};

            configContent += "Standardmodelle\n";
            configContent += JSON.stringify(defaults.model, null, 2) + "\n\n";

            configContent += "Agentenspezifische Modelle\n";
            for (const [name, entry] of Object.entries(agents.entries || {})) {
                if (typeof entry === 'object' && entry !== null) {
                    configContent += `${name} ${JSON.stringify(entry.model || {}, null, 2)}\n`;
                }
            }

            configContent += "\nAgentenzeitlimits\n";
            for (const key of ["timeoutSeconds", "maxConcurrent", "contextTokens"]) {
                configContent += `${key} ${defaults[key] || "Standard"}\n`;
            }

            configContent += "\nOllama-Provider\n";
            const provider = config.models?.providers?.ollama || {};
            for (const key of ["api", "timeoutSeconds"]) {
                configContent += `${key} ${provider[key] || "Standard"}\n`;
            }

            configContent += "\n";
            for (const model of provider.models || []) {
                configContent += JSON.stringify({
                    id: model.id,
                    contextWindow: model.contextWindow,
                    contextTokens: model.contextTokens,
                    maxTokens: model.maxTokens,
                    reasoning: model.reasoning,
                    requestTimeoutMs: model.requestTimeoutMs
                }, null, 2) + "\n";
            }

            configContent += "\nLokale Modellparameter\n";
            for (const [name, entry] of Object.entries(defaults.models || {})) {
                if (name.startsWith("ollama/")) {
                    const params = entry.params || {};
                    const filtered = {};
                    for (const k of ["num_ctx", "num_predict", "temperature", "keep_alive", "timeout", "timeoutSeconds"]) {
                        if (params[k] !== undefined) filtered[k] = params[k];
                    }
                    configContent += `${name} ${JSON.stringify(filtered)}\n`;
                }
            }
        } catch (e) {
            configContent = `Fehler beim Lesen der Konfiguration: ${e.message}`;
        }
    } else {
        configContent = "Konfigurationsdatei nicht gefunden";
    }
    await addSection('29 OpenClaw Chatmodellkonfiguration', configContent);

    // Abschnitt 30: OpenClaw Gateway Journal
    await addSection('30 OpenClaw Gateway Journal', await readJournal([`_UID=${OC_UID}`, '_SYSTEMD_USER_UNIT=openclaw-gateway.service', '--since', journalConfig.recent, '--no-pager', '-o', 'short-iso']));

    // Abschnitt 31: OpenClaw Fallbacks und Timeouts
    await addSection('31 OpenClaw Fallbacks und Timeouts', await readJournal([`_UID=${OC_UID}`, '--since', journalConfig.recent, '--no-pager', '-o', 'short-iso', '|', 'grep', '-Ei', 'fallback|timeout|timed out|model_fallback|compaction|inference|abort|no response|deadline|408|429|502|503|504', '|', 'tail', '-300']));

    // Abschnitt 32: Abstraction Manager und Worker
    await addSection('32 Abstraction Manager und Worker', await runCommand('ps', ['-eo', 'pid,ppid,etime,stat,%cpu,%mem,rss,args', '|', 'grep', '-E', '[A]BSTRACTIONS_MANAGER|[t]ranslation_worker|[A]BSTRACTIONS_OBSERVER|[A]BSTRACTIONS_DISPATCHER']));

    // Abschnitt 33: Abstraction Manager Sperren
    await addSection('33 Abstraction Manager Sperren', [
        await runCommand('lslocks', ['|', 'grep', '-Ei', 'abstraction|openclaw|python', '||', 'true']),
        existsSync(join(OC, 'locks')) ? await runCommand('ls', ['-lah', join(OC, 'locks')]) : ''
    ].filter(Boolean).join('\n'));

    // Abschnitt 34: Abstraction Manager Journal
    await addSection('34 Abstraction Manager Journal', await readJournal(['--since', journalConfig.recent, '--no-pager', '-o', 'short-iso', '|', 'grep', '-Ei', 'abstraction|translation_worker|dispatcher|observer|model-coordinator', '|', 'tail', '-300']));

    // Abschnitt 35: Cron und Systemd-Zeitpläne
    await addSection('35 Cron und Systemd-Zeitpläne', [
        await runCommand('systemctl', ['status', 'cron.service', '--no-pager', '-l']),
        await readJournal(['-u', 'cron.service', '--since', journalConfig.recent, '--no-pager', '-o', 'short-iso', '|', 'tail', '-150'])
    ].join('\n'));

    // Abschnitt 36: OpenClaw Cron Status
    await addSection('36 OpenClaw Cron Status', [
        await runCommandWithUser('openclaw', ['cron', 'status']),
        await runCommandWithUser('openclaw', ['cron', 'list'])
    ].join('\n'));

    // Abschnitt 37: Systemprotokolle unter /var/log
    await addSection('37 Systemprotokolle unter /var/log', [
        await runCommand('ls', ['-lah', '/var/log']),
        await runCommandWithSudo('journalctl', ['--disk-usage']),
        '/var/log/syslog',
        await runCommandWithSudo('tail', ['-100', '/var/log/syslog']),
        '/var/log/kern.log',
        await runCommandWithSudo('tail', ['-100', '/var/log/kern.log']),
        '/var/log/daemon.log',
        await runCommandWithSudo('tail', ['-100', '/var/log/daemon.log'])
    ].filter(Boolean).join('\n'));

    // Abschnitt 38: OpenClaw Protokollverzeichnisse
    const logDirs = [
        join(OC, 'logs'),
        join(WS, 'logs'),
        join(AM, 'logs'),
        join(OC, 'cron', 'runs'),
        '/tmp/openclaw'
    ];
    let logDirsContent = '';
    for (const dir of logDirs) {
        if (existsSync(dir)) {
            logDirsContent += `\n--- ${dir} ---\n`;
            logDirsContent += await runCommand('du', ['-sh', dir]);
            logDirsContent += '\n';
            logDirsContent += await runCommand('find', [dir, '-maxdepth', '2', '-type', 'f', '-printf', "'%TY-%Tm-%Td %TH:%TM %s %p\\n'", '|', 'sort', '-r', '|', 'head', '-40']);
        }
    }
    await addSection('38 OpenClaw Protokollverzeichnisse', logDirsContent);

    // Abschnitt 39: Aktuelle OpenClaw und Workspace-Protokolle
    const logFilesDirs = [join(OC, 'logs'), WS, '/tmp/openclaw'];
    let logFilesContent = '';
    for (const dir of logFilesDirs) {
        if (existsSync(dir)) {
            const files = execSync(`find "${dir}" -xdev \\( -name node_modules -o -name .git -o -name .venv \\) -prune -o -type f -name '*.log' -mmin -120 -print0`, { encoding: 'utf8' }).split('\0').filter(Boolean);
            for (const file of files) {
                logFilesContent += `\n--- ${file} ---\n`;
                logFilesContent += await runCommand('tail', ['-100', file, '|', 'grep', '-Ei', 'error|warning|warn|timeout|fallback|failed|inference|ollama|abstraction|worker|observer|dispatcher|cancel|exception|memory']);
            }
        }
    }
    await addSection('39 Aktuelle OpenClaw und Workspace-Protokolle', logFilesContent);

    // Abschnitt 40: OOM Kernel und Speicherfehler
    await addSection('40 OOM Kernel und Speicherfehler', await readJournal(['-k', '--since', journalConfig.day, '--no-pager', '|', 'grep', '-Ei', 'oom|out of memory|killed process|memory pressure|segfault|hung task|blocked for more than|I/O error|ext4.*error', '||', 'echo', '"Keine entsprechenden Kernelmeldungen gefunden"']));

    // Abschnitt 41: Systemwarnungen
    await addSection('41 Systemwarnungen', await readJournal(['--since', journalConfig.recent, '-p', 'warning', '--no-pager', '-o', 'short-iso', '|', 'tail', '-200']));

    // Abschnitt 42: Abschließende Live-Messung
    await addSection('42 Abschließende Live-Messung', [
        new Date().toISOString(),
        await runCommand('uptime'),
        await runCommand('free', ['-h']),
        await runCommand('ollama', ['ps']),
        await runCommand('cat', ['/proc/pressure/cpu']),
        await runCommand('cat', ['/proc/pressure/memory']),
        await runCommand('cat', ['/proc/pressure/io']),
        await runCommand('ss', ['-Htn', 'state', 'established', 'sport', '=', ':11434', '|', 'wc', '-l']),
        await runCommand('top', ['-b', '-n', '2', '-d', '3', '-o', '%CPU', '-w', '160'])
    ].join('\n'));

    report += '\n```\n\n';
    report += '## Diagnose abgeschlossen\n\n';
    report += `**Endzeit:** ${new Date().toISOString()}\n`;

    // Redaktion und Speicherung
    const redactedReport = redact(report);

    // Prüfen, ob das Ziel existiert und gültig ist
    const reportPath = REPORT;
    const reportDir = dirname(reportPath);
    if (!existsSync(reportDir)) {
        mkdirSync(reportDir, { recursive: true });
    }

    // Temporäre Datei erstellen
    const tempFile = join(tmpdir(), `openclaw-gateway-${Date.now()}.md`);
    try {
        writeFileSync(tempFile, redactedReport, 'utf8');

        // Validierung
        const lines = redactedReport.split('\n');
        const sectionHeaders = lines.filter(line => line.startsWith('## ') && /^\d\d$/.test(line.substring(3, 5)));
        const expectedSections = Array.from({ length: 42 }, (_, i) => `## ${String(i + 1).padStart(2, '0')}`);
        const hasAllSections = expectedSections.every(s => sectionHeaders.includes(s));
        const hasEnd = lines.some(line => line.startsWith('## Diagnose abgeschlossen') && line.includes('**Endzeit:**'));

        if (!hasAllSections || !hasEnd) {
            console.error('Unvollständiger Bericht');
            process.exit(1);
        }

        // Prüfen auf sudo-Fehler
        if (redactedReport.includes('sudo:') || redactedReport.includes('DIAG_PRIV_ERROR')) {
            console.error('Sudo-Fehler im Bericht');
            process.exit(1);
        }

        // Datei verschieben
        writeFileSync(reportPath, redactedReport, 'utf8');
        console.log(`Bericht gespeichert unter ${reportPath}`);
    } finally {
        if (existsSync(tempFile)) {
            import('fs').then(({ unlinkSync }) => unlinkSync(tempFile));
        }
    }
};

main().catch(e => {
    console.error(e);
    process.exit(1);
});
