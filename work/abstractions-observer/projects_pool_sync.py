#!/usr/bin/env python3
"""One-way, non-destructive Projects translation import into the output pool.

This module is not scheduled. A caller must provide authenticated Git access.
"""
from __future__ import annotations

import fcntl
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

from observation_queue import enqueue

WORKSPACE = Path(os.environ.get("OPENCLAW_WORKSPACE", "/home/openclaw/.openclaw/workspace"))
LANGUAGES = frozenset({"javascript", "perl5", "powershell", "python", "shell", "tcl",
                       "perl6", "ruby", "lua", "go", "java", "c", "cpp", "php", "fsharp", "css"})
GATEWAY_FREE_MINIMUM = 40 * 1024 ** 3


def git(root: Path | None, *args: str) -> bytes:
    command = ["git"] + (["-C", str(root)] if root else []) + list(args)
    # Never include stderr in errors: Git credential helpers may include URLs.
    return subprocess.run(command, check=True, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                          timeout=600, env={**os.environ, "GIT_TERMINAL_PROMPT": "0"}).stdout


def entries(root: Path) -> dict[str, str]:
    result = {}
    for record in git(root, "ls-files", "--stage", "-z").split(b"\0"):
        if not record:
            continue
        metadata, raw_path = record.split(b"\t", 1)
        mode, blob, stage = metadata.split(b" ")
        name = raw_path.decode("utf-8")
        parts = name.split("/")
        if parts[0] not in LANGUAGES:
            continue
        if stage != b"0" or mode not in {b"100644", b"100755"} or any(p in {"", ".", ".."} for p in parts):
            raise ValueError("unsupported translation entry")
        result[name] = blob.decode("ascii")
    return result


def sync_once() -> dict:
    """Import missing content and push without force.

    A failed push leaves the source and target repositories unchanged. A later
    invocation starts from fresh snapshots. No reverse sync is performed.
    """
    if shutil.disk_usage(WORKSPACE).free < GATEWAY_FREE_MINIMUM:
        raise RuntimeError("gateway free-space threshold reached")
    temporary_root = WORKSPACE / "work"
    temporary_root.mkdir(parents=True, exist_ok=True)
    if shutil.disk_usage(temporary_root).free < GATEWAY_FREE_MINIMUM:
        raise RuntimeError("temporary filesystem free-space threshold reached")
    lock_path = WORKSPACE / "db" / "projects-pool-sync.lock"
    lock_path.parent.mkdir(parents=True, exist_ok=True)
    with lock_path.open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        with tempfile.TemporaryDirectory(prefix="projects-pool-", dir=temporary_root) as temporary:
            root = Path(temporary)
            source, target = root / "source", root / "target"
            git(None, "clone", "--quiet", "--depth=1", "--single-branch", "--branch", "abstractions",
                "--", "https://github.com/KikiKari/Projects.git", str(source))
            git(None, "clone", "--quiet", "--depth=1", "--single-branch", "--branch", "gateway1-abstractions",
                "--", "https://github.com/KikiKari/OpenClaw.git", str(target))
            source_sha = git(source, "rev-parse", "HEAD").decode().strip()
            target_sha = git(target, "rev-parse", "HEAD").decode().strip()
            enqueue("KikiKari/Projects", source_sha, "abstractions")
            # Also recover observation of the target head if a previous push
            # succeeded but its subsequent queue write was interrupted.
            enqueue("KikiKari/OpenClaw", target_sha, "gateway1-abstractions")
            source_entries, target_entries = entries(source), entries(target)
            known = set(target_entries.values())
            added = []
            for name, blob in sorted(source_entries.items()):
                if blob in known:
                    continue
                data = (source / name).read_bytes()
                destination = target / name
                if destination.exists() or destination.is_symlink():
                    digest = hashlib.sha256(data).hexdigest()
                    destination = destination.with_name(destination.stem + "__projects_" + digest[:16] + destination.suffix)
                destination.parent.mkdir(parents=True, exist_ok=True)
                with destination.open("xb") as output:
                    output.write(data)
                relative = destination.relative_to(target).as_posix()
                git(target, "add", "--", relative)
                added.append(relative)
                known.add(blob)
            if not added:
                return {"source_commit": source_sha, "target_commit": target_sha, "added": 0}
            git(target, "-c", "user.name=OpenClaw", "-c", "user.email=openclaw@localhost",
                "commit", "-m", "Import Projects translation variants")
            published = git(target, "rev-parse", "HEAD").decode().strip()
            git(target, "push", "origin", "HEAD:refs/heads/gateway1-abstractions")
            enqueue("KikiKari/OpenClaw", published, "gateway1-abstractions")
            return {"source_commit": source_sha, "target_commit": published, "added": len(added)}
