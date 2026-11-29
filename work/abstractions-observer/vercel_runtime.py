"""Bounded Vercel runtime log collection; never persist provider log bodies."""
from __future__ import annotations
import json, os, subprocess
from pathlib import Path
CLI = Path('/home/openclaw/.openclaw/workspace/work/abstractions-observer/runtime-tools/node_modules/.bin/vercel')
SCOPE = 'openclaw-vercel-project'

def _call(project, token, since, cursor=None):
    if not token:
        return {'status': 'credentials_missing'}
    env = dict(os.environ, VERCEL_TOKEN=token)
    args = [str(CLI), '--scope', SCOPE, 'logs', 'runtime', '--project', project,
            '--since', since, '--limit', '100', '--json', '--non-interactive']
    if cursor:
        args = [str(CLI), '--scope', SCOPE, 'logs', '--next', cursor, '--json', '--non-interactive']
    try:
        p = subprocess.run(args, env=env, capture_output=True, text=True, timeout=45, check=False)
    except (OSError, subprocess.TimeoutExpired):
        return {'status': 'unavailable'}
    if p.returncode:
        message = (p.stderr + p.stdout).lower()
        if 'retention' in message and ('plan' in message or 'hobby' in message):
            return {'status': 'retention_limited'}
        return {'status': 'unavailable'}
    records, summary = [], None
    try:
        for line in p.stdout.splitlines():
            value = json.loads(line)
            if not isinstance(value, dict): raise ValueError()
            if value.get('type') == 'summary': summary = value
            else: records.append(value)
        if summary is None: raise ValueError()
    except (ValueError, TypeError):
        return {'status': 'invalid_response'}
    levels = {'error': 0, 'fatal': 0, 'warning': 0, 'info': 0}
    for row in records:
        level = str(row.get('level', '')).lower()
        if level in levels: levels[level] += 1
    pagination = summary.get('pagination') or {}
    return {'status': 'ok', 'levels': levels, 'count': len(records),
            'next': pagination.get('next') if isinstance(pagination, dict) else None,
            'excluded': bool(summary.get('excludedIntervals'))}

def collect(project, token):
    """Query the cron window; explicitly report an unobservable retention gap."""
    first = _call(project, token, '3h')
    limited = first['status'] == 'retention_limited'
    if limited: first = _call(project, token, '50m')
    if first['status'] != 'ok': return {'status': first['status'], 'retention_limited': limited}
    totals = dict(first['levels']); count = first['count']; cursor = first.get('next'); excluded = first['excluded']; pages=1
    seen=set()
    while cursor and cursor not in seen and pages < 10:
        seen.add(cursor); page = _call(project, token, '50m' if limited else '3h', cursor)
        if page['status'] != 'ok': return {'status': page['status'], 'retention_limited': limited, 'partial': True}
        for key in totals: totals[key] += page['levels'][key]
        count += page['count']; cursor = page.get('next'); excluded |= page['excluded']; pages += 1
    return {'status': 'ok', 'retention_limited': limited or excluded, 'levels': totals,
            'count': count, 'truncated': bool(cursor), 'pages': pages}
