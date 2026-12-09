#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "18d8a27af4000dc2f02dde4728b3bc2b98b4b2f7e4d545e19ef3f20ce1ea8d68", "source_sha256": "78c6b303733834ed5779c14a6e4cfb695efe1c572bc07ebb58f9b654f9916e12", "target_language": "javascript"}
// Update-ModelChains.ps1 — portiert nach javascript
// Quelle: powershell, OpenClaw@gateway1:abstraction-manager/container/Update-ModelChains.ps1
// Erzeugt: 2026-12-09 durch ABSTRACTIONS_MANAGER.py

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
const revision = 'b75cb5653e29c7af7532473274d024e3f095a616';
const expected = 'ee4e993a507eab9251d0daa7855adbaaf24e62a9636abf4dc78b1ccb4cca33ea';
const directory = path.join(process.env.LOCALAPPDATA || '', 'AbstractionManager', 'model-chains');
const updaterUrl = `https://raw.githubusercontent.com/KikiKari/OpenClaw/${revision}/abstraction-manager/container/update-model-chains.py`;

// Ensure directory exists
await fs.mkdir(directory, { recursive: true });

// Download updater script
const updaterPath = path.join(directory, 'update-model-chains.py');
console.log(`Downloading updater script from ${updaterUrl}...`);
const response = await fetch(updaterUrl);
if (!response.ok) {
  throw new Error(`Failed to download updater: ${response.status} ${response.statusText}`);
}
const content = await response.text();
await fs.writeFile(updaterPath, content, 'utf8');

// Verify checksum
const hash = createHash('sha256').update(content).digest('hex').toLowerCase();
if (hash !== expected) {
  throw new Error('Updater checksum mismatch.');
}

// Docker helper
async function docker(...args) {
  try {
    const { stdout, stderr } = await execAsync(`docker ${args.join(' ')}`);
    if (stderr.trim()) {
      console.warn(`Docker stderr: ${stderr}`);
    }
    return stdout.trim();
  } catch (err) {
    throw new Error(`Docker failed: ${args.join(' ')}\n${err.message}`);
  }
}

// Main logic
const targets = ['openclaw-node', 'abstractions-manager'];
const containers = {};

// First pass: validate containers and copy/update scripts
for (const name of targets) {
  console.log(`Inspecting container: ${name}`);
  const inspectOutput = await docker('inspect', name);
  const info = JSON.parse(inspectOutput)[0];
  
  if (!info.State.Running) {
    throw new Error(`${name} is not running. Start the existing container and rerun.`);
  }

  // Find Python executable
  const pythonResult = await docker('exec', name, 'sh', '-c', 'command -v python3 || command -v python');
  const python = pythonResult.split('\n').filter(Boolean)[0]?.trim();
  if (!python) {
    throw new Error(`No Python in ${name}; nothing has been changed.`);
  }

  containers[name] = { info, python };

  // Copy updater script to container
  await docker('cp', updaterPath, `${name}:/tmp/update-model-chains.py`);

  // Validate container by running updater without --apply
  console.log(`Validating ${name}...`);
  await docker('exec', '--user', '0', name, python, '/tmp/update-model-chains.py');
}

// Second pass: apply updates and build images
for (const name of targets) {
  const { info, python } = containers[name];
  
  // Apply updates
  console.log(`Applying updates to ${name}...`);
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

    const mounted = info.Mounts.some(mount => 
      file.path === mount.Destination || 
      file.path.startsWith(mount.Destination.replace(/\/$/, '') + '/')
    );

    if (!mounted) {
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
    console.log('Use this image in the existing Compose/start configuration; current volume contents and container files are already updated.');
  }

  // Recheck before restart
  try {
    await docker('exec', '--user', '0', name, python, '/tmp/update-model-chains.py', '--idle');
    console.log(`Restarting ${name}...`);
    await docker('restart', '--timeout', '30', name);
  } catch (err) {
    if (err.message.includes('exit code 3')) {
      console.log(`${name} has active work; it will load the updated Python modules on its next worker/manager process. No restart performed.`);
    } else {
      throw new Error(`Could not recheck ${name} before restart: ${err.message}`);
    }
  }

  // Final validation
  console.log(`Running final validation on ${name}...`);
  await docker('exec', '--user', '0', name, python, '/tmp/update-model-chains.py');
}

// Final smoke tests
for (const name of targets) {
  const { python } = containers[name];
  console.log(`Running smoke test on ${name}...`);
  await docker('exec', '--user', '0', name, python, '/tmp/update-model-chains.py', '--smoke');
}

console.log(`Reports: ${directory}`);
console.log('No model weights were removed. The Windows Companion app was not modified.');
