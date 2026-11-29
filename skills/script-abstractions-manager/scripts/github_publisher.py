"""Publish queued, provenance-checked artifacts without staging unrelated files."""
from __future__ import annotations

import base64
import hashlib
import importlib.util
import json
import re
import sqlite3
import subprocess
import tempfile
from pathlib import Path
import urllib.error
import urllib.parse
import urllib.request

LANGUAGES = frozenset({"perl5", "powershell", "perl6", "tcl", "javascript", "ruby", "python", "lua", "shell", "go", "java", "c", "cpp", "php", "fsharp", "css"})


def flush_observer_outbox(state, save):
    """Replay commit receipts without exposing provider credentials or logs."""
    pending = state.setdefault("observer_commit_outbox", [])
    if not isinstance(pending, list):
        raise ValueError("invalid observer outbox")
    if not pending:
        return True
    module_path = Path(__file__).resolve().parents[3] / "work/abstractions-observer/observation_queue.py"
    try:
        spec = importlib.util.spec_from_file_location("abstractions_observation_queue", module_path)
        if spec is None or spec.loader is None:
            return False
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        while pending:
            module.enqueue("KikiKari/OpenClaw", pending[0], "gateway1-abstractions")
            del pending[0]
            save(state)
        return True
    except (OSError, ValueError, ImportError, RuntimeError, sqlite3.Error):
        return False


def remember_publication(response, state, save):
    commit = response.get("commit") if isinstance(response, dict) else None
    sha = commit.get("sha") if isinstance(commit, dict) else None
    if not isinstance(sha, str) or not re.fullmatch(r"[0-9a-f]{40}", sha):
        raise ValueError("missing publication commit")
    pending = state.setdefault("observer_commit_outbox", [])
    if sha not in pending:
        pending.append(sha)
        save(state)
    return flush_observer_outbox(state, save)


def reconcile_uncertain(state, save, headers, opener):
    """Recover commit identity after an interrupted Contents API response."""
    pending = state.setdefault("observer_uncertain_publications", {})
    if not isinstance(pending, dict):
        raise ValueError("invalid uncertain publications")
    base = "https://api.github.com/repos/KikiKari/OpenClaw/"
    for name, digest in list(pending.items()):
        try:
            query = urllib.parse.urlencode({"sha": "gateway1-abstractions", "path": name, "per_page": 1})
            request = urllib.request.Request(base + "commits?" + query, headers=headers)
            with opener(request, timeout=60) as response:
                commits = json.load(response)
            if not commits:
                # The write may not have reached GitHub. Keep its receipt for
                # a later attempt; ordinary publication retry remains enabled.
                continue
            sha = commits[0].get("sha", "")
            if not re.fullmatch(r"[0-9a-f]{40}", sha):
                continue
            url = base + "contents/" + urllib.parse.quote(name, safe="/") + "?ref=" + sha
            with opener(urllib.request.Request(url, headers=headers), timeout=60) as response:
                item = json.load(response)
            if item.get("encoding") != "base64":
                continue
            data = base64.b64decode(item.get("content", ""))
            if hashlib.sha256(data).hexdigest() != digest:
                continue
            remember_publication({"commit": {"sha": sha}}, state, save)
            del pending[name]
            save(state)
        except (OSError, ValueError, TypeError, KeyError, urllib.error.URLError):
            continue


def mark_uncertain(name, digest, state, save):
    markers = state.setdefault("observer_uncertain_publications", {})
    if name in markers and markers[name] != digest:
        raise ValueError("previous publication result remains unknown")
    markers[name] = digest
    save(state)


def clear_uncertain(name, state, save):
    state.setdefault("observer_uncertain_publications", {}).pop(name, None)
    save(state)


def synchronize_checkout(root, *, remote="https://github.com/KikiKari/OpenClaw.git",
                         branch="gateway1-abstractions"):
    """Reconcile a remote snapshot into the checkout without changing its Git history."""
    root = Path(root).resolve(strict=True)
    with tempfile.TemporaryDirectory(prefix="abstractions-snapshot-") as tmp:
        snapshot = Path(tmp) / "repo"
        subprocess.run(["git", "clone", "--quiet", "--depth=1", "--single-branch",
                        "--branch", branch, "--", remote, str(snapshot)],
                       check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=300)
        revision = subprocess.check_output(["git", "-C", str(snapshot), "rev-parse", "HEAD"],
                                           text=True, timeout=30).strip()
        counts = {}
        for language in sorted(LANGUAGES):
            source = snapshot / language
            target = root / language
            if source.is_symlink() or target.is_symlink():
                raise ValueError("language directory is a symlink")
            if source.exists() and not source.is_dir():
                raise ValueError("invalid remote language directory")
            target.mkdir(exist_ok=True)
            known = {hashlib.sha256(p.read_bytes()).hexdigest() for p in target.iterdir()
                     if p.is_file() and not p.is_symlink()}
            files = sorted(source.iterdir()) if source.exists() else []
            if any(p.is_symlink() or not p.is_file() for p in files):
                raise ValueError("invalid remote abstraction")
            counts[language] = len(files)
            for item in files:
                data = item.read_bytes()
                digest = hashlib.sha256(data).hexdigest()
                if digest in known:
                    continue
                destination = target / item.name
                if destination.exists() or destination.is_symlink():
                    destination = target / (item.stem + "__pool_" + digest + item.suffix)
                try:
                    with destination.open("xb") as output:
                        output.write(data)
                except FileExistsError:
                    if destination.is_symlink() or not destination.is_file() or destination.read_bytes() != data:
                        raise ValueError("local abstraction conflict")
                known.add(digest)
        return revision, counts


def update_status_counts(path, revision, counts):
    text = path.read_text(encoding="utf-8")
    rows = ["## Bestand", "", f"GitHub-Stand: `{revision}`", "",
            "| Zielsprache | Dateien |", "|---|---:|"]
    rows.extend(f"| {language} | {counts[language]} |" for language in sorted(LANGUAGES))
    rows.extend([f"| **gesamt** | **{sum(counts.values())}** |", "", ""])
    updated, count = re.subn(r"(?ms)^## Bestand\n.*?(?=^## (?:Geladene )?Quellen\n)",
                             lambda _: "\n".join(rows), text, count=1)
    if count != 1:
        raise ValueError("status inventory section missing")
    path.write_text(updated, encoding="utf-8")


def queue_artifact(state, root, path):
    root = Path(root).resolve()
    path = Path(path)
    if path.is_symlink():
        raise ValueError("artifact must not be a symlink")
    relative = path.resolve(strict=True).relative_to(root)
    if relative.as_posix() != 'STATUS.md' and (not relative.parts or relative.parts[0] not in LANGUAGES):
        raise ValueError("artifact is outside a language directory")
    state.setdefault("ausstehende_veroeffentlichungen", {})[relative.as_posix()] = hashlib.sha256(path.read_bytes()).hexdigest()


def publish_pending(root, state, save, token, *, opener=urllib.request.urlopen, sync=None):
    flush_observer_outbox(state, save)
    pending = state.get("ausstehende_veroeffentlichungen", {})
    if not isinstance(pending, dict):
        raise ValueError("invalid publication queue")
    if not pending and sync is None and not state.get("observer_uncertain_publications"):
        return True
    if not token or not token.strip():
        return False
    root = Path(root).resolve()
    headers = {"Authorization": "Bearer " + token.strip(), "Accept": "application/vnd.github+json",
               "X-GitHub-Api-Version": "2022-11-28", "User-Agent": "abstractions-manager"}
    reconcile_uncertain(state, save, headers, opener)
    success = True
    entries = sorted(list(pending.items()), key=lambda item: item[0] == 'STATUS.md')
    synced = False
    for name, expected in entries:
        try:
            path = root / name
            if path.is_symlink() or path.resolve(strict=True).relative_to(root).as_posix() != name:
                raise ValueError("invalid queued path")
            data = path.read_bytes()
            if hashlib.sha256(data).hexdigest() != expected:
                raise ValueError("queued artifact changed")
            if name == 'STATUS.md' and sync is not None:
                if not success:
                    raise ValueError("artifact publication incomplete")
                revision, counts = sync(root)
                synced = True
                update_status_counts(path, revision, counts)
                data = path.read_bytes()
                expected = hashlib.sha256(data).hexdigest()
                pending[name] = expected
                save(state)
            def lookup(remote_name):
                endpoint = "https://api.github.com/repos/KikiKari/OpenClaw/contents/" + urllib.parse.quote(remote_name, safe="/")
                request = urllib.request.Request(endpoint + "?ref=gateway1-abstractions", headers=headers)
                try:
                    with opener(request, timeout=60) as response:
                        return endpoint, json.load(response)
                except urllib.error.HTTPError as error:
                    if error.code != 404:
                        raise
                    error.close()
                    return endpoint, None

            def same(existing):
                return (isinstance(existing, dict) and existing.get("encoding") == "base64" and
                        base64.b64decode(existing.get("content", "")) == data)

            endpoint, existing = lookup(name)
            if name == 'STATUS.md' and existing is not None and not same(existing):
                sha = existing.get('sha') if isinstance(existing, dict) else None
                if not isinstance(sha, str) or not sha:
                    raise ValueError('missing remote status version')
                body = json.dumps({'message': 'Update abstraction status', 'branch': 'gateway1-abstractions',
                                   'content': base64.b64encode(data).decode('ascii'), 'sha': sha}).encode()
                request = urllib.request.Request(endpoint, data=body, headers=headers, method='PUT')
                mark_uncertain(name, expected, state, save)
                with opener(request, timeout=60) as response:
                    receipt = json.load(response)
                remember_publication(receipt, state, save)
                clear_uncertain(name, state, save)
            elif existing is not None and not same(existing):
                # Independent managers can derive different results for one
                # source. Preserve both without overwriting the remote file.
                candidate = Path(name)
                alternate = (candidate.parent / (candidate.stem + "_" + expected[:12] + candidate.suffix)).as_posix()
                endpoint, existing = lookup(alternate)
                if existing is not None and not same(existing):
                    raise ValueError("remote artifact conflict")
            if existing is None:
                published_name = urllib.parse.unquote(endpoint.split("/contents/", 1)[1])
                body = json.dumps({"message": "Publish script abstraction", "branch": "gateway1-abstractions",
                                   "content": base64.b64encode(data).decode("ascii")}).encode()
                request = urllib.request.Request(endpoint, data=body, headers=headers, method="PUT")
                mark_uncertain(published_name, expected, state, save)
                with opener(request, timeout=60) as response:
                    receipt = json.load(response)
                remember_publication(receipt, state, save)
                clear_uncertain(published_name, state, save)
            del pending[name]
            save(state)
        except (OSError, ValueError, TypeError, KeyError, urllib.error.URLError, subprocess.SubprocessError):
            success = False
    if sync is not None and not synced:
        try:
            sync(root)
        except (OSError, ValueError, subprocess.SubprocessError):
            success = False
    return success
