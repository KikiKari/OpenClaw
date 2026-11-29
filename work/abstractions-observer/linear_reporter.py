"""Route bounded observer findings to project issues."""
from __future__ import annotations

import hashlib
import datetime
import json
import os
import re
import time
import urllib.request
import urllib.error
import uuid

API_URL = "https://api.linear.app/graphql"


def graphql(query, variables):
    token = (os.environ.get("LINEAR_API") or os.environ.get("LINEAR_OPENCLAW_API")
             or os.environ.get("LINEAR_API_ALT") or "").strip()
    if not token:
        raise ValueError("Linear credential unavailable")
    request = urllib.request.Request(API_URL, data=json.dumps({"query": query, "variables": variables}).encode(),
        headers={"Authorization": token, "Content-Type": "application/json", "User-Agent": "abstractions-observer"})
    try:
        with urllib.request.urlopen(request, timeout=20) as response:
            data = json.load(response)
    except urllib.error.HTTPError as error:
        # Linear can send GraphQL errors with a non-2xx HTTP status.
        # Inspect only a bounded body and never log or persist it.
        try:
            payload = json.loads(error.read(65536))
        except (ValueError, OSError):
            raise error
        finally:
            error.close()
        if not isinstance(payload, dict) or not payload.get("errors"):
            raise error
        data = payload
    if data.get("errors") or not isinstance(data.get("data"), dict):
        errors = data.get("errors") or []
        error = errors[0] if errors else {}
        code = str((error.get("extensions") or {}).get("code", "unknown")).upper()
        message = str(error.get("message") or "").lower()
        if "usage limit exceeded" in message or "free issue limit" in message:
            reason = "usage_limit"
        elif "rate limit" in message or "RATELIMIT" in code.replace("_", ""):
            reason = "rate_limit"
        elif code == "INVALID_INPUT":
            reason = "invalid_input"
        elif code in {"FORBIDDEN", "UNAUTHENTICATED"}:
            reason = "permission"
        else:
            reason = "unknown"
        raise ValueError("linear_" + reason)
    return data["data"]


def upload_raw_log(name, content, mime):
    mutation = """mutation($type: String!, $name: String!, $size: Int!) {
      fileUpload(contentType: $type, filename: $name, size: $size, makePublic: false) {
        success uploadFile { uploadUrl assetUrl headers { key value } }
      }
    }"""
    data = graphql(mutation, {"type": mime, "name": name, "size": len(content)})
    upload = data.get("fileUpload") or {}
    if not upload.get("success") or not upload.get("uploadFile"):
        raise ValueError("Linear upload unavailable")
    info = upload["uploadFile"]
    headers = {h["key"]: h["value"] for h in info.get("headers", [])}
    headers["Content-Type"] = mime
    req = urllib.request.Request(info["uploadUrl"], data=content, headers=headers, method="PUT")
    with urllib.request.urlopen(req, timeout=60) as response:
        if not 200 <= response.status < 300:
            raise ValueError("Linear upload failed")
    return info["assetUrl"]


TEAM_ID = "da801f77-5ed3-4b38-9916-2e0257a17628"
PROJECT_IDS = {
    "abstractions": "99cdd161-070c-4d7f-983a-3d56a700dfe4",
    "openclaw": "433ed454-6fa6-4980-b3d7-2521dd8e7801",
    "amd-gateway": "433ed454-6fa6-4980-b3d7-2521dd8e7801",
    "arm-gateway": "20cb5c51-64a3-46a1-86e5-ab003d974895",
    "abstraction-manager": "99cdd161-070c-4d7f-983a-3d56a700dfe4",
    "onboarding and project pages": "00015049-162b-49f3-adf4-d50f26b25893",
    "tiktok live companion": "501de42c-ccb0-4470-9226-4e93c4301fce",
    "weather-check": "1c56b055-739e-4d89-9918-5201c4f6355e",
    "vision-check": "69830ec9-5584-4ca9-b9be-36e83daa9d2f",
    "tiktok-live-companion": "501de42c-ccb0-4470-9226-4e93c4301fce",
    "tiktok-monitor": "d7fb91aa-cab1-46d8-909d-e6c6f69e6124",
    "telegram-monitor": "070706d6-36db-4b1b-9216-9c3b31aa74f5",
    "mcp-server-monitor": "7b6eea94-4a20-4251-bb46-fba7779b8006",
    "produkt-landingpage-3bb41d0a": "00015049-162b-49f3-adf4-d50f26b25893",
    "development-ops": "978989e4-2571-46fb-af6e-61cca88d5a64",
    "sonstiges": "e56dc0fb-b1fb-471a-b004-ada5efe6fb93",
}
NAMESPACE = uuid.UUID("b9af37c8-2328-4ccb-9739-589fa4384e38")


def stable_id(key):
    """Linear accepts UUIDv4; derive its bytes deterministically for retries."""
    return str(uuid.UUID(bytes=hashlib.sha256(NAMESPACE.bytes + key.encode()).digest()[:16], version=4))


def project_for(record):
    rule = record.get("rule", "")
    if rule.startswith("dependabot_"):
        return PROJECT_IDS["sonstiges"]
    if rule == "vercel_deployment_rate_limited":
        return PROJECT_IDS.get(str(record.get("project") or "").lower(), PROJECT_IDS["sonstiges"])
    if rule in {"npm_unknown_config", "npm_install_scripts"}:
        return PROJECT_IDS["sonstiges"]
    if rule == "git_submodule_fetch":
        return PROJECT_IDS["openclaw"]
    return PROJECT_IDS.get(str(record.get("project") or "").lower(), PROJECT_IDS["abstractions"])


def matching_issue(project_id, marker, title, evidence_url=None):
    """Read archived and active issues, including duplicate/canceled/completed states."""
    query = """query($filter: IssueFilter!, $after: String) {
      issues(filter: $filter, first: 100, after: $after, includeArchived: true) {
        nodes { id identifier title description url state { name type } }
        pageInfo { hasNextPage endCursor }
      }
    }"""
    filt = {"project": {"id": {"eq": project_id}}, "or": [
        {"description": {"contains": marker}}, {"title": {"eq": title}}]}
    if evidence_url:
        filt["or"].append({"description": {"contains": evidence_url}})
    cursor = None
    while True:
        data = graphql(query, {"filter": filt, "after": cursor})["issues"]
        for issue in data["nodes"]:
            description = issue.get("description") or ""
            if marker in description or issue.get("title") == title or (evidence_url and evidence_url in description):
                return issue
        page = data["pageInfo"]
        if not page["hasNextPage"]:
            return None
        if not page["endCursor"] or page["endCursor"] == cursor:
            raise ValueError("invalid Linear pagination")
        cursor = page["endCursor"]



def index_linear_issues():
    """Index metadata and catalog-code mentions across all readable Linear issues.

    Descriptions are untrusted input and are never stored or executed. A scan
    resumes after a failed page; existing rows are retained if a scan fails.
    """
    from observation_queue import connect
    import provider_catalog
    with connect() as db:
        provider_catalog.initialise(db)
        db.execute("CREATE TABLE IF NOT EXISTS observer_linear_issue_catalog (issue_id TEXT PRIMARY KEY, identifier TEXT NOT NULL, project_id TEXT, priority INTEGER NOT NULL, state_type TEXT, updated_at TEXT, archived INTEGER NOT NULL, catalog_codes TEXT NOT NULL, scan_id TEXT NOT NULL)")
        db.execute("CREATE INDEX IF NOT EXISTS observer_linear_issue_catalog_project ON observer_linear_issue_catalog(project_id, state_type)")
        db.execute("CREATE TABLE IF NOT EXISTS observer_linear_issue_codes (issue_id TEXT NOT NULL, code TEXT NOT NULL, project_id TEXT, state_type TEXT, PRIMARY KEY(issue_id,code))")
        db.execute("CREATE INDEX IF NOT EXISTS observer_linear_issue_codes_lookup ON observer_linear_issue_codes(code,project_id,state_type)")
        db.execute("CREATE TABLE IF NOT EXISTS observer_linear_issue_scan (singleton INTEGER PRIMARY KEY CHECK(singleton=1), scan_id TEXT NOT NULL, cursor TEXT, status TEXT NOT NULL, issue_count INTEGER NOT NULL)")
        previous = db.execute("SELECT scan_id,cursor,status,issue_count FROM observer_linear_issue_scan WHERE singleton=1").fetchone()
        if previous and previous[2] == 'running':
            scan_id, cursor, _, count = previous
        else:
            scan_id, cursor, count = str(uuid.uuid4()), None, 0
            db.execute("INSERT INTO observer_linear_issue_scan VALUES (1,?,NULL,'running',0) ON CONFLICT(singleton) DO UPDATE SET scan_id=excluded.scan_id,cursor=NULL,status='running',issue_count=0", (scan_id,))
    query = """query($after:String){issues(first:50,after:$after,includeArchived:true){nodes{id identifier title description priority updatedAt archivedAt state{type} project{id}} pageInfo{hasNextPage endCursor}}}"""
    # Restrict classification to explicit structured error codes; free-text
    # mentions are evidence, not proof that an issue has the condition now.
    codes = tuple(code for code in provider_catalog.POLICIES if '_' in code and len(code) >= 8)
    while True:
        data = graphql(query, {'after':cursor})['issues']
        nodes, info = data['nodes'], data['pageInfo']
        entries = []
        for issue in nodes:
            if not isinstance(issue.get('id'), str) or not isinstance(issue.get('identifier'), str):
                raise ValueError('invalid Linear issue index entry')
            body = (str(issue.get('title') or '') + '\n' + str(issue.get('description') or '')[:50000]).lower()
            hits = sorted(code for code in codes if code in body)
            entries.append((issue['id'], issue['identifier'], (issue.get('project') or {}).get('id'),
                            int(issue.get('priority') or 0), (issue.get('state') or {}).get('type'),
                            issue.get('updatedAt'), int(bool(issue.get('archivedAt'))), json.dumps(hits), scan_id))
        if info['hasNextPage'] and (not info.get('endCursor') or info['endCursor'] == cursor):
            raise ValueError('invalid Linear issue index pagination')
        next_cursor = info.get('endCursor') if info['hasNextPage'] else None
        count += len(entries)
        with connect() as db:
            db.executemany("INSERT INTO observer_linear_issue_catalog VALUES (?,?,?,?,?,?,?,?,?) ON CONFLICT(issue_id) DO UPDATE SET identifier=excluded.identifier,project_id=excluded.project_id,priority=excluded.priority,state_type=excluded.state_type,updated_at=excluded.updated_at,archived=excluded.archived,catalog_codes=excluded.catalog_codes,scan_id=excluded.scan_id", entries)
            for issue_id, identifier, project_id, priority, state_type, updated_at, archived, encoded, generation in entries:
                db.execute("DELETE FROM observer_linear_issue_codes WHERE issue_id=?", (issue_id,))
                db.executemany("INSERT INTO observer_linear_issue_codes VALUES (?,?,?,?)", ((issue_id, code, project_id, state_type) for code in json.loads(encoded)))
            db.execute("UPDATE observer_linear_issue_scan SET cursor=?,status=?,issue_count=? WHERE singleton=1 AND scan_id=?", (next_cursor, 'running' if info['hasNextPage'] else 'complete', count, scan_id))
        if not info['hasNextPage']:
            return {'issues':count, 'scan_id':scan_id}
        cursor = next_cursor


def monitor_triage():
    """Read the team's triage inbox and save a bounded project/rule summary."""
    from observation_queue import connect
    import time
    query = """query($filter: IssueFilter!, $after: String) {
      issues(filter: $filter, first: 100, after: $after) {
        nodes { identifier title state { type } project { id } }
        pageInfo { hasNextPage endCursor }
      }
    }"""
    filt = {"team": {"id": {"eq": TEAM_ID}}, "state": {"type": {"eq": "triage"}}}
    groups, cursor, pages = {}, None, 0
    while True:
        data = graphql(query, {"filter": filt, "after": cursor})["issues"]
        for issue in data["nodes"]:
            if (issue.get("state") or {}).get("type") != "triage":
                continue
            title = str(issue.get("title") or "")
            # Only persist identifiers and a bounded grouping label, never descriptions.
            category = title.split(" – ", 1)[0][:100] if title.startswith("Observer:") else "Andere Triage-Issues"
            project = (issue.get("project") or {}).get("id") or "unassigned"
            key = project + ":" + category
            group = groups.setdefault(key, {"count": 0, "issues": []})
            group["count"] += 1
            if len(group["issues"]) < 100:
                group["issues"].append(issue["identifier"])
        page = data["pageInfo"]
        pages += 1
        if not page["hasNextPage"]:
            break
        if pages >= 100 or not page["endCursor"] or page["endCursor"] == cursor:
            raise ValueError("invalid Linear triage pagination")
        cursor = page["endCursor"]
    with connect() as db:
        db.execute("CREATE TABLE IF NOT EXISTS observer_triage_snapshot (team_id TEXT PRIMARY KEY, updated_at INTEGER NOT NULL, summary TEXT NOT NULL)")
        db.execute("INSERT INTO observer_triage_snapshot VALUES (?,?,?) ON CONFLICT(team_id) DO UPDATE SET updated_at=excluded.updated_at, summary=excluded.summary", (TEAM_ID, int(time.time()), json.dumps(groups, sort_keys=True)))
    return {"issues": sum(item["count"] for item in groups.values()), "groups": len(groups)}


def critical_activity(project_id, marker, issue, level="critical", action=None):
    """Create one update per finding; Linear forwards it to configured Slack channels."""
    activity_marker = ("observer-critical:" if level == "critical" else "observer-activity:") + hashlib.sha256(marker.encode()).hexdigest()
    query = """query($filter: ProjectUpdateFilter!, $after: String) {
      projectUpdates(filter: $filter, first: 100, after: $after, includeArchived: true) {
        nodes { body } pageInfo { hasNextPage endCursor }
      }
    }"""
    cursor = None
    while True:
        page = graphql(query, {"filter": {"project": {"id": {"eq": project_id}}}, "after": cursor})["projectUpdates"]
        if any(activity_marker in (item.get("body") or "") for item in page["nodes"]):
            return "existing"
        info = page["pageInfo"]
        if not info["hasNextPage"]:
            break
        if not info["endCursor"] or info["endCursor"] == cursor:
            raise ValueError("invalid Linear activity pagination")
        cursor = info["endCursor"]
    body = "Observer-Befund (" + level + "): " + str(issue.get("url") or issue.get("identifier")) + ("\nKatalogaktion: `" + action + "`" if action else "") + "\n\n<!-- " + activity_marker + " -->"
    mutation = """mutation($input: ProjectUpdateCreateInput!) {
      projectUpdateCreate(input: $input) { success projectUpdate { id url } }
    }"""
    inputs = {"id": stable_id(activity_marker), "projectId": project_id, "body": body}
    if level == "critical":
        inputs["health"] = "atRisk"
    value = graphql(mutation, {"input": inputs})
    if not (value.get("projectUpdateCreate") or {}).get("success"):
        raise ValueError("Linear project activity not confirmed")
    return "created"


_summary_run = None


def begin_summary(run_id):
    global _summary_run
    _summary_run = run_id


def queue_summary(repo, sha, records):
    from observation_queue import connect
    with connect() as db:
        db.execute("CREATE TABLE IF NOT EXISTS observer_triage_events (run_id TEXT NOT NULL, fingerprint TEXT NOT NULL, event TEXT NOT NULL, PRIMARY KEY(run_id,fingerprint))")
        db.execute("CREATE TABLE IF NOT EXISTS observer_triage_outbox (run_id TEXT PRIMARY KEY, state TEXT NOT NULL, attempts INTEGER NOT NULL DEFAULT 0)")
        db.execute("INSERT INTO observer_triage_outbox(run_id,state) VALUES (?,?) ON CONFLICT(run_id) DO UPDATE SET state=excluded.state", (_summary_run, "pending"))
        for record in records:
            event = {key: record.get(key) for key in ("source", "id", "url", "workflow_id", "created_at", "rule", "priority", "project") if record.get(key) is not None}
            event.update({"repository": repo, "commit": sha, "project_id": project_for(record)})
            encoded = json.dumps(event, sort_keys=True, separators=(",", ":"))
            fingerprint = hashlib.sha256(encoded.encode()).hexdigest()
            db.execute("INSERT OR IGNORE INTO observer_triage_events VALUES (?,?,?)", (_summary_run, fingerprint, encoded))
            if record.get("rule") not in {"workflow_cancelled", "workflow_canceled"}:
                db.execute("CREATE TABLE IF NOT EXISTS observer_issue_outbox (run_id TEXT NOT NULL, fingerprint TEXT NOT NULL, state TEXT NOT NULL, PRIMARY KEY(run_id,fingerprint))")
                db.execute("INSERT OR IGNORE INTO observer_issue_outbox VALUES (?,?,?)", (_summary_run, fingerprint, "pending"))
    return "queued"


def triage_state_id():
    team = graphql("query($id:String!){team(id:$id){states{nodes{id type}}}}", {"id": TEAM_ID}).get("team") or {}
    states = [state["id"] for state in (team.get("states") or {}).get("nodes", []) if state.get("type") == "triage"]
    if len(states) != 1:
        raise ValueError("Linear triage state ambiguous or unavailable")
    return states[0]


def flush_summary(run_id):
    from observation_queue import connect
    import provider_catalog
    with connect() as db:
        db.execute("CREATE TABLE IF NOT EXISTS observer_triage_events (run_id TEXT NOT NULL, fingerprint TEXT NOT NULL, event TEXT NOT NULL, PRIMARY KEY(run_id,fingerprint))")
        records = [json.loads(row[0]) for row in db.execute("SELECT event FROM observer_triage_events WHERE run_id=? ORDER BY fingerprint", (run_id,))]
    if not records:
        return "no_findings"
    marker = "observer-run-summary:" + run_id
    title = "Observer: Sammeltriage – " + run_id
    lines = []
    priorities = []
    for item in records:
        rule = str(item.get("rule", "unknown"))
        classification = provider_catalog.policy(rule)
        level = {"critical": 1, "high": 2, "medium": 3, "low": 4}.get(str(item.get("priority", "")).lower(), classification["priority"])
        priorities.append(level)
        safe = {key: item.get(key) for key in ("repository", "commit", "source", "id", "url", "workflow_id", "created_at", "rule", "project_id") if item.get(key) is not None}
        lines.append("* `" + json.dumps(safe, ensure_ascii=False, sort_keys=True).replace("`", "'") + "` — Priorität " + str(level) + "; Aktion `" + classification["action"] + "`")
    body = "Observer-Lauf `" + run_id + "`; " + str(len(records)) + " Befunde. Zuständiges Projekt ist je Eintrag angegeben.\n\n" + "\n".join(lines) + "\n\n<!-- " + marker + " -->"
    project = PROJECT_IDS["abstractions"]
    issue = matching_issue(project, marker, title)
    if issue:
        if marker not in (issue.get("description") or ""):
            raise ValueError("summary identity mismatch")
        if issue.get("description") != body:
            raise ValueError("summary content mismatch; manual review required")
    else:
        created = graphql("mutation($input:IssueCreateInput!){issueCreate(input:$input){success issue{id identifier}}}", {"input":{"id":stable_id(marker),"teamId":TEAM_ID,"projectId":project,"stateId":triage_state_id(),"title":title,"description":body,"priority":min(priorities)}})
        if not (created.get("issueCreate") or {}).get("success"):
            raise ValueError("summary creation not confirmed")
    # Read the exact issue directly; search results may lag the mutation.
    target_id = issue["id"] if issue else ((created.get("issueCreate") or {}).get("issue") or {}).get("id")
    if not target_id:
        raise ValueError("summary creation not confirmed")
    verified = graphql("query($id:String!){issue(id:$id){id title description state{type}}}", {"id": target_id}).get("issue")
    if (not verified or verified.get("id") != target_id or verified.get("title") != title
            or (verified.get("state") or {}).get("type") != "triage"
            or marker not in (verified.get("description") or "") or verified.get("description") != body):
        raise ValueError("summary readback mismatch")
    archive_exact_summary_duplicates(project, marker, title, body, verified["id"], min(priorities))
    with connect() as db:
        db.execute("UPDATE observer_triage_outbox SET state='sent',attempts=attempts+1 WHERE run_id=?", (run_id,))
    return "saved"


def archive_exact_summary_duplicates(project, marker, title, body, canonical_id, priority):
    # Only byte-identical, untouched, unassigned observer summary duplicates are
    # eligible; any unknown metadata means retain rather than lose information.
    query = """query($filter:IssueFilter!,$after:String){issues(filter:$filter,first:100,after:$after){nodes{id title description priority updatedAt estimate dueDate assignee{id} delegate{id} cycle{id} parent{id} state{type} labels(first:1){nodes{id}} comments(first:1){nodes{id}} attachments(first:1){nodes{id}} children(first:1){nodes{id}} relations(first:1){nodes{id}} inverseRelations(first:1){nodes{id}}} pageInfo{hasNextPage endCursor}}}"""
    cursor = None
    candidates = []
    while True:
        page = graphql(query, {"filter":{"project":{"id":{"eq":project}},"description":{"contains":marker}},"after":cursor})["issues"]
        candidates.extend(page["nodes"])
        info = page["pageInfo"]
        if not info["hasNextPage"]:
            break
        if not info["endCursor"] or info["endCursor"] == cursor:
            raise ValueError("invalid summary pagination")
        cursor = info["endCursor"]
    # Complete pagination before changing membership of the result set.
    for item in candidates:
        if item.get("id") == canonical_id or item.get("title") != title or item.get("description") != body:
            continue
        if (item.get("state") or {}).get("type") != "triage" or item.get("priority") != priority or any(item.get(k) is not None for k in ("assignee", "delegate", "cycle", "parent", "estimate", "dueDate")):
            continue
        if any(not isinstance(item.get(k), dict) or item[k].get("nodes") != [] for k in ("labels", "comments", "attachments", "children", "relations", "inverseRelations")):
            continue
        fresh = graphql(query, {"filter":{"id":{"eq":item["id"]}},"after":None})["issues"]
        if (fresh.get("pageInfo", {}).get("hasNextPage") or
                len(fresh.get("nodes") or []) != 1 or fresh["nodes"][0] != item):
            continue
        archived = graphql("mutation($id:String!){issueArchive(id:$id){success}}", {"id":item["id"]})
        if not (archived.get("issueArchive") or {}).get("success"):
            raise ValueError("duplicate archival not confirmed")


def archive_confirmed_action_summaries():
    """Process exact Actions-summary duplicates after confirming a canonical issue."""
    project = PROJECT_IDS['abstractions']
    query = """query($filter:IssueFilter!,$after:String){issues(filter:$filter,first:100,after:$after){nodes{id title description priority state{type}} pageInfo{hasNextPage endCursor}}}"""
    cursor = None
    summaries = {}
    while True:
        page = graphql(query, {'filter': {'project': {'id': {'eq': project}}, 'state': {'type': {'eq': 'triage'}}, 'title': {'contains': 'Observer: Actions-Lauf '}}, 'after': cursor})['issues']
        for issue in page['nodes']:
            title = issue.get('title') or ''
            match = re.fullmatch(r'Observer: Actions-Lauf (KikiKari/(?:Projects|OpenClaw)) #([0-9]+) – Sammeltriage', title)
            body = issue.get('description') or ''
            if not match or issue.get('priority') not in (1,2,3,4) or (issue.get('state') or {}).get('type') != 'triage':
                continue
            marker = 'observer-actions-triage:' + match.group(1) + ':' + match.group(2)
            if body.count('<!-- ' + marker + ' -->') != 1:
                continue
            key = (marker, title, body, issue['priority'])
            previous = summaries.get(key)
            if previous is None or issue['id'] < previous['id']:
                summaries[key] = issue
        info = page['pageInfo']
        if not info['hasNextPage']:
            break
        if not info.get('endCursor') or info['endCursor'] == cursor:
            raise ValueError('invalid action summary pagination')
        cursor = info['endCursor']
    for (marker, title, body, priority), issue in summaries.items():
        verified = graphql('query($id:String!){issue(id:$id){id title description priority state{type}}}', {'id': issue['id']}).get('issue') or {}
        if (verified.get('id') != issue['id'] or verified.get('title') != title or verified.get('description') != body
                or verified.get('priority') != priority or (verified.get('state') or {}).get('type') != 'triage'):
            continue
        archive_exact_summary_duplicates(project, marker, title, body, issue['id'], priority)
    return len(summaries)


def flush_pending_summaries():
    from observation_queue import connect
    with connect() as db:
        db.execute("CREATE TABLE IF NOT EXISTS observer_triage_outbox (run_id TEXT PRIMARY KEY, state TEXT NOT NULL, attempts INTEGER NOT NULL DEFAULT 0)")
        pending = [row[0] for row in db.execute("SELECT run_id FROM observer_triage_outbox WHERE state='pending' ORDER BY rowid")]
    failure = None
    for run_id in pending:
        try:
            flush_summary(run_id)
        except (ValueError, KeyError, TypeError) as error:
            with connect() as db:
                db.execute("UPDATE observer_triage_outbox SET attempts=attempts+1 WHERE run_id=? AND state='pending'", (run_id,))
            if failure is None:
                failure = error
            # A global Linear limit/permission problem affects every issue; stop
            # rather than flooding the API. An isolated identity/content conflict
            # must not starve the remaining independent summaries.
            if str(error) in {'linear_usage_limit', 'linear_rate_limit', 'linear_permission', 'linear_unknown'}:
                break
        except (urllib.error.URLError, OSError) as error:
            with connect() as db:
                db.execute("UPDATE observer_triage_outbox SET attempts=attempts+1 WHERE run_id=? AND state='pending'", (run_id,))
            raise
    if failure is not None:
        raise failure
    return len(pending)


def report(repo, sha, result, raw_logs=(), priority=None):
    """Create or reuse project issues using the finding identity."""
    records = []
    for run in result.get("github_actions", []):
        if run.get("status") == "completed" and run.get("conclusion") not in (None, "success", "skipped"):
            records.append({"source": "GitHub Actions", "id": str(run.get("id")),
                            "url": run.get("url"), "workflow_id": run.get("workflow_id"), "created_at": run.get("created_at"), "rule": "workflow_" + str(run.get("conclusion")), "priority": "medium" if run.get("conclusion") in {"cancelled", "canceled"} else "high"})
        for finding in (run.get("log") or {}).get("findings", []):
            if finding.get("rule") == "count_publication_concurrent_updates" and run.get("conclusion") == "success":
                continue
            records.append({"source": "GitHub Actions", "id": str(run.get("id")), "url": run.get("url"), **finding})
    for deployment in result.get("vercel_deployments", []):
        if deployment.get("state") == "ERROR":
            records.append({"source": "Vercel", "id": str(deployment.get("id")), "project": deployment.get("project"),
                            "rule": "deployment_" + deployment["state"].lower(), "priority": "high"})
        for finding in (deployment.get("log") or {}).get("findings", []):
            records.append({"source": "Vercel", "id": str(deployment.get("id")), "project": deployment.get("project"), **finding})
    for item in result.get("commit_statuses", []):
        if item.get("kind") == "rate_limited" and item.get("state") in {"failure", "error"}:
            context = str(item.get("context") or "")
            project = context.removeprefix("Vercel – ") if context.startswith("Vercel – ") else ""
            records.append({"source": "GitHub Commitstatus", "id": context, "project": project,
                            "rule": "vercel_deployment_rate_limited", "priority": "medium"})
    for alert in result.get("dependabot_alerts", []):
        records.append({"source": "GitHub Dependabot", "id": str(alert["number"]),
                        "url": alert["url"], "rule": "dependabot_" + str(alert["number"]),
                        "priority": alert["severity"]})
    for event in result.get("provider_credit_events", []):
        records.append({"source": "Gateway-Provider", "id": "openrouter-gateway", "rule": event["rule"], "priority": event["priority"]})
    for event in result.get("gateway_batch_events", []):
        records.append({"source": "Gateway-Batch", "id": event["id"], "url": event["url"],
                        "rule": event["rule"], "priority": event["priority"]})
    for event in result.get("manager_validation_events", []):
        identifier = event["language"]
        module = event.get("module")
        if (event.get("rule") == "syntax_checker_missing_dependency" and identifier == "perl5"
                and isinstance(module, str) and len(module) <= 160
                and re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*(?:::[A-Za-z_][A-Za-z0-9_]*)*", module)):
            identifier += "/" + module
        records.append({"source": "Manager-Sprachpruefung", "id": identifier,
                        "rule": event["rule"], "priority": event["priority"]})
    for event in result.get("watchdog_events", []):
        records.append({"source": "Actions-Watchdog", "id": event["id"], "rule": event["rule"], "priority": event["priority"]})
    for event in result.get("observer_events", []):
        records.append({"source": "Gateway-Worker", "id": event["id"], "url": event["url"],
                        "rule": "gateway_worker_" + event["reason"], "priority": event["priority"]})
    if not records:
        return "no_findings"
    if _summary_run is not None:
        return queue_summary(repo, sha, records)
    return deliver_individual(repo, sha, records)


def deliver_individual(repo, sha, records):
    outcomes = []
    for record in records:
        rule = str(record["rule"])
        project_id = project_for(record)
        event_identity = record.get("id") if (rule.startswith(("workflow_", "deployment_", "gateway_worker_"))
                                              or record.get("source") == "Manager-Sprachpruefung") else None
        if rule in {"workflow_cancelled", "workflow_canceled"} and record.get("workflow_id"):
            # Stable UTC three-hour window from the source event, not observation time.
            try:
                created = datetime.datetime.fromisoformat(str(record.get("created_at") or "").replace("Z", "+00:00"))
                if created.tzinfo is None:
                    raise ValueError("missing timezone")
                window = int(created.timestamp()) // 10800
                event_identity = "workflow-" + str(record["workflow_id"]) + "-window-" + str(window)
            except (ValueError, OverflowError, OSError):
                pass
        key = json.dumps([project_id, repo, rule, record.get("project"), event_identity], sort_keys=True, separators=(",", ":"))
        marker = "observer-finding:" + hashlib.sha256(key.encode()).hexdigest()
        title = "Observer: " + rule.replace("_", " ") + " – " + repo
        if event_identity:
            title += " #" + str(event_identity)
        overview = graphql("query($id: String!) { project(id: $id) { id name } }", {"id": project_id}).get("project")
        if not overview or overview.get("id") != project_id:
            raise ValueError("Linear project overview unavailable")
        evidence_url = record.get("url") if rule.startswith(("workflow_", "dependabot_")) else None
        issue = matching_issue(project_id, marker, title, evidence_url)
        import provider_catalog
        classification = provider_catalog.policy(rule)
        level = str(record.get("priority") or {1:"critical", 2:"high", 3:"medium", 4:"low"}[classification["priority"]]).lower()
        if issue:
            state = (issue.get("state") or {}).get("type", "unknown")
            activity = critical_activity(project_id, marker, issue, level, classification["action"]) if level in {"critical", "high", "medium"} and state not in {"completed", "canceled", "duplicate"} else None
            outcomes.append({"issue": issue.get("identifier"), "status": state, "action": "existing", "activity": activity})
            continue
        numeric_priority = {"critical": 1, "high": 2, "medium": 3, "low": 4}.get(level, 3)
        body = ("Automatisch erkannter Befund aus einem veröffentlichten Lauf.\n\n"
                f"Repository: `{repo}` · Commit: `{sha}`\n"
                f"Quelle: {record['source']} · Kennung: `{record['id']}`\n"
                f"Regel: `{rule}` · vorläufige Priorität: {level}\n"
                f"Katalogaktion: `{classification['action']}`\n"
                + (f"Lauf: {record['url']}\n" if record.get("url") else "")
                + f"\n<!-- {marker} -->")
        issue_id = stable_id(marker)
        mutation = """mutation($input: IssueCreateInput!) {
          issueCreate(input: $input) { success issue { id identifier url state { name type } } }
        }"""
        created = graphql(mutation, {"input": {"id": issue_id, "teamId": TEAM_ID, "projectId": project_id,
                                                "title": title, "description": body, "priority": numeric_priority, "stateId": triage_state_id()}})
        payload = created.get("issueCreate") or {}
        if not payload.get("success") or not payload.get("issue"):
            raise ValueError("Linear issue creation not confirmed")
        issue = payload["issue"]
        activity = critical_activity(project_id, marker, issue, level, classification["action"]) if level in {"critical", "high", "medium"} else None
        outcomes.append({"issue": issue.get("identifier"), "status": (issue.get("state") or {}).get("type"), "action": "created", "activity": activity})
    return outcomes


def action_finding_identity(event):
    """Identify only findings explicitly scoped to one known Actions run."""
    repo = event.get('repository')
    source = event.get('source')
    identity = event.get('id')
    if repo not in {'KikiKari/Projects', 'KikiKari/OpenClaw'} or source not in {'GitHub Actions', 'Gateway-Worker', 'Gateway-Batch'} or not isinstance(identity, str):
        return None
    match = re.fullmatch(r'([0-9]+)(?:/[0-9]+(?:/[0-9a-f-]{36})?)?', identity)
    if not match:
        return None
    url = event.get('url')
    expected = 'https://github.com/' + repo + '/actions/runs/' + match.group(1)
    if url and url.rstrip('/') != expected:
        return None
    return repo, match.group(1)


def deliver_action_finding(event, fingerprint):
    """Append one durable event to its Actions-run issue and confirm readback."""
    import provider_catalog
    identity = action_finding_identity(event)
    if identity is None or not re.fullmatch(r'[0-9a-f]{64}', fingerprint):
        raise ValueError('invalid action finding identity')
    repo, run = identity
    project = PROJECT_IDS['abstractions']
    marker = 'observer-actions-triage:' + repo + ':' + run
    title = 'Observer: Actions-Lauf ' + repo + ' #' + run + ' – Sammeltriage'
    event_marker = '<!-- observer-action-event:' + fingerprint + ' -->'
    issue = matching_issue(project, marker, title)
    rule = str(event.get('rule') or '')
    classification = provider_catalog.policy(rule)
    priority = {'critical':1, 'high':2, 'medium':3, 'low':4}.get(str(event.get('priority','')).lower(), classification['priority'])
    safe = {key:event[key] for key in ('source','id','url','rule','priority','repository','commit') if key in event}
    line = '* `' + json.dumps(safe, ensure_ascii=False, sort_keys=True).replace('`', "'") + '` · Aktion `' + classification['action'] + '` ' + event_marker
    if issue:
        previous = issue.get('description') or ''
        if '<!-- ' + marker + ' -->' not in previous or (issue.get('state') or {}).get('type') != 'triage':
            raise ValueError('action summary identity or state mismatch')
        if event_marker in previous:
            # An event is immutable, while its catalogue action may be updated.
            # Match the complete stored event payload and marker independently
            # of the action text chosen when the event was first delivered.
            payload = json.dumps(safe, ensure_ascii=False, sort_keys=True).replace('`', "'")
            stored_line = r'^\* `' + re.escape(payload) + r'` · Aktion `[^`\r\n]+` ' + re.escape(event_marker) + r'$'
            if previous.count(event_marker) != 1 or len(re.findall(stored_line, previous, re.MULTILINE)) != 1:
                raise ValueError('action summary event content mismatch')
            confirmed = graphql('query($id:String!){issue(id:$id){id title description priority state{type}}}', {'id':issue['id']}).get('issue') or {}
            if (confirmed.get('id') != issue['id'] or confirmed.get('title') != title
                    or confirmed.get('description') != previous or (confirmed.get('state') or {}).get('type') != 'triage'
                    or confirmed.get('priority') not in (1,2,3,4)):
                raise ValueError('action summary readback mismatch')
            archive_exact_summary_duplicates(project, marker, title, previous, confirmed['id'], confirmed['priority'])
            return 'existing'
        details = graphql('query($id:String!){issue(id:$id){id priority}}', {'id':issue['id']}).get('issue') or {}
        if details.get('id') != issue['id'] or details.get('priority') not in (1,2,3,4):
            raise ValueError('action summary priority unavailable')
        latest = matching_issue(project, marker, title)
        if not latest or latest.get('id') != issue['id'] or latest.get('description') != previous or (latest.get('state') or {}).get('type') != 'triage':
            raise ValueError('action summary changed before update')
        body = previous.replace('<!-- ' + marker + ' -->', line + '\n\n<!-- ' + marker + ' -->')
        result = graphql('mutation($id:String!,$input:IssueUpdateInput!){issueUpdate(id:$id,input:$input){success}}',
                         {'id':issue['id'],'input':{'description':body,'priority':min(priority,details['priority'])}})
        if not (result.get('issueUpdate') or {}).get('success'):
            raise ValueError('action summary update unconfirmed')
    else:
        body = 'GitHub-Actions-Lauf ' + repo + ' #' + run + '; katalogisierte Befunde.\n\n' + line + '\n\n<!-- ' + marker + ' -->'
        result = graphql('mutation($input:IssueCreateInput!){issueCreate(input:$input){success issue{id identifier}}}',
                         {'input':{'id':stable_id(marker),'teamId':TEAM_ID,'projectId':project,'stateId':triage_state_id(),
                                   'title':title,'description':body,'priority':priority}})
        if not (result.get('issueCreate') or {}).get('success'):
            raise ValueError('action summary creation unconfirmed')
    # Read the exact mutated issue by ID. Search indexes can lag behind writes
    # or return a different issue with the same title or marker.
    target_id = issue['id'] if issue else ((result.get('issueCreate') or {}).get('issue') or {}).get('id')
    if not target_id:
        raise ValueError('action summary identifier unavailable')
    normalized_body = body.replace('\n\n' + line, '\n' + line, 1)
    for attempt in range(6):
        verified = graphql('query($id:String!){issue(id:$id){id title description priority state{type}}}', {'id':target_id}).get('issue')
        if (verified and verified.get('id') == target_id and verified.get('title') == title
                and verified.get('description') in (body, normalized_body)
                and verified.get('priority') in (1,2,3,4) and (verified.get('state') or {}).get('type') == 'triage'):
            archive_exact_summary_duplicates(project, marker, title, verified['description'], target_id, verified['priority'])
            return 'saved'
        if attempt < 5:
            time.sleep(1)
    raise ValueError('action summary readback mismatch')


def flush_pending_individual():
    """Deliver actionable non-cancellation findings with durable, per-item retry."""
    from observation_queue import connect
    with connect() as db:
        db.execute("CREATE TABLE IF NOT EXISTS observer_issue_outbox (run_id TEXT NOT NULL, fingerprint TEXT NOT NULL, state TEXT NOT NULL, PRIMARY KEY(run_id,fingerprint))")
        db.execute("CREATE TABLE IF NOT EXISTS observer_triage_events (run_id TEXT NOT NULL, fingerprint TEXT NOT NULL, event TEXT NOT NULL, PRIMARY KEY(run_id,fingerprint))")
        for run_id, fingerprint, encoded in db.execute("SELECT run_id,fingerprint,event FROM observer_triage_events"):
            if json.loads(encoded).get("rule") not in {"workflow_cancelled", "workflow_canceled"}:
                db.execute("INSERT OR IGNORE INTO observer_issue_outbox VALUES (?,?,?)", (run_id, fingerprint, "pending"))
        rows = list(db.execute("SELECT o.run_id,o.fingerprint,e.event FROM observer_issue_outbox o JOIN observer_triage_events e ON e.run_id=o.run_id AND e.fingerprint=o.fingerprint WHERE o.state='pending' ORDER BY o.rowid"))
    completed = 0
    failure = None
    blocked_actions = set()
    for run_id, fingerprint, encoded in rows:
        event = json.loads(encoded)
        identity = action_finding_identity(event)
        if identity in blocked_actions:
            continue
        try:
            if identity:
                deliver_action_finding(event, fingerprint)
            else:
                deliver_individual(event['repository'], event['commit'], [event])
        except (ValueError, KeyError, TypeError) as error:
            if failure is None:
                failure = error
            if identity:
                blocked_actions.add(identity)
            if str(error) in {'linear_usage_limit', 'linear_rate_limit', 'linear_permission', 'linear_unknown'}:
                break
            continue
        with connect() as db:
            db.execute("UPDATE observer_issue_outbox SET state='sent' WHERE run_id=? AND fingerprint=?", (run_id, fingerprint))
        completed += 1
    if failure is not None:
        raise failure
    return completed
