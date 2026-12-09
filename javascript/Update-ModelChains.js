#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "103112468d940f4dcd9d72ed6d57ce04352058ff9227eeb943d8f9ed8e6c5e82", "source_sha256": "52c95ff61eca2134b9c5acb4ef8f7b134d591ddb3e57bdb92da86bfea29eb855", "target_language": "javascript"}
// Update-ModelChains.ps1 — portiert nach javascript
// Quelle: powershell, OpenClaw@gateway1:abstraction-manager/container/Update-ModelChains.ps1
// Erzeugt: 2026-12-08 durch ABSTRACTIONS_MANAGER.py

import fs from 'fs/promises';
import path from 'path';
import { exec } from 'child_process';
import { promisify } from 'util';
import { createHash } from 'crypto';
import { fileURLToPath } from 'url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

const execAsync = promisify(exec);

// Configuration
const revision = '0bf7358bec787c70cfe478339f03eff467b585d0';
const expected = '2163238bfd62d8a9e07ecb7c2e553a998b42957d1c672e98ee78c5cc61071224';
const directory = path.join(process.env.LOCALAPPDATA || path.join(process.env.HOME || '', 'AppData', 'Local'), 'AbstractionManager', 'model-chains');
const updaterPath = path.join(directory, 'update-model-chains.py');

// Ensure directory exists
await fs.mkdir(directory, { recursive: true });

// Download updater script
const url = `https://raw.githubusercontent.com/KikiKari/OpenClaw/${revision}/abstraction-manager/container/update-model-chains.py`;
console.log(`Downloading updater from ${url}...`);
const response = await fetch(url);
if (!response.ok) {
    throw new Error(`Failed to download updater: ${response.status} ${response.statusText}`);
}
const updaterContent = await response.text();
await fs.writeFile(updaterPath, updaterContent, 'utf8');

// Verify checksum
const hash = createHash('sha256').update(updaterContent).digest('hex').toLowerCase();
if (hash !== expected.toLowerCase()) {
    throw new Error(`Updater checksum mismatch. Expected: ${expected}, Got: ${hash}`);
}

// Docker helper
async function docker(...args) {
    try {
        const { stdout, stderr } = await execAsync(`docker ${args.join(' ')}`);
        if (stderr) {
            console.warn(`Docker stderr: ${stderr}`);
        }
        return stdout.trim();
    } catch (error) {
        throw new Error(`Docker failed: ${args.join(' ')}\n${error.stderr || error.message}`);
    }
}

// Main logic
const targets = ['openclaw-node', 'abstractions-manager'];
const containers = {};

// First pass: validate and copy updater
for (const name of targets) {
    console.log(`Validating container: ${name}`);
    const inspectOutput = await docker('inspect', name);
    const info = JSON.parse(inspectOutput)[0];
    
    if (!info.State || !info.State.Running) {
        throw new Error(`${name} is not running. Start the existing container and rerun.`);
    }

    const pythonPath = await docker('exec', name, 'sh', '-c', 'command -v python3 || command -v python');
    if (!pythonPath) {
        throw new Error(`No Python in ${name}; nothing has been changed.`);
    }

    containers[name] = {
        info,
        python: pythonPath.trim().split('\n')[0]
    };

    // Copy updater to container
    await docker('cp', updaterPath, `${name}:/tmp/update-model-chains.py`);

    // Validate container by running updater without --apply
    console.log(`Running validation in ${name}...`);
    await docker('exec', '--user', '0', name, containers[name].python, '/tmp/update-model-chains.py');
}

// Second pass: apply updates and build images
for (const name of targets) {
    const info = containers[name].info;
    const python = containers[name].python;

    // Apply updates
    console.log(`Applying updates in ${name}...`);
    await docker('exec', '--user', '0', name, python, '/tmp/update-model-chains.py', '--apply');

    // Copy report back
    const reportPath = path.join(directory, `${name}-models.json`);
    await docker('cp', `${name}:/tmp/abstraction-model-update.json`, reportPath);
    const report = JSON.parse(await fs.readFile(reportPath, 'utf8'));

    // Prepare build directory
    const buildDir = path.join(directory, `${name}-image`);
    await fs.mkdir(buildDir, { recursive: true });

    // Build Dockerfile
    const dockerfile = [`FROM ${info.Image}`];
    let index = 0;

    for (const file of report) {
        if (file.backup) {
            const backupPath = path.join(directory, `${name}-backup-${index}.py`);
            await docker('cp', `${name}:${file.backup}`, backupPath);
        }

        const isMounted = info.Mounts && info.Mounts.some(mount => 
            file.path === mount.Destination || 
            file.path.startsWith(mount.Destination.replace(/\/$/, '') + '/')
        );

        if (!isMounted) {
            const localName = `model-${index}.py`;
            const localPath = path.join(buildDir, localName);
            await docker('cp', `${name}:${file.path}`, localPath);
            const copyPaths = JSON.stringify([localName, file.path]);
            dockerfile.push(`COPY --chown=${file.uid}:${file.gid} --chmod=${file.mode} ${copyPaths}`);
        }
        index++;
    }

    if (dockerfile.length > 1) {
        const imageTag = `local/${name}:model-chains-${expected.substring(0, 12)}`;
        const dockerfilePath = path.join(buildDir, 'Dockerfile');
        await fs.writeFile(dockerfilePath, dockerfile.join('\n'), { encoding: 'utf8', flag: 'w' });
        
        console.log(`Building image: ${imageTag}`);
        await docker('build', '--pull=false', '--tag', imageTag, buildDir);
        console.log(`Image for future recreation: ${imageTag}`);
        console.log("Use this image in the existing Compose/start configuration; current volume contents and container files are already updated.");
    }

    // Recheck before restart
    try {
        await docker('exec', '--user', '0', name, python, '/tmp/update-model-chains.py', '--idle');
        console.log(`Restarting ${name}...`);
        await docker('restart', '--timeout', '30', name);
    } catch (error) {
        if (error.code === 3) {
            console.log(`${name} has active work; it will load the updated Python modules on its next worker/manager process. No restart performed.`);
        } else {
            throw new Error(`Could not recheck ${name} before restart: ${error.message}`);
        }
    }

    // Final validation
    console.log(`Running final validation in ${name}...`);
    await docker('exec', '--user', '0', name, python, '/tmp/update-model-chains.py');
}

// Final smoke tests
for (const name of targets) {
    console.log(`Running smoke test in ${name}...`);
    await docker('exec', '--user', '0', name, containers[name].python, '/tmp/update-model-chains.py', '--smoke');
}

console.log(`Reports: ${directory}`);
console.log('No model weights were removed. The Windows Companion app was not modified.');
