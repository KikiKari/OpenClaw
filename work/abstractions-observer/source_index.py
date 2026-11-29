"""Refresh the observer's commit-pinned source index without checking out files."""
from __future__ import annotations

import json
import os
from pathlib import Path
import subprocess
import tempfile
import time

import batch_preparer
from observation_queue import WORKSPACE

INDEX = WORKSPACE / "db" / "abstractions-source-index.json"


def refresh():
    manager = batch_preparer.load_manager()
    result = {"version": 1, "created_at": int(time.time()), "repositories": {}}
    for source in manager.QUELLEN:
        name = str(source["repo"])
        mirror = manager.QUELLEN_DIR / (name + ".git")
        if not mirror.is_dir():
            raise RuntimeError("source mirror unavailable: " + name)
        def git(*args):
            return subprocess.run(["git", "-C", str(mirror), *args], check=True,
                                  stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=1800).stdout
        git("remote", "update", "--prune")
        refs = git("for-each-ref", "--format=%(refname:strip=2)%00%(objectname)", "refs/heads").splitlines()
        branches = {}
        for line in refs:
            name_bytes, sha = line.split(b"\0", 1)
            branch = os.fsdecode(name_bytes)
            if source["branches"] != "alle" and branch not in source["branches"]:
                continue
            tree = git("ls-tree", "-r", "-z", "--full-tree", sha.decode("ascii"))
            paths = []
            for entry in tree.split(b"\0"):
                if not entry:
                    continue
                meta, path = entry.split(b"\t", 1)
                text = os.fsdecode(path)
                if meta.split(b" ")[1] == b"blob" and Path(text).suffix.lower() in manager.QUELLSPRACHEN:
                    paths.append(text)
            branches[branch] = {"commit": sha.decode("ascii"), "paths": paths}
        if source["branches"] != "alle" and set(branches) != set(source["branches"]):
            raise RuntimeError("configured source branch unavailable: " + name)
        if not branches:
            raise RuntimeError("no source branches available: " + name)
        result["repositories"][name] = branches
    INDEX.parent.mkdir(parents=True, exist_ok=True)
    fd, filename = tempfile.mkstemp(prefix=".source-index-", dir=INDEX.parent)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            json.dump(result, handle, ensure_ascii=True, separators=(",", ":"))
        os.replace(filename, INDEX)
    finally:
        if os.path.exists(filename):
            os.unlink(filename)
    return {"repositories": len(result["repositories"]), "branches": sum(map(len, result["repositories"].values()))}


def consolidate(gateway, runner):
    """Compare complete snapshots without mixing paths from different commits."""
    import re
    if not isinstance(gateway, dict) or not isinstance(runner, dict):
        raise ValueError("invalid source index")
    if gateway.get("version") != 1 or runner.get("version") != 1:
        raise ValueError("unsupported source index version")
    def entries(snapshot):
        repositories = snapshot.get("repositories")
        if not isinstance(repositories, dict):
            raise ValueError("invalid repositories")
        for repo, branches in repositories.items():
            if repo not in {"OpenClaw", "Projects", "Onboarding"} or not isinstance(branches, dict):
                raise ValueError("unrecognized repository")
            for branch, item in branches.items():
                if not isinstance(branch, str) or not branch or not isinstance(item, dict):
                    raise ValueError("invalid branch")
                commit, paths = item.get("commit"), item.get("paths")
                if not isinstance(commit, str) or not re.fullmatch(r"[0-9a-f]{40}", commit) or not isinstance(paths, list):
                    raise ValueError("invalid commit or paths")
                if any(not isinstance(path, str) or not path or path.startswith("/") or
                       any(part in {"", ".", "..", ".git"} for part in path.split("/")) for path in paths):
                    raise ValueError("invalid source path")
                if len(set(paths)) != len(paths):
                    raise ValueError("duplicate source path")
                yield (repo, branch), {"commit": commit, "paths": sorted(paths)}
    left, right = dict(entries(gateway)), dict(entries(runner))
    branches = []
    for repo, branch in sorted(left.keys() | right.keys()):
        a, b = left.get((repo, branch)), right.get((repo, branch))
        state = "runner_only" if a is None else "gateway_only" if b is None else (
            "different_commit" if a["commit"] != b["commit"] else
            "matching" if a["paths"] == b["paths"] else "different_paths")
        branches.append({"repository": repo, "branch": branch, "status": state,
                         "gateway": a, "runner": b})
    return {"version": 1, "branches": branches}


def ingest_runner_artifact(request, token):
    """Bind the separate index artifact to the trusted Actions run and compare it."""
    import io
    import zipfile
    import github_actions_inbox as inbox
    run, attempt, sha = request['run_id'], request['run_attempt'], request['workflow_sha']
    listing = inbox.api_json(f'/repos/{inbox.REPOSITORY}/actions/runs/{run}/artifacts?per_page=100', token)
    if listing.get('total_count', 0) > 100:
        raise ValueError('artifact pagination required')
    name = f'openclaw-source-index-v1-{run}-{attempt}'
    matches = [x for x in listing.get('artifacts', []) if x.get('name') == name and not x.get('expired')]
    if not matches:
        return 'pending'
    if len(matches) != 1 or type(matches[0].get('id')) is not int:
        raise ValueError('ambiguous index artifact')
    artifact_id = matches[0]['id']
    data = inbox.read_url(f'https://api.github.com/repos/{inbox.REPOSITORY}/actions/artifacts/{artifact_id}/zip', token, 32 * 1024 * 1024)
    with zipfile.ZipFile(io.BytesIO(data)) as archive:
        files = archive.infolist()
        if len(files) != 1 or files[0].filename != 'source-index.json' or files[0].file_size > 64 * 1024 * 1024:
            raise ValueError('invalid source index archive')
        runner = json.loads(archive.read(files[0]))
    if not isinstance(runner, dict) or (runner.get('run_id'), runner.get('run_attempt'), runner.get('workflow_sha')) != (run, attempt, sha):
        raise ValueError('source index identity mismatch')
    gateway = json.loads(INDEX.read_text(encoding='utf-8'))
    result = consolidate(gateway, runner)
    result.update({'run_id': run, 'run_attempt': attempt, 'workflow_sha': sha, 'artifact_id': artifact_id})
    target = INDEX.parent / f'abstractions-index-comparison-{run}-{attempt}.json'
    fd, name = tempfile.mkstemp(prefix='.index-comparison-', dir=INDEX.parent)
    try:
        with os.fdopen(fd, 'w', encoding='utf-8') as handle:
            json.dump(result, handle, ensure_ascii=True, separators=(',', ':'))
        os.replace(name, target)
    finally:
        if os.path.exists(name):
            os.unlink(name)
    return 'compared'
