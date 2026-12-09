#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "983a8b122f33001843ad5218ee2b3fcbdae1cfb58bdd54e9d161a7d1eac5ec84", "source_sha256": "52c95ff61eca2134b9c5acb4ef8f7b134d591ddb3e57bdb92da86bfea29eb855", "target_language": "python"}
# Update-ModelChains.ps1 — portiert nach python
# Quelle: powershell, OpenClaw@gateway1:abstraction-manager/container/Update-ModelChains.ps1
# Erzeugt: 2026-12-08 durch ABSTRACTIONS_MANAGER.py

"""
Run as administrator on the Windows Docker host.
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
from typing import Dict, List, Any, Optional

REVISION = '0bf7358bec787c70cfe478339f03eff467b585d0'
EXPECTED = '2163238bfd62d8a9e07ecb7c2e553a998b42957d1c672e98ee78c5cc61071224'
DIRECTORY = Path(os.environ.get('LOCALAPPDATA', os.path.expanduser('~\\AppData\\Local'))) / 'AbstractionManager' / 'model-chains'
UPDATER_URL = f'https://raw.githubusercontent.com/KikiKari/OpenClaw/{REVISION}/abstraction-manager/container/update-model-chains.py'
TARGETS = ['openclaw-node', 'abstractions-manager']


def run_command(cmd: List[str], check: bool = True, capture_output: bool = False) -> subprocess.CompletedProcess:
    """Run a command and return the result."""
    try:
        result = subprocess.run(cmd, check=check, capture_output=capture_output, text=True)
        return result
    except subprocess.CalledProcessError as e:
        print(f"Command failed: {' '.join(cmd)}", file=sys.stderr)
        print(f"Exit code: {e.returncode}", file=sys.stderr)
        if e.stdout:
            print(f"stdout: {e.stdout}", file=sys.stderr)
        if e.stderr:
            print(f"stderr: {e.stderr}", file=sys.stderr)
        raise


def get_file_hash(path: Path, algorithm: str = 'sha256') -> str:
    """Calculate hash of a file."""
    h = hashlib.new(algorithm)
    with open(path, 'rb') as f:
        for chunk in iter(lambda: f.read(8192), b''):
            h.update(chunk)
    return h.hexdigest().lower()


def ensure_directory(path: Path) -> None:
    """Ensure directory exists."""
    path.mkdir(parents=True, exist_ok=True)


def download_updater() -> Path:
    """Download the updater script."""
    import urllib.request
    import urllib.error

    ensure_directory(DIRECTORY)
    updater_path = DIRECTORY / 'update-model-chains.py'
    try:
        with urllib.request.urlopen(UPDATER_URL) as response:
            content = response.read()
        with open(updater_path, 'wb') as f:
            f.write(content)
    except Exception as e:
        raise RuntimeError(f"Failed to download updater: {e}")
    return updater_path


def validate_updater(updater_path: Path) -> None:
    """Validate the downloaded updater script."""
    actual_hash = get_file_hash(updater_path)
    if actual_hash != EXPECTED:
        raise RuntimeError(f"Updater checksum mismatch. Expected: {EXPECTED}, Got: {actual_hash}")


def docker_command(args: List[str]) -> str:
    """Run a docker command and return stdout."""
    result = run_command(['docker'] + args, capture_output=True)
    return result.stdout.strip()


def docker_exec(name: str, *cmd: str, user: str = '0') -> str:
    """Run docker exec command."""
    full_cmd = ['docker', 'exec', '--user', user, name] + list(cmd)
    result = run_command(full_cmd, capture_output=True)
    return result.stdout.strip()


def docker_cp(source: str, destination: str) -> None:
    """Run docker cp command."""
    run_command(['docker', 'cp', source, destination])


def docker_build(build_dir: Path, image_tag: str) -> None:
    """Build a docker image."""
    run_command(['docker', 'build', '--pull=false', '--tag', image_tag, str(build_dir)], capture_output=True)


def docker_restart(name: str, timeout: int = 30) -> None:
    """Restart a container."""
    run_command(['docker', 'restart', '--timeout', str(timeout), name], capture_output=True)


def main():
    # Ensure directory exists
    ensure_directory(DIRECTORY)

    # Download and validate updater
    updater_path = download_updater()
    validate_updater(updater_path)

    # Copy updater to temp directory
    temp_updater = DIRECTORY / 'update-model-chains.py'
    shutil.copy(updater_path, temp_updater)

    # Collect container info
    containers: Dict[str, Dict[str, Any]] = {}

    for name in TARGETS:
        # Inspect container
        inspect_output = docker_command(['inspect', name])
        try:
            info = json.loads(inspect_output)[0]
        except (json.JSONDecodeError, IndexError) as e:
            raise RuntimeError(f"Failed to inspect container {name}: {e}")

        if not info.get('State', {}).get('Running', False):
            raise RuntimeError(f"{name} is not running. Start the existing container and rerun.")

        # Find Python interpreter
        python_path = docker_exec(name, 'sh', '-c', 'command -v python3 || command -v python')
        if not python_path:
            raise RuntimeError(f"No Python in {name}; nothing has been changed.")

        python_path = python_path.splitlines()[0].strip()
        containers[name] = {
            'info': info,
            'python': python_path
        }

        # Copy updater to container
        docker_cp(str(temp_updater), f"{name}:/tmp/update-model-chains.py")

        # Validate both containers before changing either one.
        docker_exec(name, python_path, '/tmp/update-model-chains.py')

    # Apply updates
    for name in TARGETS:
        info = containers[name]['info']
        python = containers[name]['python']

        # Stage atomic file replacements
        docker_exec(name, python, '/tmp/update-model-chains.py', '--apply')

        # Copy report back
        report_path = DIRECTORY / f"{name}-models.json"
        docker_cp(f"{name}:/tmp/abstraction-model-update.json", str(report_path))

        try:
            with open(report_path, 'r', encoding='utf-8') as f:
                report = json.load(f)
        except (json.JSONDecodeError, FileNotFoundError) as e:
            raise RuntimeError(f"Failed to parse report for {name}: {e}")

        # Prepare build directory
        build_dir = DIRECTORY / f"{name}-image"
        ensure_directory(build_dir)

        # Build Dockerfile
        dockerfile_lines = [f"FROM {info['Image']}"]
        index = 0

        for file_entry in report:
            backup_path = file_entry.get('backup')
            if backup_path:
                backup_local_path = DIRECTORY / f"{name}-backup-{index}.py"
                docker_cp(f"{name}:{backup_path}", str(backup_local_path))

            # Check if file is in a mounted volume
            mounted = False
            dest_path = file_entry['path']
            for mount in info.get('Mounts', []):
                mount_dest = mount.get('Destination', '')
                if dest_path == mount_dest or dest_path.startswith(mount_dest.rstrip('/') + '/'):
                    mounted = True
                    break

            if not mounted:
                local_name = f"model-{index}.py"
                build_local_path = build_dir / local_name
                docker_cp(f"{name}:{dest_path}", str(build_local_path))

                copy_paths = [local_name, dest_path]
                dockerfile_lines.append(
                    f"COPY --chown={file_entry['uid']}:{file_entry['gid']} --chmod={file_entry['mode']} {json.dumps(copy_paths, separators=(',', ': '))}"
                )

            index += 1

        if len(dockerfile_lines) > 1:
            image_tag = f"local/{name}:model-chains-{EXPECTED[:12]}"
            dockerfile_path = build_dir / 'Dockerfile'
            with open(dockerfile_path, 'w', encoding='utf-8', newline='') as f:
                f.write('\n'.join(dockerfile_lines))

            docker_build(build_dir, image_tag)
            print(f"Image for future recreation: {image_tag}")
            print("Use this image in the existing Compose/start configuration; current volume contents and container files are already updated.")

        # Recheck before restart
        try:
            docker_exec(name, python, '/tmp/update-model-chains.py', '--idle')
            docker_restart(name)
        except subprocess.CalledProcessError as e:
            if e.returncode == 3:
                print(f"{name} has active work; it will load the updated Python modules on its next worker/manager process. No restart performed.")
            else:
                raise RuntimeError(f"Could not recheck {name} before restart.")

        # Final validation
        docker_exec(name, python, '/tmp/update-model-chains.py')

    # Smoke tests
    for name in TARGETS:
        python = containers[name]['python']
        docker_exec(name, python, '/tmp/update-model-chains.py', '--smoke')

    print(f"Reports: {DIRECTORY}")
    print('No model weights were removed. The Windows Companion app was not modified.')


if __name__ == '__main__':
    main()
