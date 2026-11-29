"""Durable publication notifications for the gateway observer."""
from __future__ import annotations

import os
from pathlib import Path
import re
import sqlite3
import time

WORKSPACE = Path(os.environ.get("OPENCLAW_WORKSPACE", "/home/openclaw/.openclaw/workspace"))
DB_PATH = WORKSPACE / "db" / "abstractions_observer.sqlite3"


def connect():
    DB_PATH.parent.mkdir(parents=True, exist_ok=True)
    db = sqlite3.connect(DB_PATH, timeout=5)
    db.execute("PRAGMA busy_timeout=5000")
    db.execute("""CREATE TABLE IF NOT EXISTS publications (
        repository TEXT NOT NULL, commit_sha TEXT NOT NULL, branch TEXT NOT NULL,
        created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL,
        attempts INTEGER NOT NULL DEFAULT 0, next_check INTEGER NOT NULL DEFAULT 0,
        status TEXT NOT NULL DEFAULT 'pending', summary TEXT NOT NULL DEFAULT '{}',
        PRIMARY KEY (repository, commit_sha))""")
    return db


def enqueue(repository: str, commit_sha: str, branch: str) -> bool:
    if repository not in {"KikiKari/OpenClaw", "KikiKari/Projects"}:
        raise ValueError("unsupported repository")
    if not re.fullmatch(r"[0-9a-f]{40}", commit_sha):
        raise ValueError("invalid commit")
    if not re.fullmatch(r"[A-Za-z0-9_.\-/]{1,200}", branch):
        raise ValueError("invalid branch")
    now = int(time.time())
    with connect() as db:
        db.execute("INSERT OR IGNORE INTO publications "
                   "(repository,commit_sha,branch,created_at,updated_at) VALUES (?,?,?,?,?)",
                   (repository, commit_sha, branch, now, now))
    return True
