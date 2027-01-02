"""Gateway-authenticated transport with manager-owned attempt records.

An attempt is saved before submission. If its outcome is uncertain, subsequent
calls only query the same node and attempt; they do not submit it again.
"""
from __future__ import annotations

import json
import logging
import subprocess
import os
import re
from pathlib import Path
import time
import urllib.error
import urllib.parse
import urllib.request
import uuid

from model_phases import can_retry_failed


def stage_source(job):
    """Send only the original document to an operator-pinned SSH destination."""
    import gzip
    import hashlib
    node = job["selected_node"]
    if not re.fullmatch(r"node[1-6]", node):
        raise ValueError("invalid node")
    prefix = "ABSTRACTIONS_SSH_" + node.upper()
    directory = Path(__file__).resolve().parent / "ssh-transfer"
    config = directory / "config"
    mapping = json.loads((directory / "devices.json").read_text(encoding="utf-8")) if config.exists() else {}
    alias = node if node in mapping else os.getenv(prefix, "")
    if not re.fullmatch(r"[a-zA-Z0-9][a-zA-Z0-9_.-]*", alias) or mapping.get(node, os.getenv(prefix + "_DEVICE")) != job["selected_device_id"]:
        raise ValueError("missing pinned SSH mapping")
    wire = dict(job)
    source = wire.pop("source_text")
    raw = wire.pop("original_source_text", source).encode("utf-8")
    sha = hashlib.sha256(raw).hexdigest()
    if len(raw) > 100_000_000 or sha != job["source_sha256"]:
        raise ValueError("invalid source")
    if "source_contract_version" in job:
        if (job["source_contract_version"] != 2 or job.get("correction_rule") != "strip_utf8_bom_v1"
                or job["source_language"] != "python" or not raw.startswith(b"\xef\xbb\xbf")
                or raw[3:] != source.encode() or hashlib.sha256(raw[3:]).hexdigest() != job["payload_sha256"]):
            raise ValueError("invalid correction")
    elif raw != source.encode():
        raise ValueError("unexpected source correction")
    wire["source_transfer"] = "ssh-gzip-v1"
    if len(json.dumps(wire).encode()) > 1_990_000:
        raise ValueError("metadata too large")
    attempt = str(uuid.UUID(job["attempt_id"]))
    header = (node + " " + attempt + " " + sha + "\n").encode()
    result = subprocess.run(["ssh", *(["-F", str(config)] if config.exists() else []), "-T", "-oBatchMode=yes", "-oStrictHostKeyChecking=yes",
                             "-oClearAllForwardings=yes", alias, "abstractions-receive"],
                            input=header + gzip.compress(raw, compresslevel=1), stdout=subprocess.PIPE,
                            check=True, timeout=600)
    if result.stdout.strip() != sha.encode():
        raise ValueError("invalid SSH receipt")
    return wire


class TransportUnresolved(RuntimeError):
    pass


FAILURE_REASONS = frozenset(('provider_billing', 'provider_authentication', 'provider_permission',
    'provider_rate_limit', 'provider_invalid_request', 'provider_model_unavailable', 'provider_server_error',
    'provider_timeout', 'provider_transport', 'provider_invalid_response', 'provider_http_error',
    'provider_response_too_large', 'provider_invalid_json', 'provider_missing_fields',
    'provider_incomplete_finish', 'provider_empty_content', 'provider_usage_limit',
    'worker_failed', 'worker_input_or_system', 'source_transfer_failed', 'worker_invalid_job', 'worker_node_mismatch',
    'worker_credential_missing', 'worker_invalid_settings', 'worker_response_too_large', 'worker_exit_nonzero',
    'worker_unavailable', 'worker_job_already_admitted', 'worker_capacity', 'node_process_restarted',
    'worker_invalid_response', 'source_correction_unsupported', 'source_correction_source_hash_mismatch',
    'source_correction_corrected_hash_mismatch', 'source_correction_rejected'))


def failure_reason(status):
    reason = status.get('reason') if isinstance(status, dict) else None
    return reason if isinstance(reason, str) and reason in FAILURE_REASONS else 'unspecified'


def safe_diagnostics(status):
    raw = status.get('diagnostics', []) if isinstance(status, dict) else []
    if not isinstance(raw, list): return []
    result = []
    for item in raw[:48]:
        if not isinstance(item, dict): continue
        model, provider, reason = item.get('model'), item.get('provider'), item.get('reason')
        if (not isinstance(model, str) or not re.fullmatch(r'[A-Za-z0-9_.:/-]{1,160}', model)
            or provider not in ('openai', 'openrouter', 'ollama', 'docker') or reason not in FAILURE_REASONS):
            continue
        detail = {'model': model, 'provider': provider, 'reason': reason}
        code = item.get('http_status')
        if type(code) is int and 100 <= code <= 599: detail['http_status'] = code
        result.append(detail)
    return result


def log_diagnostics(node, status):
    if node not in ('node1', 'node2', 'node3', 'node4', 'node5', 'node6'): return
    for item in safe_diagnostics(status):
        logging.getLogger('abstractions').warning('provider_detail node=%s model=%s provider=%s reason=%s http=%s',
            node, item['model'], item['provider'], item['reason'], item.get('http_status', 0))


def gateway_token():
    """Use the local Gateway credential without changing its configuration."""
    token = os.environ.get('OPENCLAW_GATEWAY_TOKEN', '').strip()
    if token:
        return token
    path = Path(os.environ.get('OPENCLAW_CONFIG_PATH') or Path.home() / '.openclaw/openclaw.json')
    try:
        config = json.loads(path.read_text(encoding='utf-8'))
        token = config.get('gateway', {}).get('auth', {}).get('token')
    except (OSError, ValueError, TypeError, AttributeError):
        return ''
    return token.strip() if isinstance(token, str) and not token.startswith('${') else ''


class GatewayTransport:
    def __init__(self, state, save, url, token, *, timeout=3900, interval=3,
                 opener=urllib.request.urlopen, clock=time.monotonic, sleep=time.sleep):
        parsed = urllib.parse.urlsplit(url)
        if parsed.scheme not in ('http', 'https') or not parsed.hostname:
            raise ValueError('invalid Gateway URL')
        if parsed.scheme == 'http' and parsed.hostname not in ('127.0.0.1', 'localhost', '::1'):
            raise ValueError('unencrypted Gateway must use loopback')
        if not token.strip() or timeout <= 0 or interval <= 0:
            raise ValueError('Gateway token and positive timeouts required')
        self.state, self.save, self.url, self.token = state, save, url, token.strip()
        self.timeout, self.interval, self.opener, self.clock, self.sleep = timeout, interval, opener, clock, sleep

    def _request(self, node, request, device_id=None):
        payload = json.dumps({'node': node, 'device_id': device_id, 'request': request}, ensure_ascii=False).encode('utf-8')
        req = urllib.request.Request(self.url, data=payload, headers={
            'Authorization': 'Bearer ' + self.token, 'Content-Type': 'application/json'})
        try:
            with self.opener(req, timeout=150 if node == 'node4' else 40) as result:
                raw = result.read(4_000_001)
            if len(raw) > 4_000_000:
                raise ValueError('response too large')
            data = json.loads(raw)
            if not isinstance(data, dict) or 'result' not in data:
                raise ValueError('invalid gateway response')
            if device_id is not None and data.get('device_id') != device_id:
                raise ValueError('gateway device identity mismatch')
            return data['result']
        except (OSError, ValueError, urllib.error.URLError) as error:
            raise TransportUnresolved('Gateway request failed') from error

    def available(self):
        result = self._request('node1', {'operation': 'availability'})
        if not isinstance(result, dict):
            raise TransportUnresolved('invalid node availability')
        return result

    def _release(self, original, entry):
        if entry.get('released'):
            return
        try:
            result = self._request(original['selected_node'], {'operation': 'release',
                'job_id': original['job_id'], 'attempt_id': original['attempt_id']}, original['selected_device_id'])
        except TransportUnresolved:
            return  # Retry cleanup later; the result is durable in manager state.
        if (isinstance(result, dict) and result.get('status') == 'released' and
            all(result.get(key) == original[key] for key in ('job_id', 'attempt_id', 'selected_node', 'target_language'))):
            entry['released'] = True
            self.save(self.state)

    def release_pending(self):
        for entry in self.state.get('auftraege', {}).values():
            if (isinstance(entry, dict) and entry.get('status') in ('completed', 'rejected', 'failed')
                and isinstance(entry.get('job'), dict)):
                self._release(entry['job'], entry)

    def reject(self, job, reason):
        """Record a completed response rejected by validation, before retrying it."""
        key = job['source_sha256'] + ':' + job['target_language']
        entry = self.state.get('auftraege', {}).get(key)
        if not isinstance(entry, dict) or entry.get('status') != 'completed':
            return
        if entry.get('job', {}).get('attempt_id') != job.get('attempt_id'):
            raise TransportUnresolved('rejected attempt identity mismatch')
        entry['status'] = 'rejected'
        entry['validation_error'] = str(reason)[:500]
        self.save(self.state)

    def __call__(self, job):
        if not job.get('source_sha256') or not job.get('target_language') or not job.get('selected_device_id'):
            raise ValueError('missing source identity')
        key = job['source_sha256'] + ':' + job['target_language']
        entries = self.state.setdefault('auftraege', {})
        entry = entries.get(key)
        # A terminal worker failure may advance to a *different* explicit
        # model phase after release. Unknown/in-flight attempts never do.
        next_phase = can_retry_failed(entry, job.get('model_phase'))
        if isinstance(entry, dict) and (entry.get('status') == 'rejected' or next_phase):
            self._release(entry['job'], entry)
            if not entry.get('released'):
                raise TransportUnresolved('previous attempt release is unresolved')
            previous = entry
            original = dict(job, attempt_id=str(uuid.uuid4()))
            entry = {'job': original, 'status': 'submitted',
                     'previous_attempts': previous.get('previous_attempts', []) + [{
                         'job_id': previous['job'].get('job_id'),
                         'attempt_id': previous['job'].get('attempt_id'),
                         'selected_node': previous['job'].get('selected_node'),
                         'status': previous.get('status'),
                         'model_phase': previous['job'].get('model_phase'),
                         'validation_error': previous.get('validation_error'),
                     }]}
            entries[key] = entry
            self.save(self.state)
            fresh = True
        else:
            fresh = entry is None
        if entry is None:
            original = dict(job, attempt_id=str(uuid.uuid4()))
            entry = {'job': original, 'status': 'submitted'}
            entries[key] = entry
            # If this write fails there must be no remote submission.
            self.save(self.state)
        original = entry['job']
        # The dispatcher verifies the job object after transport returns.
        job.update(original)
        if entry.get('response') is not None:
            self._release(original, entry)
            return entry['response']
        if entry.get('status') == 'failed':
            raise TransportUnresolved('attempt requires reconciliation')
        status = None
        if fresh:
            wire = original
            envelope = {'node': original['selected_node'], 'device_id': original['selected_device_id'],
                        'request': {'operation': 'execute', 'job': original}}
            if len(json.dumps(envelope, ensure_ascii=False).encode()) > 2_000_000:
                try:
                    wire = stage_source(original)
                except (KeyError, ValueError, OSError, subprocess.SubprocessError) as error:
                    entry.update(status='failed', failure_reason='source_transfer_failed',
                                 failed_at=time.time(), released=True)
                    self.save(self.state)
                    raise TransportUnresolved('worker_failed:source_transfer_failed') from error
            try:
                status = self._request(original['selected_node'], {'operation': 'execute', 'job': wire},
                                       original['selected_device_id'])
            except TransportUnresolved:
                pass  # The request may have been accepted. Query, never resend.
        deadline = self.clock() + self.timeout
        while True:
            if status is None:
                status = self._request(original['selected_node'], {'operation': 'status',
                    'job_id': original['job_id'], 'attempt_id': original['attempt_id']}, original['selected_device_id'])
            if not isinstance(status, dict):
                raise TransportUnresolved('attempt is not known by the node')
            if any(status.get(k) != original[k] for k in ('job_id', 'attempt_id', 'selected_node', 'target_language')):
                raise TransportUnresolved('status identity mismatch')
            state = status.get('status')
            if state == 'completed':
                response = status.get('response')
                if (not isinstance(response, dict) or response.get('status') != 'ok' or
                    any(response.get(k) != original[k] for k in ('job_id', 'selected_node', 'target_language')) or
                    not isinstance(response.get('code'), str) or not response['code'].strip()):
                    raise TransportUnresolved('invalid translation result')
                entry['response'] = response
                entry['status'] = 'completed'
                self.save(self.state)
                log_diagnostics(original['selected_node'], response)
                self._release(original, entry)
                return response
            if state in ('failed', 'unknown'):
                entry['status'] = state
                entry['failure_reason'] = failure_reason(status)
                entry['diagnostics'] = safe_diagnostics(status)
                if state == 'failed':
                    entry['failed_at'] = time.time()
                self.save(self.state)
                log_diagnostics(original['selected_node'], status)
                if state == 'failed':
                    self._release(original, entry)
                raise TransportUnresolved('worker_' + state + ':' + entry['failure_reason'])
            if state != 'running' or self.clock() >= deadline:
                raise TransportUnresolved('attempt is unresolved')
            self.sleep(self.interval)
            status = None
