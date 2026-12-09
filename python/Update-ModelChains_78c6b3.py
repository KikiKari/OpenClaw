#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "353994197d336ee35f3725fdbe1b0b87c6cd64d26f92155a822503763d3fa1ae", "source_sha256": "78c6b303733834ed5779c14a6e4cfb695efe1c572bc07ebb58f9b654f9916e12", "target_language": "python"}
# Update-ModelChains.ps1 — portiert nach python
# Quelle: powershell, OpenClaw@gateway1:abstraction-manager/container/Update-ModelChains.ps1
# Erzeugt: 2026-12-09 durch ABSTRACTIONS_MANAGER.py

"""
Run in an administrative PowerShell on the Windows Docker host.
Updates both running containers.
"""

import hashlib
import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Dict, List, Any

REVISION = 'b75cb5653e29c7af7532473274d024e3f095a616'
EXPECTED = 'ee4e993a507eab9251d0daa7855adbaaf24e62a9636abf4dc78b1ccb4cca33ea'
DIRECTORY = Path(os.environ.get('LOCALAPPDATA', os.path.expanduser('~\\AppData\\Local'))) / 'AbstractionManager' / 'model-chains'
UPDATER_URL = f"https://raw.githubusercontent.com/KikiKari/OpenClaw/{REVISION}/abstraction-manager/container/update-model-chains.py"
TARGETS = ['openclaw-node', 'abstractions-manager']


def run_command(cmd: List[str], check: bool = True, capture_output: bool = False) -> subprocess.CompletedProcess:
    """Run a shell command and return the result."""
    try:
        result = subprocess.run(cmd, check=check, capture_output=capture_output, text=True)
        return result
    except subprocess.CalledProcessError as e:
        print(f"Command failed: {' '.join(cmd)}", file=sys.stderr)
        print(f"Exit code: {e.returncode}", file=sys.stderr)
        if e.stderr:
            print(f"Error output: {e.stderr}", file=sys.stderr)
        raise


def get_file_hash(path: Path, algorithm: str = 'sha256') -> str:
    """Calculate the hash of a file."""
    h = hashlib.new(algorithm)
    with open(path, 'rb') as f:
        for chunk in iter(lambda: f.read(8192), b''):
            h.update(chunk)
    return h.hexdigest().lower()


def download_file(url: str, dest: Path) -> None:
    """Download a file from a URL to a destination."""
    import urllib.request
    with urllib.request.urlopen(url) as response:
        dest.write_bytes(response.read())


def docker_command(args: List[str]) -> str:
    """Run a docker command and return its output."""
    result = run_command(['docker'] + args, capture_output=True)
    return result.stdout.strip()


def docker_exec(name: str, *cmd: str, user: str = '0', check: bool = True) -> str:
    """Run a command inside a container."""
    full_cmd = ['docker', 'exec', '--user', user, name] + list(cmd)
    result = run_command(full_cmd, check=check, capture_output=True)
    return result.stdout.strip()


def main():
    # Ensure directory exists
    DIRECTORY.mkdir(parents=True, exist_ok=True)

    # Download updater script
    updater_path = DIRECTORY / 'update-model-chains.py'
    download_file(UPDATER_URL, updater_path)

    # Verify checksum
    actual_hash = get_file_hash(updater_path)
    if actual_hash != EXPECTED:
        raise RuntimeError(f"Updater checksum mismatch. Expected: {EXPECTED}, got: {actual_hash}")

    # Collect container info and validate
    containers: Dict[str, Dict[str, Any]] = {}
    for name in TARGETS:
        inspect_output = docker_command(['inspect', name])
        info = json.loads(inspect_output)[0]

        if not info['State']['Running']:
            raise RuntimeError(f"{name} is not running. Start the existing container and rerun.")

        python_path = docker_exec(name, 'sh', '-c', 'command -v python3 || command -v python')
        if not python_path:
            raise RuntimeError(f"No Python in {name}; nothing has been changed.")

        containers[name] = {
            'info': info,
            'python': python_path.split('\n')[0].strip()
        }

        # Copy updater to container
        docker_command(['cp', str(updater_path), f"{name}:/tmp/update-model-chains.py"])

        # Validate both containers before changing either one.
        docker_exec(name, containers[name]['python'], '/tmp/update-model-chains.py')

    # Apply updates and build images
    for name in TARGETS:
        info = containers[name]['info']
        python = containers[name]['python']

        # Stage atomic file replacements now; loaded Python modules remain in memory.
        # Restart is separately guarded below, so a long manager cycle never blocks installation.
        docker_exec(name, python, '/tmp/update-model-chains.py', '--apply')

        report_path = DIRECTORY / f"{name}-models.json"
        docker_command(['cp', f"{name}:/tmp/abstraction-model-update.json", str(report_path)])

        with open(report_path, 'r', encoding='utf-8') as f:
            report = json.load(f)

        build_dir = DIRECTORY / f"{name}-image"
        build_dir.mkdir(parents=True, exist_ok=True)

        dockerfile_lines = [f"FROM {info['Image']}"]
        index = 0

        for file_entry in report:
            if file_entry.get('backup'):
                backup_path = DIRECTORY / f"{name}-backup-{index}.py"
                docker_command(['cp', f"{name}:{file_entry['backup']}", str(backup_path)])

            # Check if file is in a mounted volume
            mounted = False
            dest_path = file_entry['path']
            for mount in info.get('Mounts', []):
                mount_dest = mount['Destination'].rstrip('/')
                if dest_path == mount_dest or dest_path.startswith(mount_dest + '/'):
                    mounted = True
                    break

            if not mounted:
                local_name = f"model-{index}.py"
                local_path = build_dir / local_name
                docker_command(['cp', f"{name}:{file_entry['path']}", str(local_path)])
                copy_paths = json.dumps([local_name, file_entry['path']], separators=(',', ':'))
                dockerfile_lines.append(
                    f"COPY --chown={file_entry['uid']}:{file_entry['gid']} --chmod={file_entry['mode']} {copy_paths}"
                )
            index += 1

        if len(dockerfile_lines) > 1:
            image_tag = f"local/{name}:model-chains-{EXPECTED[:12]}"
            dockerfile_path = build_dir / 'Dockerfile'
            with open(dockerfile_path, 'w', encoding='utf-8', newline='') as f:
                f.write('\n'.join(dockerfile_lines))

            docker_command(['build', '--pull=false', '--tag', image_tag, str(build_dir)])
            print(f"Image for future recreation: {image_tag}")
            print("Use this image in the existing Compose/start configuration; current volume contents and container files are already updated.")

        # Recheck before restart: a scheduler may have started work while the image was built.
        try:
            docker_exec(name, python, '/tmp/update-model-chains.py', '--idle')
            docker_command(['restart', '--timeout', '30', name])
        except subprocess.CalledProcessError as e:
            if e.returncode == 3:
                print(f"{name} has active work; it will load the updated Python modules on its next worker/manager process. No restart performed.")
            else:
                raise RuntimeError(f"Could not recheck {name} before restart.") from e

        docker_exec(name, python, '/tmp/update-model-chains.py')

    # Run smoke tests
    for name in TARGETS:
        docker_exec(name, containers[name]['python'], '/tmp/update-model-chains.py', '--smoke')

    print(f"Reports: {DIRECTORY}")
    print('No model weights were removed. The Windows Companion app was not modified.')


if __name__ == '__main__':
    main()
