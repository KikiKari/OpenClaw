"""Execute and resume one persisted translation attempt over the Gateway."""
from __future__ import annotations

import hashlib
import sqlite3

import batch_state
import dependabot_monitor
from github_actions_inbox import LANGUAGES


def release_terminal(run_id, run_attempt, record, transport):
    """Release only after saving the outcome; retry cleanup without resubmitting."""
    if record["status"] not in ("completed", "failed") or record["released"]:
        return record
    job = record["job"]
    try:
        response = transport._request(job["selected_node"], {
            "operation": "release", "job_id": job["job_id"], "attempt_id": job["attempt_id"]
        }, job["selected_device_id"])
    except Exception:
        return record
    if (isinstance(response, dict) and response.get("status") == "released" and
            all(response.get(key) == job[key] for key in
                ("job_id", "attempt_id", "selected_node", "target_language"))):
        batch_state.record_release(run_id, run_attempt, job["job_id"], job["attempt_id"])
        return batch_state.get_job(run_id, run_attempt, job["job_id"])
    return record


def execute_or_resume(run_id, run_attempt, job, transport):
    """Submit once; after an uncertain result query the same node and attempt.

    A caller must first fetch the commit-pinned source, apply secret/content and
    CSS checks, and choose a connected node with the required storage reserve.
    The result is stored on the gateway; publishing it remains the caller's job.
    """
    required = ("job_id", "attempt_id", "selected_node", "selected_device_id",
                "target_language", "source_text", "source_sha256")
    if not isinstance(job, dict) or any(not isinstance(job.get(k), str) or not job[k] for k in required):
        raise ValueError("incomplete translation job")
    if job["target_language"] not in LANGUAGES:
        raise ValueError("unsupported target language")
    if job.get("source_contract_version") == 2:
        from source_contract import verify
        verify(job)
    elif hashlib.sha256(job["source_text"].encode("utf-8")).hexdigest() != job["source_sha256"]:
        raise ValueError("source hash mismatch")
    batch_state.register_job(run_id, run_attempt, job)
    claimed = batch_state.claim_job(run_id, run_attempt, job["job_id"])
    current = batch_state.get_job(run_id, run_attempt, job["job_id"])
    if current["status"] in ("completed", "failed"):
        return release_terminal(run_id, run_attempt, current, transport)
    original = current["job"]
    operation = ({"operation": "execute", "job": original} if claimed is not None else
                 {"operation": "status", "job_id": original["job_id"], "attempt_id": original["attempt_id"]})
    try:
        response = transport._request(original["selected_node"], operation, original["selected_device_id"])
    except Exception:
        # The execute request may already have reached the node. Never resend.
        if current["status"] != "unknown":
            batch_state.record_outcome(run_id, run_attempt, job["job_id"], original["attempt_id"], "unknown")
        return batch_state.get_job(run_id, run_attempt, job["job_id"])
    if not isinstance(response, dict) or any(response.get(k) != original[k]
            for k in ("job_id", "attempt_id", "selected_node", "target_language")):
        if current["status"] != "unknown":
            batch_state.record_outcome(run_id, run_attempt, job["job_id"], original["attempt_id"], "unknown")
        return batch_state.get_job(run_id, run_attempt, job["job_id"])
    if (response.get("status") in ("completed", "failed")
            and not str(response.get("reason") or "").startswith("source_correction_")):
        contract = response.get("diagnostic_contract")
        if contract != "provider-errors-v2":
            state = "worker_installed_diagnostics_mismatch" if isinstance(contract, str) and contract else "worker_loaded_diagnostics_unverified"
            try:
                dependabot_monitor.health("gateway_worker_diagnostics", f"{run_id}/{run_attempt}/{job['job_id']}", state)
            except (OSError, ValueError, TypeError, sqlite3.Error):
                pass
    if response.get("status") == "completed":
        batch_state.record_outcome(run_id, run_attempt, job["job_id"], original["attempt_id"],
                                   "completed", response.get("response"))
    elif response.get("status") in ("failed", "unknown"):
        allowed = {"provider_multiple_failures", "provider_billing", "provider_authentication", "provider_permission", "provider_rate_limit",
                   "provider_invalid_request", "provider_model_unavailable", "provider_server_error",
                   "provider_timeout", "provider_transport", "provider_invalid_response", "provider_http_error",
                   'provider_response_too_large', 'provider_invalid_json', 'provider_missing_fields', 'provider_incomplete_finish', 'provider_empty_content',
                   "worker_failed", "worker_input_or_system", "worker_invalid_response", "worker_spawn_error",
                   "worker_response_too_large", "worker_exit_nonzero", "worker_invalid_job", "worker_node_mismatch",
                   "worker_credential_missing", "worker_invalid_settings", "provider_usage_limit",
                   "worker_installed_diagnostics_mismatch", "worker_loaded_diagnostics_unverified",
                   "source_correction_unsupported", "source_correction_source_hash_mismatch",
                   "source_correction_corrected_hash_mismatch", "source_correction_rejected"}
        reason = response.get("reason") if response.get("reason") in allowed else "worker_unclassified"
        dependabot_monitor.health("gateway_worker", f"{run_id}/{run_attempt}/{job['job_id']}", reason)
        batch_state.record_outcome(run_id, run_attempt, job["job_id"], original["attempt_id"], response["status"])
    current = batch_state.get_job(run_id, run_attempt, job["job_id"])
    return release_terminal(run_id, run_attempt, current, transport)
