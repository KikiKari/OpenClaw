"""Prepare authenticated, content-checked Gateway translation jobs."""
from __future__ import annotations

from concurrent.futures import ThreadPoolExecutor

import base64
import hashlib
import importlib.util
import sys
import urllib.parse
import uuid
from pathlib import Path

from github_actions_inbox import api_json, validate_jobs

SCRIPTS = Path("/home/openclaw/.openclaw/workspace/skills/script-abstractions-manager/scripts")


def load_manager():
    if str(SCRIPTS) not in sys.path:
        sys.path.insert(0, str(SCRIPTS))
    spec = importlib.util.spec_from_file_location("gateway_abstractions_manager", SCRIPTS / "ABSTRACTIONS_MANAGER.py")
    if spec is None or spec.loader is None:
        raise RuntimeError("manager unavailable")
    manager = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(manager)
    return manager


class SourceExcluded(ValueError):
    """The exact source was excluded before any node submission."""
    def __init__(self, reason):
        self.reason = reason
        super().__init__("source contains excluded credentials" if reason == "source_contains_credentials" else reason)


def fetch_source(item, token, manager):
    path = urllib.parse.quote(item["source_path"], safe="/")
    query = urllib.parse.urlencode({"ref": item["source_commit"]})
    data = api_json(f"/repos/{item['source_repository']}/contents/{path}?{query}", token)
    if data.get("type") != "file" or data.get("encoding") != "base64":
        raise ValueError("source content unavailable")
    raw = base64.b64decode(data.get("content", ""), validate=False)
    if hashlib.sha256(raw).hexdigest() != item["source_sha256"]:
        raise ValueError("source identity mismatch")
    if manager.QUELLSPRACHEN.get(Path(item["source_path"]).suffix.lower()) != item["source_language"]:
        raise ValueError("source language mismatch")
    from decision_policy import ArtifactEvidence, exclude_credential_source, is_credential_source_excluded, assess_source_exclusion
    from observation_queue import connect
    evidence = ArtifactEvidence(item["source_repository"], item["source_path"], item["source_commit"], item["source_sha256"], "source_contains_credentials")
    if len(raw) > manager.MAX_BYTES:
        large = ArtifactEvidence(evidence.repository, evidence.path, evidence.commit_sha, evidence.content_sha256, "source_too_large")
        with connect() as db:
            assess_source_exclusion(db, large)
        raise SourceExcluded("source_too_large")
    with connect() as db:
        if is_credential_source_excluded(db, evidence):
            raise SourceExcluded("source_contains_credentials")
        if manager.enthaelt_zugangsdaten(raw):
            # Detection follows verification of the exact source bytes.
            exclude_credential_source(db, evidence)
            raise_after_commit = True
        else:
            raise_after_commit = False
    if raise_after_commit:
        raise SourceExcluded("source_contains_credentials")
    try:
        text = raw.decode("utf-8")
    except UnicodeDecodeError:
        invalid = ArtifactEvidence(evidence.repository, evidence.path, evidence.commit_sha, evidence.content_sha256, "source_invalid_utf8")
        with connect() as db:
            assess_source_exclusion(db, invalid)
        raise SourceExcluded("source_invalid_utf8") from None
    if not text.strip():
        empty = ArtifactEvidence(evidence.repository, evidence.path, evidence.commit_sha, evidence.content_sha256, "source_empty")
        with connect() as db:
            assess_source_exclusion(db, empty)
        raise SourceExcluded("source_empty")
    return text


def prepare(manifest, token, transport):
    """Build jobs only for verified sources and device-bound available nodes."""
    validate_jobs(manifest["jobs"], manifest["count"])
    manager = load_manager()
    available = transport.available()
    node_ids = available.get("node_ids")
    if not isinstance(node_ids, dict):
        raise ValueError("node identities unavailable")
    free = manager.node_speicherstatus()
    grouped = {}
    for item in manifest["jobs"]:
        identity = (item["source_repository"], item["source_commit"], item["source_path"],
                    item["source_sha256"], item["source_language"])
        grouped.setdefault(identity, []).append(item)
    jobs = []
    assigned = {}
    # Each immutable source is independently checked before its translations
    # can be assigned. Parallel reads avoid serial repository/API latency.
    def fetch_group(items):
        try:
            return fetch_source(items[0], token, manager), None
        except SourceExcluded as error:
            return None, error
    groups = list(grouped.values())
    if groups:
        with ThreadPoolExecutor(max_workers=min(4, len(groups))) as executor:
            checked = list(executor.map(fetch_group, groups))
    else:
        checked = []
    for items, (text, error) in zip(groups, checked):
        if error is not None:
            for item in items:
                attempt_id = str(uuid.uuid5(uuid.NAMESPACE_URL,
                    f"openclaw-actions:{manifest['run_id']}:{manifest['run_attempt']}:{item['job_id']}"))
                jobs.append({**item, "attempt_id": attempt_id, "excluded_reason": error.reason})
            continue
        permitted = set(manager.zielsprachen_fuer(items[0]["source_language"], text))
        eligible_items = []
        for item in items:
            if item["target_language"] in permitted:
                eligible_items.append(item)
                continue
            from decision_policy import ArtifactEvidence, assess_source_exclusion
            from observation_queue import connect
            evidence = ArtifactEvidence(item["source_repository"], item["source_path"], item["source_commit"], item["source_sha256"], "source_target_ineligible")
            with connect() as db:
                assess_source_exclusion(db, evidence)
            attempt_id = str(uuid.uuid5(uuid.NAMESPACE_URL,
                f"openclaw-actions:{manifest['run_id']}:{manifest['run_attempt']}:{item['job_id']}"))
            jobs.append({**item, "attempt_id": attempt_id, "excluded_reason": "source_target_ineligible"})
        if not eligible_items:
            continue
        choices = ("node1", "node2", "node3", "node4", "node5", "node6")
        eligible = [n for n in choices if available.get(n) is True and isinstance(node_ids.get(n), str)
                    and node_ids[n] and manager.node_hat_reserve(n, node_ids[n], free)]
        if not eligible:
            raise RuntimeError("no verified node has required storage reserve")
        for item in eligible_items:
            # Balance new work only. Persisted attempts retain their original node.
            node = min(eligible, key=lambda n: assigned.get(n, 0))
            assigned[node] = assigned.get(node, 0) + 1
            # Recheck target eligibility for each source-target pair, especially CSS.
            if item["target_language"] not in manager.zielsprachen_fuer(item["source_language"], text):
                raise ValueError("target not eligible for source")
            language = item["target_language"]
            attempt_id = str(uuid.uuid5(uuid.NAMESPACE_URL,
                f"openclaw-actions:{manifest['run_id']}:{manifest['run_attempt']}:{item['job_id']}"))
            job = {"job_id": item["job_id"], "attempt_id": attempt_id, "selected_node": node,
                "selected_device_id": node_ids[node], "source": item["source_path"],
                "source_name": Path(item["source_path"]).name, "source_text": text,
                "source_sha256": item["source_sha256"], "source_language": item["source_language"],
                "target_language": language, "target_description": manager.ZIELSPRACHEN[language]["bezeichnung"],
                "system_prompt": manager.system_anweisung(language),
                "model_settings": {"models": list(manager.MODELLE), "attempts": 2,
                                   "timeout_seconds": 60},
                "markup_hint": manager.markup_hinweis(item["source_language"], language)}
            # Only nodes updated and restarted with v2 may receive a correction.
            if node in {"node2", "node3", "node4", "node6"}:
                from source_contract import propose
                correction = propose(text, item["source_sha256"], item["source_language"])
                if correction:
                    job.update(correction)
            jobs.append(job)
    return jobs
