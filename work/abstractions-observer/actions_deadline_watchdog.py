#!/usr/bin/env python3
"""Cancel only over-age Projects abstraction runs, including queued runs."""
import datetime
import json
import logging
import sqlite3
import zipfile
import os
import urllib.error
import urllib.request

BASE = 'https://api.github.com/repos/KikiKari/Projects/actions'
WORKFLOW = 'abstraktionen.yml'
MAX_AGE_SECONDS = 5 * 60 * 60
ACTIVE = ('queued', 'in_progress', 'waiting', 'pending')
LOG = logging.getLogger('actions-deadline-watchdog')


def request_json(url, token, *, method='GET'):
    req = urllib.request.Request(url, data=b'' if method == 'POST' else None, method=method,
        headers={'Authorization':'Bearer ' + token, 'Accept':'application/vnd.github+json',
                 'User-Agent':'openclaw-actions-deadline-watchdog'})
    with urllib.request.urlopen(req, timeout=20) as response:
        data = response.read(2_000_001)
        if len(data) > 2_000_000:
            raise ValueError('response_too_large')
        return json.loads(data) if data else {}


def poll(token, *, now=None, request=request_json):
    if not token:
        raise ValueError('github_credential_missing')
    now = now or datetime.datetime.now(datetime.timezone.utc)
    seen = set(); outcomes = []
    for status in ACTIVE:
        for page in range(1, 101):
            data = request(f'{BASE}/workflows/{WORKFLOW}/runs?status={status}&per_page=100&page={page}', token)
            runs = data.get('workflow_runs') if isinstance(data, dict) else None
            if not isinstance(runs, list): raise ValueError('invalid_github_response')
            for run in runs:
                rid, created = run.get('id'), run.get('created_at')
                if not isinstance(rid, int) or not isinstance(created, str) or rid in seen: continue
                seen.add(rid)
                try: started = datetime.datetime.fromisoformat(created.replace('Z', '+00:00'))
                except ValueError: continue
                if started.tzinfo is None: continue
                age = (now-started).total_seconds()
                if age < MAX_AGE_SECONDS:
                    if status in ('queued', 'waiting', 'pending') and age >= 3600:
                        outcomes.append((rid, 'workflow_queue_wait_long'))
                    if status == 'in_progress':
                        try:
                            for job_page in range(1, 101):
                                response = request(f'{BASE}/runs/{rid}/jobs?per_page=100&page={job_page}', token)
                                jobs = response.get('jobs') if isinstance(response, dict) else None
                                if not isinstance(jobs, list): raise ValueError('invalid_github_response')
                                for job in jobs:
                                    for step in job.get('steps', []):
                                        if step.get('status') != 'in_progress' or not step.get('started_at'): continue
                                        when = datetime.datetime.fromisoformat(step['started_at'].replace('Z', '+00:00'))
                                        if when.tzinfo is None or (now-when).total_seconds() < 1800: continue
                                        if step.get('name') == 'Gateway-Auftrag vorbereiten':
                                            outcomes.append((rid, 'workflow_source_preparation_slow'))
                                        elif step.get('name') == 'Ergebnis empfangen und pruefen':
                                            outcomes.append((rid, 'workflow_gateway_result_wait_long'))
                                if len(jobs) < 100: break
                            else: raise ValueError('pagination_limit')
                        except (urllib.error.URLError, OSError, ValueError, TypeError, AttributeError):
                            outcomes.append((rid, 'watchdog_job_inspection_unavailable'))
                    continue
                try:
                    request(f'{BASE}/runs/{rid}/cancel', token, method='POST')
                    outcomes.append((rid, 'workflow_run_age_exceeded' if status == 'in_progress' else 'workflow_queue_delay_exceeded'))
                except urllib.error.HTTPError as exc:
                    outcomes.append((rid, 'already_terminal' if exc.code == 409 else 'cancel_failed'))
                except (urllib.error.URLError, OSError, ValueError):
                    outcomes.append((rid, 'cancel_failed'))
            if len(runs)<100: break
        else: raise ValueError('pagination_limit')
    return outcomes


def main():
    logging.basicConfig(level=logging.INFO,format='%(asctime)s %(levelname)s %(message)s')
    token = os.environ.get('GITHUB_TOKEN') or os.environ.get('GH_TOKEN') or os.environ.get('GH_ACCESS_TOKEN','')
    try:
        import dependabot_monitor
        for rid, status in poll(token):
            LOG.warning('run=%d status=%s', rid, status)
            dependabot_monitor.health('actions_watchdog', str(rid), status)
        from actions_batch_wakeup import wake
        LOG.info('batch_wakeup=%s', wake(token))
        dependabot_monitor.health('actions_watchdog', 'global', 'ok')
    except (urllib.error.URLError, OSError, ValueError, RuntimeError, KeyError, TypeError, sqlite3.Error, zipfile.BadZipFile) as exc:
        reason = str(exc) if isinstance(exc, ValueError) else ''
        if reason == 'github_credential_missing' or (isinstance(exc, urllib.error.HTTPError) and exc.code in (401, 403)):
            state = 'watchdog_github_auth_unavailable'
        elif reason == 'invalid_github_response':
            state = 'watchdog_github_response_invalid'
        elif reason == 'pagination_limit':
            state = 'watchdog_pagination_incomplete'
        else:
            state = 'watchdog_unavailable'
        LOG.error('watchdog_failed state=%s type=%s', state, type(exc).__name__)
        try:
            dependabot_monitor.health('actions_watchdog', 'global', state)
        except (sqlite3.Error, OSError, ValueError):
            LOG.error('watchdog_health_unavailable')
        return 1
    return 0
if __name__ == '__main__': raise SystemExit(main())
