"""Durable encrypted result delivery through GitHub blobs and commit statuses."""
from __future__ import annotations

import base64
from contextlib import closing
import hashlib
import json
import re
import time
import urllib.error
import urllib.request

from observation_queue import connect

BASE = "https://api.github.com/repos/KikiKari/Projects"


def git_blob_sha(data):
    return hashlib.sha1(b"blob " + str(len(data)).encode("ascii") + b"\0" + data).hexdigest()


def initialize(db):
    db.execute("""CREATE TABLE IF NOT EXISTS actions_result_outbox (
        run_id INTEGER NOT NULL, run_attempt INTEGER NOT NULL, workflow_sha TEXT NOT NULL,
        blob_sha TEXT NOT NULL, payload BLOB NOT NULL, blob_confirmed INTEGER NOT NULL DEFAULT 0,
        status_confirmed INTEGER NOT NULL DEFAULT 0, updated_at INTEGER NOT NULL,
        PRIMARY KEY (run_id, run_attempt))""")


def put(run_id, run_attempt, workflow_sha, payload):
    """Persist the exact ciphertext before any remote write."""
    if type(run_id) is not int or run_id <= 0 or type(run_attempt) is not int or run_attempt <= 0:
        raise ValueError("invalid run identity")
    if not isinstance(workflow_sha, str) or not re.fullmatch(r"[0-9a-f]{40}", workflow_sha):
        raise ValueError("invalid workflow SHA")
    if not isinstance(payload, bytes) or not payload or len(payload) > 100 * 1024 * 1024:
        raise ValueError("invalid result payload")
    digest = git_blob_sha(payload)
    with closing(connect()) as db, db:
        initialize(db)
        db.execute("BEGIN IMMEDIATE")
        existing = db.execute("SELECT workflow_sha,blob_sha,payload FROM actions_result_outbox WHERE run_id=? AND run_attempt=?",
                              (run_id, run_attempt)).fetchone()
        if existing:
            if existing != (workflow_sha, digest, payload):
                raise ValueError("conflicting result for run attempt")
            return digest
        db.execute("INSERT INTO actions_result_outbox VALUES (?,?,?,?,?,0,0,?)",
                   (run_id, run_attempt, workflow_sha, digest, payload, int(time.time())))
    return digest


def queued(run_id, run_attempt):
    """Return whether immutable ciphertext was already persisted."""
    with closing(connect()) as db, db:
        initialize(db)
        return db.execute("SELECT 1 FROM actions_result_outbox WHERE run_id=? AND run_attempt=?",
                          (run_id, run_attempt)).fetchone() is not None


def _call(path, token, body=None, *, opener=urllib.request.urlopen):
    headers = {"Authorization": "Bearer " + token, "Accept": "application/vnd.github+json",
               "X-GitHub-Api-Version": "2022-11-28", "User-Agent": "openclaw-result-outbox"}
    if body is not None:
        headers["Content-Type"] = "application/json"
    request = urllib.request.Request(BASE + path, data=json.dumps(body).encode() if body is not None else None,
                                     headers=headers, method="POST" if body is not None else "GET")
    with opener(request, timeout=60) as response:
        content = response.read(150 * 1024 * 1024 + 1)
    if len(content) > 150 * 1024 * 1024:
        raise ValueError("GitHub response too large")
    return json.loads(content)


def _confirm_blob(token, digest, payload, opener):
    try:
        obj = _call("/git/blobs/" + digest, token, opener=opener)
        return (obj.get("sha") == digest and obj.get("encoding") == "base64" and
                base64.b64decode(obj.get("content", "")) == payload)
    except urllib.error.HTTPError as error:
        error.close()
        return False
    except (urllib.error.URLError, OSError, ValueError, TypeError):
        return False


def deliver(run_id, run_attempt, token, *, opener=urllib.request.urlopen):
    """Reconcile a lost blob or status response without changing its payload."""
    if not token or not token.strip():
        raise ValueError("GitHub token unavailable")
    with closing(connect()) as db, db:
        initialize(db)
        row = db.execute("SELECT workflow_sha,blob_sha,payload,blob_confirmed,status_confirmed "
                         "FROM actions_result_outbox WHERE run_id=? AND run_attempt=?",
                         (run_id, run_attempt)).fetchone()
    if row is None:
        raise ValueError("result not queued")
    sha, digest, payload, blob_confirmed, status_confirmed = row
    if status_confirmed:
        return digest
    if not blob_confirmed:
        if not _confirm_blob(token, digest, payload, opener):
            try:
                reply = _call("/git/blobs", token, {"content": base64.b64encode(payload).decode("ascii"),
                                                    "encoding": "base64"}, opener=opener)
                if reply.get("sha") != digest:
                    raise ValueError("unexpected blob identity")
            except (urllib.error.URLError, OSError, ValueError, TypeError):
                if not _confirm_blob(token, digest, payload, opener):
                    return None
        with closing(connect()) as db, db:
            db.execute("UPDATE actions_result_outbox SET blob_confirmed=1,updated_at=? WHERE run_id=? AND run_attempt=?",
                       (int(time.time()), run_id, run_attempt))
    context = f"openclaw/actions-result/{run_id}/{run_attempt}"
    description = "result-v1 " + digest
    try:
        reply = _call("/statuses/" + sha, token, {"state": "success", "context": context,
                                                   "description": description}, opener=opener)
        if (reply.get("state") != "success" or reply.get("context") != context or
                reply.get("description") != description):
            raise ValueError("unexpected status receipt")
    except (urllib.error.URLError, OSError, ValueError, TypeError):
        # A lost response may have created the status; inspect only the
        # matching context and immutable blob identity before confirming it.
        try:
            combined = _call("/commits/" + sha + "/status?per_page=100", token, opener=opener)
            if not any(x.get("context") == context and x.get("state") == "success" and
                       x.get("description") == description for x in combined.get("statuses", [])):
                return None
        except (urllib.error.URLError, OSError, ValueError, TypeError):
            return None
    with closing(connect()) as db, db:
        db.execute("UPDATE actions_result_outbox SET status_confirmed=1,updated_at=? WHERE run_id=? AND run_attempt=?",
                   (int(time.time()), run_id, run_attempt))
    return digest
