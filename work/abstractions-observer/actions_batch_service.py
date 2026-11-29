"""Gateway-side handling of authenticated Projects Actions batches."""
from __future__ import annotations

import hashlib
import json
import os
import sys
from pathlib import Path

import batch_coordinator
import batch_results
import github_result_outbox
import secure_result_channel

SCRIPTS = Path("/home/openclaw/.openclaw/workspace/skills/script-abstractions-manager/scripts")
SIGNING_KEY = Path("/home/openclaw/.ssh/id_ed25519_openclaw_admin")


def request_identity(manifest):
    # artifact_id is assigned by GitHub after the runner wrote request.json.
    request = {key: value for key, value in manifest.items() if key != "artifact_id"}
    encoded = json.dumps(request, sort_keys=True, separators=(",", ":"), ensure_ascii=False).encode("utf-8")
    return {"run_id": manifest["run_id"], "run_attempt": manifest["run_attempt"],
            "workflow_sha": manifest["workflow_sha"], "request_sha256": hashlib.sha256(encoded).hexdigest()}


def gateway_transport():
    if str(SCRIPTS) not in sys.path:
        sys.path.insert(0, str(SCRIPTS))
    from gateway_transport import GatewayTransport, gateway_token
    token = gateway_token()
    url = os.environ.get("ABSTRACTIONS_GATEWAY_URL", "http://127.0.0.1:18789/plugins/abstractions-transport")
    return GatewayTransport({}, lambda _state: None, url, token)


def tick(manifest, token, *, transport=None, signing_key=SIGNING_KEY, deliver=github_result_outbox.deliver):
    """Advance a verified v2 batch; retry an already persisted result first."""
    if "runner_public_key" not in manifest:
        raise ValueError("request lacks authenticated-result public key")
    run_id, attempt = manifest["run_id"], manifest["run_attempt"]
    if github_result_outbox.queued(run_id, attempt):
        return "delivered" if deliver(run_id, attempt, token) else "delivery_pending"
    if not Path(signing_key).is_file():
        raise ValueError("gateway signing key unavailable")
    records = batch_coordinator.process(manifest, token, transport or gateway_transport())
    if any(record["status"] not in ("completed", "failed") for record in records):
        return "running"
    if any(not record["released"] for record in records):
        return "cleanup_pending"
    payload = batch_results.build(manifest, records)
    envelope = secure_result_channel.seal(payload, manifest["runner_public_key"].encode("ascii"),
                                          request_identity(manifest), signing_key)
    github_result_outbox.put(run_id, attempt, manifest["workflow_sha"], envelope)
    return "delivered" if deliver(run_id, attempt, token) else "delivery_pending"
