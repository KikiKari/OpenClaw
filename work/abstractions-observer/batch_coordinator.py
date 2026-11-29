"""Resume a validated Actions batch without changing node identity on retry."""
from __future__ import annotations

from concurrent.futures import ThreadPoolExecutor
import time

import batch_executor
import batch_preparer
import batch_state
import dependabot_monitor
from observation_queue import connect
from github_actions_inbox import validate_jobs


_last_rebalance = {}


def rebalance_pending(run_id, attempt, records, transport, blocked):
    """Balance only unclaimed work across freshly verified devices and reserves."""
    now=time.monotonic(); key=(run_id,attempt)
    if now-_last_rebalance.get(key,float('-inf')) < 60: return
    _last_rebalance[key]=now
    pending=[record for record in records.values() if record['status']=='pending']
    if not pending: return
    try:
        availability=transport.available(); node_ids=availability.get('node_ids') or {}
        manager=batch_preparer.load_manager(); free=manager.node_speicherstatus()
        supported=[n for n in ('node1','node2','node3','node4','node5','node6')
                   if n not in blocked and availability.get(n) is True and isinstance(node_ids.get(n),str)
                   and node_ids[n] and manager.node_hat_reserve(n,node_ids[n],free)]
        if not supported:
            dependabot_monitor.health('gateway_batch', f'{run_id}/{attempt}', 'node_pending_no_eligible_target')
            return
        counts={node:sum(1 for r in pending if r['job'].get('selected_node')==node) for node in supported}
        source_counts={}
        for record in records.values():
            job=record.get('job') or {}; sha=job.get('source_sha256')
            if sha: source_counts[sha]=source_counts.get(sha,0)+1
        for record in pending:
            job=record['job']; old=job.get('selected_node'); text=job.get('source_text')
            if not isinstance(text,str): continue
            weight=len(text.encode('utf-8'))*source_counts.get(job.get('source_sha256'),1)
            choices=('node1','node2','node3','node4','node5','node6')
            eligible=[node for node in choices if node in supported and
                      (job.get('source_contract_version')!=2 or node in {'node2','node3','node4','node6'})]
            if not eligible: continue
            target=min(eligible,key=lambda node:counts[node]); current_valid=old in eligible and job.get('selected_device_id')==node_ids[old]
            if current_valid and (target==old or counts[old] <= counts[target]+1): continue
            moved=batch_state.reassign_pending(run_id,attempt,job['job_id'],target,node_ids[target])
            if moved:
                if old in counts: counts[old]-=1
                counts[target]+=1; record['job']=moved
    except (OSError,ValueError,RuntimeError,TypeError,AttributeError):
        dependabot_monitor.health('gateway_batch', f'{run_id}/{attempt}', 'node_pending_rebalance_unavailable')
        return  # Preserve persisted work; retry after the next verified status.


def process(manifest, token, transport):
    """Prepare each new job once and reconcile all attempts using durable state.

    The caller supplies a previously authenticated request and must deliver
    persisted results to its runner. This function does not publish results.
    """
    validate_jobs(manifest["jobs"], manifest["count"])
    batch_state.register_batch(manifest)
    run_id, attempt = manifest["run_id"], manifest["run_attempt"]
    existing, new_items = {}, []
    for item in manifest["jobs"]:
        record = batch_state.get_job(run_id, attempt, item["job_id"])
        if record is None:
            new_items.append(item)
        else:
            original = record["job"]
            if original.get("excluded_reason") in {"source_contains_credentials", "source_too_large", "source_invalid_utf8", "source_target_ineligible", "source_empty"}:
                dependabot_monitor.health("gateway_worker", f"{run_id}/{attempt}/{item['job_id']}", original["excluded_reason"])
            if any(original.get(key) != item[key] for key in ("source_sha256", "source_language", "target_language")):
                raise ValueError("persisted job does not match request")
            existing[item["job_id"]] = original
    if new_items:
        new_manifest = {**manifest, "jobs": new_items}
        for job in batch_preparer.prepare(new_manifest, token, transport):
            if job.get("excluded_reason") in {"source_contains_credentials", "source_too_large", "source_invalid_utf8", "source_target_ineligible", "source_empty"}:
                batch_state.register_excluded(run_id, attempt, job)
                dependabot_monitor.health("gateway_worker", f"{run_id}/{attempt}/{job['job_id']}", job["excluded_reason"])
            else:
                batch_state.register_job(run_id, attempt, job)
            existing[job["job_id"]] = job
    # A node has limited concurrent slots shared with the ordinary manager.
    # Reconcile existing submissions first; keep one batch attempt per node
    # active at a time so a large manifest does not overwhelm it.
    records = {item["job_id"]: batch_state.get_job(run_id, attempt, item["job_id"])
               for item in manifest["jobs"]}
    # A definite provider failure blocks only that node for this run. Reassign
    # exclusively never-claimed jobs to other device-bound nodes with reserve.
    with connect() as db:
        dependabot_monitor.init(db)
        failures = db.execute("SELECT scope,state,updated_at FROM provider_health WHERE provider='gateway_worker' AND scope LIKE ?", (f"{run_id}/{attempt}/%",)).fetchall()
        credit = db.execute("SELECT state,updated_at FROM provider_health WHERE provider='gateway_provider_credit' AND scope='openrouter-gateway'").fetchone()
    blocked, billing_latest = set(), {}
    for scope, reason, updated_at in failures:
        jid = scope.rsplit('/', 1)[-1]
        if jid not in records or records[jid]['status'] != 'failed': continue
        node = records[jid]['job'].get('selected_node')
        if reason in {'provider_authentication','provider_permission'}: blocked.add(node)
        elif reason == 'provider_billing': billing_latest[node] = max(billing_latest.get(node,0), updated_at or 0)
    now=int(time.time())
    credit_fresh = bool(credit and credit[0] == 'ok' and 0 <= now-credit[1] <= 900)
    recovering = {node for node,stamp in billing_latest.items() if credit_fresh and credit[1] > stamp and node not in blocked}
    blocked.update(node for node in billing_latest if node not in recovering)
    if recovering:
        # Gateway credit does not prove a node's credentials share that account.
        # Allow at most one unclaimed job per live, capacity-checked node; a new
        # billing failure blocks that node until a newer positive credit check.
        try:
            recovery_availability=transport.available(); recovery_ids=recovery_availability.get('node_ids') or {}
            manager=batch_preparer.load_manager(); recovery_space=manager.node_speicherstatus()
            for node in recovering:
                device=recovery_ids.get(node)
                if (recovery_availability.get(node) is not True or not isinstance(device,str) or not device
                        or any(record['status']=='pending' and record['job'].get('selected_node')==node and record['job'].get('selected_device_id')!=device for record in records.values())
                        or not manager.node_hat_reserve(node,device,recovery_space)): blocked.add(node)
        except (OSError,ValueError,RuntimeError,TypeError):
            blocked.update(recovering)
    if blocked:
        try:
            availability = transport.available()
            node_ids = availability.get('node_ids') or {}
            manager = batch_preparer.load_manager()
            free = manager.node_speicherstatus()
            candidates = [node for node in ('node1','node2','node3','node4','node5','node6')
                          if node not in blocked and availability.get(node) is True and isinstance(node_ids.get(node), str)
                          and node_ids[node] and manager.node_hat_reserve(node, node_ids[node], free)]
            load = {node:sum(1 for record in records.values() if record['status'] == 'pending' and record['job'].get('selected_node') == node) for node in candidates}
            if not candidates and any(record['status'] == 'pending' and record['job'].get('selected_node') in blocked for record in records.values()):
                dependabot_monitor.health('gateway_batch', f'{run_id}/{attempt}', 'node_pending_no_eligible_target')
            for item in manifest['jobs']:
                jid = item['job_id']; record = records[jid]
                if record['status'] != 'pending' or record['job'].get('selected_node') not in blocked: continue
                supported = [node for node in candidates if record['job'].get('source_contract_version') != 2 or node in {'node2','node3','node4','node6'}]
                if not supported: continue
                node = min(supported, key=lambda n:load[n]); changed = batch_state.reassign_pending(run_id, attempt, jid, node, node_ids[node])
                if changed:
                    existing[jid] = changed; records[jid] = {**record, 'job': changed}; load[node] += 1
        except (OSError, ValueError, RuntimeError, TypeError):
            pass  # Keep blocked pending jobs and retry after the next health check.
    rebalance_pending(run_id, attempt, records, transport, blocked)
    for jid, record in records.items():
        if record['status'] == 'pending': existing[jid] = record['job']
    # Reconcile separate nodes concurrently, while preserving per-node ordering.
    groups = {}
    for item in manifest["jobs"]:
        jid = item["job_id"]
        if records[jid]["status"] != "pending" and not (records[jid]["status"] in ("completed", "failed") and records[jid]["released"]):
            node = records[jid]["job"]["selected_node"]
            groups.setdefault(node, []).append(jid)
    def reconcile_group(ids):
        return [(jid, batch_executor.execute_or_resume(run_id, attempt, existing[jid], transport)) for jid in ids]
    if groups:
        with ThreadPoolExecutor(max_workers=min(6, len(groups))) as executor:
            for group in executor.map(reconcile_group, groups.values()):
                for jid, record in group:
                    records[jid] = record
    busy = {record["job"]["selected_node"] for record in records.values()
            if record["status"] in ("submitted", "unknown") or
            (record["status"] in ("completed", "failed") and not record["released"])} | blocked
    # Claim at most one pending job per free node, then submit nodes in parallel.
    candidates = []
    for item in manifest["jobs"]:
        jid = item["job_id"]
        if records[jid]["status"] != "pending":
            continue
        node = records[jid]["job"]["selected_node"]
        if node in busy:
            continue
        busy.add(node)
        candidates.append(jid)
    def submit(jid):
        return jid, batch_executor.execute_or_resume(run_id, attempt, existing[jid], transport)
    if candidates:
        with ThreadPoolExecutor(max_workers=min(6, len(candidates))) as executor:
            for jid, record in executor.map(submit, candidates):
                records[jid] = record
    return [records[item["job_id"]] for item in manifest["jobs"]]
