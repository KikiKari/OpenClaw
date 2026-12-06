#!/usr/bin/env python3
"""Update installed Abstraction Manager phase lists without changing external models."""
import argparse
import ast
import hashlib
import json
import os
from pathlib import Path
import shutil
import tempfile
import urllib.request

LOCAL = ['ollama/ministral-3:14b', 'ollama/gemma4:12b', 'ollama/qwen3:8b', 'ollama/ministral-3:8b']
DOCKER = dict(zip(LOCAL, ['ai/ministral3:14B', 'ai/gemma4:12b', 'ai/qwen3:8b', 'ai/ministral3:8B']))
BASE = os.environ.get('ABSTRACTIONS_LOCAL_API_BASE', 'http://model-runner.docker.internal/engines/v1').rstrip('/')
REMOVED = {'gemma4:e4b', 'nemotron-3-nano:4b'}
SKIP = {'.git', 'node_modules', '__pycache__', 'backups', 'logs', 'tmp', 'cache', '.cache', 'quellen', 'historical'}


def select_docker_models(available):
    resolved = {}
    missing = []
    for canonical, configured in DOCKER.items():
        short = configured.removeprefix('docker.io/')
        candidates = (configured, short, 'docker.io/' + short)
        actual = next((name for name in candidates if name in available), None)
        if actual is None:
            missing.append(short)
        else:
            resolved[canonical] = actual
    if missing:
        raise SystemExit('Docker Model Runner is missing models: ' + ', '.join(sorted(missing))
                         + '; available IDs: ' + ', '.join(sorted(available)))
    return resolved


def transform(source, filename):
    tree = ast.parse(source)
    raw = source.encode('utf-8')
    lines = raw.splitlines(keepends=True)
    offsets = [0]
    for line in lines:
        offsets.append(offsets[-1] + len(line))
    edits = []
    phase_count = 0
    for node in ast.walk(tree):
        if not isinstance(node, ast.Assign):
            continue
        names = {t.id for t in node.targets if isinstance(t, ast.Name)}
        if 'PHASE_MODELS' in names:
            phases = ast.literal_eval(node.value)
            if not isinstance(phases, dict) or not {'external', 'hybrid', 'local'} <= phases.keys():
                raise ValueError('unsupported PHASE_MODELS in ' + filename)
            hybrid = []
            for model in phases['hybrid']:
                if model == 'ollama/qwen3-coder:30b':
                    model = LOCAL[0]
                if model in {'ollama/' + m for m in REMOVED}:
                    continue
                if model == LOCAL[0] and model in hybrid:
                    continue
                hybrid.append(model)
            if LOCAL[0] not in hybrid:
                raise ValueError('hybrid chain has no Ministral replacement in ' + filename)
            external = phases['external']
            phases['hybrid'] = tuple(hybrid)
            phases['local'] = tuple(LOCAL)
            assert phases['external'] == external
            replacement = '{\n' + ''.join('    ' + repr(k) + ': ' + repr(v) + ',\n' for k, v in phases.items()) + '}'
            phase_count += 1
        elif 'DOCKER_MODELS' in names:
            models = ast.literal_eval(node.value)
            models.update({key.removeprefix('ollama/'): value for key, value in DOCKER.items()})
            replacement = '{\n' + ''.join('    ' + repr(k) + ': ' + repr(v) + ',\n' for k, v in models.items() if k not in REMOVED) + '}'
        else:
            continue
        start = offsets[node.value.lineno - 1] + node.value.col_offset
        end = offsets[node.value.end_lineno - 1] + node.value.end_col_offset
        edits.append((start, end, replacement.encode()))
    for start, end, replacement in sorted(edits, reverse=True):
        raw = raw[:start] + replacement + raw[end:]
    # These are Docker-container copies only; pin local routing independently of
    # inherited Ollama defaults. Gateway/ARM64 source files are not changed.
    source_text = raw.decode('utf-8')
    marker = '    env = os.environ if environ is None else environ'
    routed = ('    env = dict(os.environ if environ is None else environ)\n'
              '    env["ABSTRACTIONS_LOCAL_PROVIDER"] = "docker"\n'
              '    env["ABSTRACTIONS_LOCAL_API_BASE"] = ' + repr(BASE))
    if 'def resolve_model(' in source_text:
        if marker in source_text:
            source_text = source_text.replace(marker, routed, 1)
        elif routed not in source_text:
            raise ValueError('Unrecognized resolver; no changes made: ' + filename)
    raw = source_text.encode('utf-8')
    compile(raw, filename, 'exec')
    return raw, phase_count


def busy():
    result = []
    for p in Path('/proc').glob('[0-9]*/cmdline'):
        if p.parent.name == str(os.getpid()):
            continue
        try:
            args = p.read_bytes().split(b'\0')
        except OSError:
            continue
        if any(Path(os.fsdecode(a)).name in {'ABSTRACTIONS_MANAGER.py', 'translation_worker.py'} for a in args):
            result.append(int(p.parent.name))
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--smoke', action='store_true')
    parser.add_argument('--apply', action='store_true')
    parser.add_argument('--idle', action='store_true')
    parser.add_argument('--root', action='append')
    parser.add_argument('--report', default='/tmp/abstraction-model-update.json')
    args = parser.parse_args()
    if args.idle:
        running = busy()
        print(json.dumps({'active_translation_pids': running}))
        return 3 if running else 0
    # Read the actual registry from inside each target container before mutation.
    with urllib.request.urlopen(BASE + '/models', timeout=30) as response:
        available = {m['id'] for m in json.load(response)['data']}
    DOCKER.update(select_docker_models(available))
    if args.smoke:
        payload = json.dumps({'model': DOCKER[LOCAL[0]], 'messages': [
            {'role': 'user', 'content': 'Reply with OK.'}], 'max_tokens': 16, 'stream': False}).encode()
        request = urllib.request.Request(BASE + '/chat/completions', data=payload,
                                         headers={'Content-Type': 'application/json'})
        with urllib.request.urlopen(request, timeout=300) as response:
            result = json.load(response)
        if not result.get('choices'):
            raise SystemExit('Docker inference returned no choices')
        print(json.dumps({'docker_inference': 'passed', 'model': DOCKER[LOCAL[0]]}))
        return 0
    roots = args.root or ['/app', '/home/node/.openclaw', '/home/openclaw/.openclaw', '/root/.openclaw', '/opt/abstractions']
    candidates = set()
    for root in roots:
        if not Path(root).is_dir():
            continue
        for base, dirs, names in os.walk(root, followlinks=False):
            dirs[:] = [d for d in dirs if d not in SKIP and not d.startswith('backup')]
            for name in names:
                if name in {'model_phases.py', 'model_provider.py', 'phase-model_provider.py'}:
                    path = Path(base) / name
                    if path.is_file() and not path.is_symlink():
                        candidates.add(path)
    if not candidates:
        raise SystemExit('No installed model phase/provider files found; no changes made.')
    prepared = []
    for path in sorted(candidates):
        original = path.read_bytes()
        changed, phases = transform(original.decode('utf-8'), str(path))
        prepared.append((path, original, changed, phases))
    providers = 0
    for path, original, changed, phases in prepared:
        if 'def resolve_model(' not in changed.decode():
            continue
        namespace = {}
        exec(compile(changed, str(path), 'exec'), namespace)
        for canonical, docker_id in DOCKER.items():
            url, name, key, provider = namespace['resolve_model'](canonical, '', {})
            if (url, name, provider) != (BASE + '/chat/completions', docker_id, 'docker'):
                raise SystemExit('Docker resolver validation failed: ' + str(path))
        assert namespace['resolve_model']('openrouter/auto', '', {})[1] == 'openrouter/auto'
        providers += 1
    if not providers:
        raise SystemExit('No supported model_provider resolver found; no changes made.')
    report = []
    for path, original, changed, phases in prepared:
        stat = path.stat()
        backup = path.parent / 'backups' / 'model-chains' / (path.name + '.' + hashlib.sha256(original).hexdigest())
        if args.apply and original != changed:
            backup.parent.mkdir(parents=True, exist_ok=True)
            if not backup.exists():
                shutil.copy2(path, backup)
            fd, temporary = tempfile.mkstemp(prefix='.' + path.name, dir=path.parent)
            try:
                with os.fdopen(fd, 'wb') as stream:
                    stream.write(changed)
                os.chmod(temporary, stat.st_mode & 0o777)
                if hasattr(os, 'chown'):
                    os.chown(temporary, stat.st_uid, stat.st_gid)
                os.replace(temporary, path)
            finally:
                if os.path.exists(temporary):
                    os.unlink(temporary)
        report.append({'path': str(path), 'changed': original != changed, 'phases': phases,
                       'before': hashlib.sha256(original).hexdigest(), 'after': hashlib.sha256(changed).hexdigest(),
                       'backup': str(backup) if original != changed else None,
                       'uid': stat.st_uid, 'gid': stat.st_gid, 'mode': oct(stat.st_mode & 0o777)[2:]})
    Path(args.report).write_text(json.dumps(report, indent=2))
    print(json.dumps({'applied': args.apply, 'files': report, 'local': LOCAL, 'docker_models': DOCKER, 'docker_api_base': BASE}, indent=2))
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
