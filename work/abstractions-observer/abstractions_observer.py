#!/usr/bin/env python3
"""Observe published commits without blocking the abstraction dispatcher."""
from __future__ import annotations

import json
import io
import fcntl
import logging
from logging.handlers import RotatingFileHandler
import os
import re
import sqlite3
import subprocess
import time
import urllib.error
import urllib.parse
import urllib.request
import zipfile
import uuid
from contextlib import closing

from observation_queue import WORKSPACE, connect
from projects_pool_sync import sync_once
from linear_reporter import report as report_to_linear
from github_actions_inbox import discover as discover_actions_requests
from batch_state import register_batch
from actions_batch_service import tick as tick_actions_batch
from source_index import refresh as refresh_source_index, ingest_runner_artifact
import dependabot_monitor as dependabot

TEAM = "team_AHshglW3k9jPfdsJXOGjTwxP"
PROJECTS = {"abstractions": "prj_nvySXM9dof9UKritNCRtClgut7Gz",
            "openclaw": "prj_zLYsKA7IrQhCJLrTl2i9sfn2ueiM"}
MAX_ATTEMPTS = 288
MAX_LOG_BYTES = 20 * 1024 * 1024
FINDING_RULES = (
    ("runner_start_deadline_exceeded", r"runner_start_deadline_exceeded", "high"),
    ("runner_result_deadline_exceeded", r"gateway result not received within runner deadline", "high"),
    ("node_invoke_timeout", r"\bnode invoke timed out\b", "medium"),
    ("session_claim_owned", r"(?=.*source.claim)(?=.*claim.owned)", "low"),
    ("actions_node20_deprecated", r"\bnode\.js 20 is deprecated\b", "medium"),
    ("dependency_vulnerability_critical", r"\bcritical\s+severity\s+vulnerabilit(?:y|ies)\b", "critical"),
    ("provider_usage_limit", r"\b(?:usage limit exceeded|free issue limit|quota exceeded|api key budget limit exceeded)\b", "high"),
    ("provider_rate_limit", r"\b(?:rate limit(?:ed|ing)?|too many requests|http 429)\b", "medium"),
    ("provider_billing_limit", r"\b(?:insufficient (?:credits|funds|balance)|billing (?:limit|quota|hard limit)|payment required|out of (?:credits|balance)|credit balance (?:is )?(?:too low|exhausted))\b", "high"),
    ("dependency_update_required", r"\b(?:node\.js 20 is deprecated|npm (?:warn|warning) deprecated|unsupported engine|please upgrade (?:node|npm)|dependency update required)\b", "medium"),
    ("dependency_vulnerability_moderate", r"\bmoderate\s+severity\s+vulnerabilit(?:y|ies)\b", "medium"),
    ("dependency_vulnerability_high", r"\bhigh\s+severity\s+vulnerabilit(?:y|ies)\b", "high"),
    ("github_authentication", r"\b(?:bad credentials|resource not accessible by integration)\b", "high"),
    ("deployment_failure", r"\b(?:build failed|deployment failed|error: command .* exited)\b", "high"),
    ("npm_install_scripts", r"\b(?:install-scripts|allowscripts)\b", "medium"),
    ("npm_unknown_config", r"\bunknown env config\b", "medium"),
    ("git_submodule_fetch", r"\bfailed to fetch (?:one or more )?git submodules\b", "medium"),
    ("count_publication_concurrent_updates", r"\bcould not publish counts after (?:twelve|12) attempts\b", "high"),
)
SYNC_INTERVAL = 3 * 60 * 60
SYNC_RETRY = 5 * 60
SYNC_LEASE = 35 * 60
LOG = logging.getLogger("abstractions-observer")


def configure_logging():
    level_name = os.environ.get("ABSTRACTIONS_OBSERVER_LOG_LEVEL", "INFO").upper()
    level = {"DEBUG": logging.DEBUG, "INFO": logging.INFO, "WARNING": logging.WARNING,
             "ERROR": logging.ERROR}.get(level_name)
    if level is None:
        raise ValueError("invalid observer log level")
    LOG.setLevel(level)
    if not LOG.handlers:
        directory = WORKSPACE / "logs" / "abstractions-observer"
        directory.mkdir(mode=0o750, parents=True, exist_ok=True)
        handler = RotatingFileHandler(directory / "observer.log", maxBytes=2_000_000, backupCount=3, encoding="utf-8")
        handler.setFormatter(logging.Formatter("%(asctime)s %(levelname)s %(message)s"))
        LOG.addHandler(handler)


def record_run(run_id, status, summary=None):
    """Persist an execution receipt without provider output or credentials."""
    with closing(connect()) as db, db:
        db.execute("CREATE TABLE IF NOT EXISTS observer_runs (run_id TEXT PRIMARY KEY, started_at INTEGER NOT NULL, "
                   "finished_at INTEGER, status TEXT NOT NULL, summary TEXT NOT NULL)")
        now = int(time.time())
        if status == "running":
            db.execute("INSERT INTO observer_runs VALUES (?, ?, NULL, ?, ?)", (run_id, now, status, "{}"))
        else:
            changed = db.execute("UPDATE observer_runs SET finished_at=?,status=?,summary=? WHERE run_id=? AND status='running'",
                                 (now, status, json.dumps(summary or {}, sort_keys=True), run_id)).rowcount
            if changed != 1:
                raise ValueError("observer execution receipt missing")


def reconcile_abandoned_runs():
    """Called only while holding the observer lock; exact end time is unknown."""
    with closing(connect()) as db, db:
        db.execute("CREATE TABLE IF NOT EXISTS observer_runs (run_id TEXT PRIMARY KEY, started_at INTEGER NOT NULL, finished_at INTEGER, status TEXT NOT NULL, summary TEXT NOT NULL)")
        rows=db.execute("SELECT run_id,summary FROM observer_runs WHERE status='running' AND finished_at IS NULL").fetchall()
        for run_id, encoded in rows:
            try:
                summary=json.loads(encoded)
                if not isinstance(summary,dict): summary={}
            except (TypeError,ValueError): summary={}
            summary.update({"recovery":"previous_process_not_running", "observed_at":int(time.time()), "end_time":"unknown", "signal_sender":"unknown"})
            db.execute("UPDATE observer_runs SET status='interrupted',summary=? WHERE run_id=? AND status='running' AND finished_at IS NULL",(json.dumps(summary,sort_keys=True),run_id))
        return len(rows)


def synchronize_if_due():
    """Claim one durable sync slot without holding a DB transaction over Git."""
    now = int(time.time())
    with connect() as db:
        db.execute("CREATE TABLE IF NOT EXISTS observer_tasks ("
                   "name TEXT PRIMARY KEY, next_run INTEGER NOT NULL, "
                   "last_status TEXT NOT NULL, last_result TEXT NOT NULL)")
        db.execute("INSERT OR IGNORE INTO observer_tasks VALUES (?, 0, ?, ?)",
                   ("projects_pool_sync", "pending", "{}"))
        claimed = db.execute("UPDATE observer_tasks SET next_run=?, last_status=? "
                             "WHERE name=? AND next_run<=?",
                             (now + SYNC_LEASE, "running", "projects_pool_sync", now)).rowcount
    if not claimed:
        return "not_due"
    try:
        result = sync_once()
        status, next_run = "succeeded", int(time.time()) + SYNC_INTERVAL
    except (OSError, ValueError, RuntimeError, subprocess.SubprocessError, sqlite3.Error):
        # Never persist Git stderr, credentials, or provider response bodies.
        result, status, next_run = {}, "failed", int(time.time()) + SYNC_RETRY
    with connect() as db:
        db.execute("UPDATE observer_tasks SET next_run=?, last_status=?, last_result=? WHERE name=?",
                   (next_run, status, json.dumps(result, sort_keys=True), "projects_pool_sync"))
    return status


def get_json(url: str, token: str, max_bytes: int = MAX_LOG_BYTES, *, with_raw=False):
    req = urllib.request.Request(url, headers={"Authorization": "Bearer " + token,
        "Accept": "application/json", "User-Agent": "openclaw-abstractions-observer"})
    with urllib.request.urlopen(req, timeout=20) as response:
        data = response.read(max_bytes + 1)
    if len(data) > max_bytes:
        raise ValueError("provider response too large")
    value = json.loads(data)
    return (value, data) if with_raw else value


def log_summary(text: str) -> dict:
    """Keep aggregate diagnostics only; never persist raw provider logs."""
    lines = text.splitlines()
    findings = []
    for code, pattern, priority in FINDING_RULES:
        count = sum(bool(re.search(pattern, line, re.I)) and not
                    (code == "dependency_update_required" and re.search(r"\bnode\.js 20 is deprecated\b", line, re.I))
                    for line in lines)
        if count:
            findings.append({"rule": code, "priority": priority, "count": count})
    return {"lines": len(lines),
            "errors": sum(bool(re.search(r"\b(error|failed|fatal)\b", line, re.I))
                          for line in lines),
            "warnings": sum(bool(re.search(r"\b(warning|warn)\b", line, re.I))
                            for line in lines), "findings": findings}


def github_log(repo: str, run_id: int, token: str, raw_logs=None) -> dict:
    request = urllib.request.Request(
        f"https://api.github.com/repos/{repo}/actions/runs/{run_id}/logs",
        headers={"Authorization": "Bearer " + token, "Accept": "application/vnd.github+json",
                 "User-Agent": "openclaw-abstractions-observer"})
    with urllib.request.urlopen(request, timeout=30) as response:
        data = response.read(MAX_LOG_BYTES + 1)
    if len(data) > MAX_LOG_BYTES:
        raise ValueError("log archive too large")
    if raw_logs is not None:
        raw_logs.append((f"github-actions-{run_id}.zip", data, "application/zip"))
    summary = {"lines": 0, "errors": 0, "warnings": 0, "findings": []}
    with zipfile.ZipFile(io.BytesIO(data)) as archive:
        if sum(item.file_size for item in archive.infolist()) > MAX_LOG_BYTES:
            raise ValueError("uncompressed logs too large")
        for item in archive.infolist():
            if item.is_dir():
                continue
            counts = log_summary(archive.read(item).decode("utf-8", errors="replace"))
            for key in ("lines", "errors", "warnings"):
                summary[key] += counts[key]
            for finding in counts["findings"]:
                previous = next((x for x in summary["findings"] if x["rule"] == finding["rule"]), None)
                if previous is None:
                    summary["findings"].append(finding)
                else:
                    previous["count"] += finding["count"]
    return summary


def vercel_log(deployment_id: str, token: str, raw_logs=None, *, repo=None, sha=None, project=None, state=None) -> dict:
    query = urllib.parse.urlencode({"teamId": TEAM, "follow": 0, "limit": -1, "direction": "forward"})
    value, data = get_json("https://api.vercel.com/v3/deployments/" +
                           urllib.parse.quote(deployment_id, safe="") + "/events?" + query,
                           token, with_raw=True)
    if raw_logs is not None:
        raw_logs.append((f"vercel-deployment-{deployment_id}.json", data, "application/json"))
    if not isinstance(value, (list, dict)) or (isinstance(value, dict) and not isinstance(value.get("events"), list)):
        raise ValueError("invalid Vercel event response")
    events = value if isinstance(value, list) else value["events"]
    counts = {"events": len(events), "errors": 0, "warnings": 0}
    texts = []
    for event in events:
        level = str(event.get("type", "")).lower()
        text = str((event.get("payload") or {}).get("text", ""))
        texts.append(text)
        counts["errors"] += int(level == "error" or bool(re.search(r"\b(error|failed|fatal)\b", text, re.I)))
        counts["warnings"] += int(level in {"warning", "warn"} or bool(re.search(r"\b(warning|warn)\b", text, re.I)))
    counts["possibly_incomplete"] = False
    counts["findings"] = log_summary("\n".join(texts))["findings"]
    if not events:
        counts["findings"].append({"rule": "vercel_build_events_empty", "priority": "low", "count": 1})
    # Only the inspected immutable preview snapshot is exempt from issue creation.
    if (repo == "KikiKari/OpenClaw" and sha == "c03a134ec894c321af5709a045be588d5c557e00"
            and project == "abstractions" and state == "READY"):
        counts["findings"] = [x for x in counts["findings"] if x["rule"] != "git_submodule_fetch"]
        counts["known_submodule_warning_ignored"] = True
    return counts


def examine(repo: str, sha: str, github_token: str, vercel_token: str, raw_logs=None):
    if not github_token or not vercel_token:
        return {"status": "credentials_missing"}
    runs = []
    for page in range(1, 11):
        runs_url = ("https://api.github.com/repos/" + repo + "/actions/runs?" +
                    urllib.parse.urlencode({"head_sha": sha, "per_page": 100, "page": page}))
        batch = get_json(runs_url, github_token).get("workflow_runs", [])
        runs.extend(batch)
        if len(batch) < 100:
            break
    github = [{"id": r.get("id"), "status": r.get("status"),
               "conclusion": r.get("conclusion"), "workflow_id": r.get("workflow_id"), "created_at": r.get("created_at"), "url": r.get("html_url")}
              for r in runs if r.get("head_sha") == sha]
    status_url = "https://api.github.com/repos/" + repo + "/commits/" + sha + "/status?per_page=100"
    combined = get_json(status_url, github_token)
    commit_statuses = []
    for item in combined.get("statuses", []):
        context = item.get("context")
        if not isinstance(context, str) or not context.startswith("Vercel – "):
            continue
        description = str(item.get("description") or "")
        kind = "rate_limited" if re.search(r"\brate limit(?:ed|ing)?\b", description, re.I) else "other"
        commit_statuses.append({"context": context, "state": item.get("state"), "kind": kind})
    for run in github:
        if run["status"] == "completed" and isinstance(run["id"], int):
            try:
                run["log"] = github_log(repo, run["id"], github_token, raw_logs)
            except urllib.error.HTTPError as error:
                if error.code in (404, 410):
                    run["log"] = {"status": "unavailable", "http_status": error.code,
                                  "findings": [{"rule": "github_actions_log_unavailable", "priority": "medium", "count": 1}]}
                else:
                    run["log"] = {"status": "unavailable", "http_status": error.code}
            except (urllib.error.URLError, OSError, ValueError, zipfile.BadZipFile):
                run["log"] = {"status": "unavailable"}
    deploys = []
    if repo.startswith("KikiKari/"):
        until = None
        for _ in range(20):
            params = {"teamId": TEAM, "sha": sha, "limit": 100}
            if until is not None:
                params["until"] = until
            page = get_json("https://api.vercel.com/v7/deployments?" + urllib.parse.urlencode(params), vercel_token)
            for d in page.get("deployments", []):
                meta = d.get("meta") or {}
                if (meta.get("githubCommitSha") == sha and
                    meta.get("githubRepo") == repo.split("/", 1)[1] and
                    meta.get("githubOrg") == "KikiKari"):
                    deploys.append({"project": d.get("name"), "id": d.get("uid"),
                                    "state": d.get("state"), "target": d.get("target")})
            next_until = (page.get("pagination") or {}).get("next")
            if not next_until or next_until == until:
                break
            until = next_until
        for deployment in deploys:
            if deployment["state"] in {"READY", "ERROR", "CANCELED"} and deployment["id"]:
                try:
                    deployment["log"] = vercel_log(deployment["id"], vercel_token, raw_logs, repo=repo, sha=sha, project=deployment["project"], state=deployment["state"])
                except (urllib.error.URLError, OSError, ValueError, TypeError):
                    deployment["log"] = {"status": "unavailable"}
    return {"status": "observed", "github_actions": github, "vercel_deployments": deploys,
            "commit_statuses": commit_statuses}


def run_once():
    github_token = os.environ.get("GITHUB_TOKEN") or os.environ.get("GH_TOKEN") or os.environ.get("GH_ACCESS_TOKEN", "")
    vercel_token = os.environ.get("VERCEL_KEY") or os.environ.get("VERCEL_CODEX", "")
    requests = []
    errors = []
    try:
        from vercel_runtime import collect as collect_runtime
        runtime = collect_runtime("abstractions", vercel_token)
        runtime_findings = []
        if runtime.get("retention_limited"):
            runtime_findings.append({"rule": "vercel_runtime_retention_limited", "priority": "low", "count": 1})
        if runtime.get("status") != "ok":
            state = {"credentials_missing": "vercel_runtime_credentials_missing", "invalid_response": "vercel_runtime_invalid_response"}.get(runtime.get("status"), "vercel_runtime_unavailable")
            errors.append(state)
            runtime_findings.append({"rule": state, "priority": "high", "count": 1})
        if runtime.get("partial"):
            errors.append("vercel_runtime_partial")
            runtime_findings.append({"rule": "vercel_runtime_partial", "priority": "high", "count": 1})
        if runtime.get("truncated"):
            runtime_findings.append({"rule": "vercel_runtime_truncated", "priority": "medium", "count": 1})
        if runtime.get("levels", {}).get("error", 0) or runtime.get("levels", {}).get("fatal", 0):
            runtime_findings.append({"rule": "vercel_runtime_error", "priority": "high", "count": runtime["levels"].get("error", 0) + runtime["levels"].get("fatal", 0)})
        if runtime_findings:
            report_to_linear("KikiKari/OpenClaw", "vercel-runtime", {"vercel_deployments": [{"id": "runtime:abstractions", "project": "abstractions", "log": {"findings": runtime_findings}}]})
        LOG.info("Vercel-Runtime: status=%s retention_limited=%s", runtime.get("status"), runtime.get("retention_limited", False))
    except (urllib.error.URLError, OSError, ValueError, TypeError, sqlite3.Error):
        errors.append("vercel_runtime_unavailable")
        LOG.warning("Vercel-Runtime-Abfrage nicht abgeschlossen")
    try:
        from linear_reporter import index_linear_issues
        index = index_linear_issues()
        LOG.info("Linear-Katalog: %d Issues indiziert", index["issues"])
    except (urllib.error.URLError, OSError, ValueError, KeyError, TypeError, sqlite3.Error):
        errors.append("linear_issue_index")
        LOG.warning("Linear-Issue-Katalog unvollständig")
    try:
        from linear_reporter import monitor_triage
        summary = monitor_triage()
        LOG.info("Linear-Triage: %d Issues in %d Gruppen", summary["issues"], summary["groups"])
    except (urllib.error.URLError, OSError, ValueError, KeyError, TypeError, sqlite3.Error):
        errors.append("linear_triage_monitor")
        LOG.warning("Linear-Triage nicht verfügbar")
    try:
        import linear_reporter, linear_run_triage
        consolidation = linear_run_triage.process(linear_reporter)
        linear_reporter.archive_confirmed_action_summaries()
        LOG.info("Actions-Triage: %d Gruppen, %d Einzelbefunde archiviert", consolidation["groups"], consolidation["archived"])
        if consolidation.get("pending"):
            errors.append("linear_run_triage_pending")
            LOG.warning("Actions-Triage: %d Laufgruppen bleiben zur Wiederaufnahme offen", len(consolidation["pending"]))
    except (urllib.error.URLError, OSError, ValueError, KeyError, TypeError, sqlite3.Error):
        errors.append("linear_run_triage_pending")
        LOG.warning("Actions-Triage offen")
    try:
        import manager_validation_monitor
        events = manager_validation_monitor.scan(WORKSPACE / "logs" / "abstractions-manager" / "manager.log")
        transport_events = manager_validation_monitor.scan_transport(WORKSPACE / "logs" / "abstractions-manager" / "manager.log")
        for event in transport_events:
            scope = '/'.join((event['node'], event.get('provider', 'unspecified'), event.get('model', event['language']), event['rule']))
            dependabot.health('manager_transport', scope, event['rule'], event.get('http_status'))
        if events:
            for event in events:
                event["priority"] = "high" if event["rule"] == "validation_tool_unavailable" else "medium"
            report_to_linear("KikiKari/OpenClaw", "manager-validation", {"manager_validation_events": events})
    except FileNotFoundError:
        pass  # The manager may not have run yet; missing logs do not imply success.
    except (urllib.error.URLError, OSError, ValueError, KeyError, TypeError, sqlite3.Error):
        errors.append("manager_validation_monitor")
        LOG.warning("Manager-Sprachpruefung nicht vollstaendig ausgewertet")
    for repository in dependabot.REPOSITORIES:
        try:
            alerts = dependabot.fetch(repository, github_token)
            dependabot.save(repository, alerts)
            dependabot.health("github_dependabot", repository, "ok")
            # Low and unknown severities remain in management without automatic issues.
            actionable = [a for a in alerts if a["severity"] in {"critical", "high", "medium"}]
            if actionable:
                try:
                    report_to_linear(repository, "dependabot", {"dependabot_alerts": actionable})
                    dependabot.health("linear", "dependabot:" + repository, "ok")
                except (urllib.error.URLError, OSError, ValueError, KeyError, TypeError) as error:
                    state, code = dependabot.classify(error)
                    dependabot.health("linear", "dependabot:" + repository, state, code)
                    errors.append("linear_report")
        except (urllib.error.URLError, OSError, ValueError, KeyError, TypeError) as error:
            state, code = dependabot.classify(error)
            dependabot.health("github_dependabot", repository, state, code)
            errors.append("dependabot_api")
            LOG.warning("Dependabot-Abfrage %s: %s", repository, state)
    try:
        with connect() as db:
            dependabot.init(db)
            batch_health = db.execute("SELECT scope,state,priority FROM provider_health WHERE provider='gateway_batch' AND updated_at>=?", (int(time.time())-10800,)).fetchall()
        batch_events=[]
        for scope, state, priority in batch_health:
            parts=scope.split('/')
            if state not in {'node_pending_no_eligible_target', 'node_pending_rebalance_unavailable'} or len(parts)!=2 or not all(x.isdigit() for x in parts): continue
            batch_events.append({"id":scope,"url":"https://github.com/KikiKari/Projects/actions/runs/"+parts[0],"rule":state,"priority":{1:"critical",2:"high",3:"medium",4:"low"}.get(priority,"medium")})
        if batch_events:
            report_to_linear("KikiKari/Projects", "gateway-batch", {"gateway_batch_events":batch_events})
    except (sqlite3.Error,OSError,ValueError,TypeError,urllib.error.URLError):
        errors.append("gateway_batch_health_reporting")
        LOG.warning("Gateway-Batch-Gesundheit nicht vollstaendig berichtet")
    try:
        with connect() as db:
            dependabot.init(db)
            billing = db.execute("SELECT 1 FROM provider_health WHERE provider='gateway_worker' AND state='provider_billing' AND updated_at>=? LIMIT 1",(int(time.time())-10800,)).fetchone()
        if billing:
            import openrouter_credit_monitor
            state=openrouter_credit_monitor.check(os.environ.get('OPENROUTER_API_KEY',''))
            dependabot.health('gateway_provider_credit','openrouter-gateway',state)
            if state != 'ok':
                report_to_linear('KikiKari/OpenClaw','gateway-provider',{'provider_credit_events':[{'rule':state,'priority':'high' if state=='provider_gateway_credit_exhausted' else 'medium'}]})
    except (sqlite3.Error,OSError,ValueError,TypeError,urllib.error.URLError):
        errors.append('provider_gateway_credit_check_unavailable')
        LOG.warning('Gateway-Provider-Guthabenstatus nicht vollstaendig berichtet')
    # The 15-minute watchdog contributes only fresh, sanitized run findings.
    try:
        with connect() as db:
            dependabot.init(db)
            watchdog = db.execute("SELECT scope,state,priority FROM provider_health WHERE provider='actions_watchdog' AND updated_at>=?", (int(time.time())-1800,)).fetchall()
        states = {'workflow_queue_wait_long','workflow_source_preparation_slow','workflow_gateway_result_wait_long','watchdog_job_inspection_unavailable','workflow_queue_delay_exceeded','workflow_run_age_exceeded','workflow_job_timeout_exceeded','cancel_failed'}
        for scope, reason, priority in watchdog:
            if scope == 'global' and reason in {'watchdog_github_auth_unavailable','watchdog_github_response_invalid','watchdog_pagination_incomplete','watchdog_unavailable'}:
                errors.append(reason)
                report_to_linear('KikiKari/Projects', 'actions-watchdog', {'watchdog_events': [{'id': 'watchdog', 'rule': reason, 'priority': 'high'}]})
                continue
            if reason not in states or not scope.isdigit(): continue
            event = {"id": scope, "reason": reason, "priority": {1:"critical",2:"high",3:"medium",4:"low"}.get(priority,"medium"), "url":"https://github.com/KikiKari/Projects/actions/runs/"+scope}
            report_to_linear("KikiKari/Projects", "actions-watchdog", {"observer_events":[event]})
    except (sqlite3.Error, OSError, ValueError, TypeError, urllib.error.URLError):
        errors.append("actions_watchdog_reporting")
    # Definitive worker failures are tracked separately from transient API states.
    try:
        with connect() as db:
            dependabot.init(db)
            worker_events = db.execute("SELECT scope,state,priority FROM provider_health WHERE provider IN ('gateway_worker','gateway_worker_diagnostics')").fetchall()
        actionable = {'source_correction_unsupported', 'source_correction_source_hash_mismatch', 'source_correction_corrected_hash_mismatch', 'source_correction_rejected', 'source_empty', 'source_contains_credentials', 'source_too_large', 'source_invalid_utf8', 'source_target_ineligible', 'provider_response_too_large', 'provider_invalid_json', 'provider_missing_fields', 'provider_incomplete_finish', 'provider_empty_content', "provider_invalid_response", "provider_multiple_failures", "provider_billing", "provider_authentication",
                      "provider_permission", "provider_invalid_request", "worker_invalid_job",
                      "worker_node_mismatch", "worker_credential_missing", "worker_invalid_settings",
                      "worker_invalid_response", "worker_installed_diagnostics_mismatch",
                      "worker_loaded_diagnostics_unverified"}
        for scope, reason, priority in worker_events:
            parts = scope.split('/')
            if reason not in actionable or len(parts) != 3 or not parts[0].isdigit() or not parts[1].isdigit():
                continue
            event = {"id": scope, "reason": reason, "priority": {1: "critical", 2: "high", 3: "medium", 4: "low"}.get(priority, "medium"),
                     "url": "https://github.com/KikiKari/Projects/actions/runs/" + parts[0]}
            try:
                report_to_linear("KikiKari/Projects", "gateway-batch", {"observer_events": [event]})
                dependabot.health("linear", "worker:" + scope, "ok")
            except (urllib.error.URLError, OSError, ValueError, KeyError, TypeError) as error:
                state, code = dependabot.classify(error)
                dependabot.health("linear", "worker:" + scope, state, code)
                errors.append("linear_report")
    except (sqlite3.Error, OSError, ValueError, TypeError):
        errors.append("worker_event_reporting")
    try:
        requests = discover_actions_requests(github_token)
        registered = sum(1 for request in requests if register_batch(request))
        LOG.info("Projects-Auftraege neu vorgemerkt: %d", registered)
    except (urllib.error.URLError, OSError, ValueError, KeyError, TypeError, sqlite3.Error, zipfile.BadZipFile) as error:
        errors.append("actions_discovery")
        state, code = dependabot.classify(error)
        dependabot.health("github_actions", "discovery", state, code)
        LOG.warning("Projects-Auftragsabfrage nicht verfuegbar (%s)", type(error).__name__)
    try:
        index_summary = refresh_source_index()
        LOG.info("Quellenindex aktualisiert: %s", index_summary)
    except (OSError, RuntimeError, ValueError, subprocess.SubprocessError) as error:
        errors.append("source_index")
        LOG.warning("Quellenindex nicht aktualisiert (%s)", type(error).__name__)
    index_requests = list(requests)
    # Direct Actions runs publish a source index without a Gateway request.
    # Discover their trusted workflow identities independently of dispatch.
    try:
        import calendar
        import github_actions_inbox as inbox
        payload = inbox.api_json(f"/repos/{inbox.REPOSITORY}/actions/workflows/{inbox.WORKFLOW_ID}/runs?per_page=100", github_token)
        known = {(item["run_id"], item["run_attempt"]) for item in requests}
        for run in payload.get("workflow_runs", []):
            run_id, attempt, sha = run.get("id"), run.get("run_attempt"), run.get("head_sha")
            try:
                created = calendar.timegm(time.strptime(run.get("created_at", ""), "%Y-%m-%dT%H:%M:%SZ"))
            except (TypeError, ValueError):
                continue
            if (run.get("workflow_id") != inbox.WORKFLOW_ID or run.get("head_branch") != "main"
                    or (run.get("head_repository") or {}).get("full_name", "").lower() != inbox.REPOSITORY.lower()
                    or run.get("event") not in {"schedule", "workflow_dispatch"}
                    or run.get("status") not in {"in_progress", "completed"}
                    or type(run_id) is not int or type(attempt) is not int
                    or not isinstance(sha, str) or not re.fullmatch(r"[0-9a-f]{40}", sha)
                    or (run_id, attempt) in known or created < time.time() - 2 * 86400):
                continue
            target = WORKSPACE / "db" / f"abstractions-index-comparison-{run_id}-{attempt}.json"
            if target.exists():
                continue
            index_requests.append({"run_id": run_id, "run_attempt": attempt, "workflow_sha": sha})
    except (OSError, ValueError, KeyError, TypeError, urllib.error.URLError):
        errors.append("runner_index_discovery")
        LOG.warning("Runner-Index-Suche nicht abgeschlossen")
    for request in index_requests:
        try:
            LOG.info("Runner-Index %s: %s", request["run_id"], ingest_runner_artifact(request, github_token))
        except (OSError, ValueError, KeyError, TypeError, urllib.error.URLError, zipfile.BadZipFile) as error:
            errors.append("runner_index")
            LOG.warning("Runner-Index nicht abgeglichen (%s)", type(error).__name__)
    sync_status = synchronize_if_due()
    if sync_status == "failed":
        errors.append("projects_sync")
        LOG.warning("Projects-Abgleich nicht abgeschlossen")
    now = int(time.time())
    with connect() as db:
        rows = db.execute("SELECT repository,commit_sha,branch,attempts FROM publications "
                          "WHERE status != 'complete' AND next_check <= ? ORDER BY created_at LIMIT 20", (now,)).fetchall()
    for repo, sha, branch, attempts in rows:
        raw_logs = []
        priority = None
        provider_retry_after = 0
        try:
            result = examine(repo, sha, github_token, vercel_token, raw_logs if priority == 2 else None)
            if result.get("status") == "credentials_missing":
                errors.append("publication_credentials_missing")
                dependabot.health("publication_api", repo, "credentials_missing")
            actions = result.get("github_actions", [])
            deployments = result.get("vercel_deployments", [])
            commit_statuses = result.get("commit_statuses", [])
            actions_done = bool(actions) and all(x.get("status") == "completed" for x in actions)
            deployment_done = True
            if repo == "KikiKari/OpenClaw":
                deployment_done = bool(deployments) and all(
                    x.get("state") in {"READY", "ERROR", "CANCELED"} for x in deployments)
            failed = any(x.get("status") == "completed" and x.get("conclusion") != "success"
                         for x in actions) or any(
                             x.get("state") in {"ERROR", "CANCELED"} for x in deployments)
            if any(s.get("kind") == "rate_limited" and s.get("state") in {"failure", "error"}
                   for s in commit_statuses):
                status = "deployment_rate_limited"
            elif failed:
                status = "failure_observed"
            elif actions_done and deployment_done:
                status = "terminal_observed"
            else:
                status = result.get("status", "pending")
        except urllib.error.HTTPError as error:
            remaining = error.headers.get("x-ratelimit-remaining", "") if error.headers else ""
            if error.code == 429 or (error.code == 403 and remaining == "0"):
                status = "api_rate_limited"
                retry = error.headers.get("retry-after", "") if error.headers else ""
                reset = error.headers.get("x-ratelimit-reset", "") if error.headers else ""
                if retry.isdigit():
                    provider_retry_after = min(int(retry), 86400)
                elif reset.isdigit():
                    provider_retry_after = min(max(0, int(reset) - int(time.time())), 86400)
                else:
                    provider_retry_after = 3600
            elif error.code == 402:
                status = "api_payment_required"
                provider_retry_after = 86400
            elif error.code in (401, 403):
                status = "api_permission_denied"
                provider_retry_after = 3600
            else:
                status = "api_error"
            result = {"status": status, "http_status": error.code}
            errors.append("publication_api")
            dependabot.health("publication_api", repo, status, error.code)
            LOG.warning("Veröffentlichungsprüfung: %s (HTTP %d)", status, error.code)
        except (urllib.error.URLError, OSError, ValueError, KeyError, TypeError):
            result, status = {"status": "api_error"}, "api_error"
            errors.append("publication_api")
            dependabot.health("publication_api", repo, "transport_error")
            LOG.warning("Veröffentlichungsprüfung nicht verfügbar")
        if result.get("status") == "observed":
            try:
                result["linear_report"] = report_to_linear(repo, sha, result, raw_logs, priority)
                dependabot.health("linear", repo, "ok")
            except (urllib.error.URLError, OSError, ValueError, KeyError, TypeError) as error:
                # A lost response is reconciled by the marker on the next pass.
                result["linear_report"] = "retry_pending"
                errors.append("linear_report")
                reason = str(error) if isinstance(error, ValueError) and str(error) in {
                    "linear_usage_limit", "linear_rate_limit", "linear_invalid_input", "linear_permission", "linear_unknown"} else type(error).__name__
                state, code = dependabot.classify(error)
                dependabot.health("linear", repo, state, code)
                LOG.warning("Linear-Meldung offen (%s)", reason)
        attempts += 1
        if attempts >= MAX_ATTEMPTS and status != "complete":
            status = "unresolved"
        retry_at = int(time.time()) + (86400 if status == "unresolved" else max(300, provider_retry_after))
        # Do not hold a SQLite write lock while waiting on provider APIs.
        with connect() as db:
            db.execute("UPDATE publications SET attempts=?,updated_at=?,next_check=?,status=?,summary=? "
                       "WHERE repository=? AND commit_sha=?", (attempts, int(time.time()), retry_at,
                       status, json.dumps(result, sort_keys=True), repo, sha))
    LOG.info("Observer: %d Eintraege bearbeitet", len(rows))
    try:
        import linear_reporter
        if linear_reporter._summary_run:
            linear_reporter.flush_pending_summaries()
    except (urllib.error.URLError, OSError, ValueError, KeyError, TypeError, sqlite3.Error):
        errors.append("linear_triage_summary")
        LOG.warning("Linear-Sammeltriage offen")
    try:
        if linear_reporter._summary_run:
            linear_reporter.flush_pending_individual()
    except (urllib.error.URLError, OSError, ValueError, KeyError, TypeError, sqlite3.Error) as error:
        action_delivery_errors = {
            'action summary readback mismatch': 'linear_action_summary_readback_mismatch',
            'action summary event content mismatch': 'linear_action_summary_content_mismatch',
            'action summary identity or state mismatch': 'linear_action_summary_state_mismatch',
            'action summary changed before update': 'linear_action_summary_changed',
        }
        state = action_delivery_errors.get(str(error), 'linear_report')
        errors.append(state)
        LOG.warning("Linear-Zustellung offen: %s", state)
    batch_result = advance_actions_batches(requests, github_token)
    if batch_result and (batch_result.get("failed") or batch_result.get("pending")):
        errors.append("actions_batch_incomplete")
    return {"requests": len(requests), "publications": len(rows), "errors": sorted(set(errors))}


def advance_actions_batches(requests, github_token, *, deadline_seconds=7200,
                            clock=time.monotonic, sleep=time.sleep):
    """Drive v2 batches after publication checks, within one cron time budget."""
    active = {(item["run_id"], item["run_attempt"]): item for item in requests
              if "runner_public_key" in item}
    failed = 0
    if not active:
        return {"failed": 0, "pending": 0}
    deadline, rediscover_at = clock() + deadline_seconds, clock() + 120
    while active and clock() < deadline:
        for key, request in list(active.items()):
            try:
                outcome = tick_actions_batch(request, github_token)
                if outcome == "delivered":
                    del active[key]
                    LOG.info("Projects-Auftrag %s/%s: Ergebnis bereit", *key)
            except (OSError, ValueError, KeyError, TypeError, RuntimeError, sqlite3.Error,
                    subprocess.SubprocessError, urllib.error.URLError) as error:
                # Retry on the next scheduled observer run. No provider body or
                # credentials are written to the agent log.
                del active[key]
                failed += 1
                LOG.warning("Projects-Auftrag %s/%s: Verarbeitung offen (%s)", *key, type(error).__name__)
        if active and clock() >= rediscover_at:
            try:
                current = {(x["run_id"], x["run_attempt"]) for x in discover_actions_requests(github_token)}
                active = {key: value for key, value in active.items() if key in current}
            except (urllib.error.URLError, OSError, ValueError, KeyError, TypeError, zipfile.BadZipFile):
                # Do not submit further jobs while the run's state is unknown.
                return {"failed": failed + 1, "pending": len(active)}
            rediscover_at = clock() + 120
        if active:
            sleep(5)
    return {"failed": failed, "pending": len(active)}


def main():
    configure_logging()
    lock_path = WORKSPACE / "db" / "abstractions-observer.lock"
    lock_path.parent.mkdir(parents=True, exist_ok=True)
    with lock_path.open("a") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            LOG.info("Observer bereits aktiv; weiterer Lauf uebersprungen")
            print(json.dumps({"status": "skipped", "reason": "already_running"}), flush=True)
            return
        recovered = reconcile_abandoned_runs()
        if recovered:
            LOG.warning("Observer: %d verwaiste Laufbelege als unterbrochen markiert", recovered)
        run_id = str(uuid.uuid4())
        record_run(run_id, "running")
        LOG.info("Observer-Lauf gestartet id=%s", run_id)
        try:
            import linear_reporter
            linear_reporter.begin_summary(run_id)
            summary = run_once()
            status = "partial" if summary["errors"] else "completed"
            record_run(run_id, status, summary)
            LOG.info("Observer-Lauf beendet id=%s status=%s", run_id, status)
            print(json.dumps({"run_id": run_id, "status": status}), flush=True)
        except Exception as error:
            record_run(run_id, "failed", {"error_type": type(error).__name__})
            LOG.error("Observer-Lauf fehlgeschlagen id=%s error=%s", run_id, type(error).__name__)
            print(json.dumps({"run_id": run_id, "status": "failed"}), flush=True)
            raise
        finally:
            linear_reporter.begin_summary(None)


if __name__ == "__main__":
    main()
