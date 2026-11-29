"""Read and persist Dependabot alerts and sanitized provider health."""
import json
import re
import urllib.parse
import time
import urllib.error
import urllib.request

from observation_queue import connect
import provider_catalog

REPOSITORIES = ("KikiKari/OpenClaw", "KikiKari/Projects")
PRIORITIES = {"critical": 1, "high": 2, "medium": 3, "low": 4, "unknown": 3}


class DependabotAlertsDisabled(ValueError):
    """GitHub explicitly reported disabled Dependabot alerts; no response body is retained."""



def init(db):
    db.execute("CREATE TABLE IF NOT EXISTS provider_health (provider TEXT, scope TEXT, state TEXT, priority INTEGER, http_status INTEGER, updated_at INTEGER, occurrences INTEGER, PRIMARY KEY(provider,scope))")
    db.execute("CREATE TABLE IF NOT EXISTS dependabot_alerts (repository TEXT, number INTEGER, severity TEXT, package TEXT, url TEXT, last_seen INTEGER, is_open INTEGER NOT NULL DEFAULT 1, PRIMARY KEY(repository,number))")


def health(provider, scope, state, http_status=None):
    with connect() as db:
        init(db)
        priority = provider_catalog.resolve(db, state)["priority"]
        db.execute("INSERT INTO provider_health VALUES (?,?,?,?,?,?,1) ON CONFLICT(provider,scope) DO UPDATE SET state=excluded.state, priority=excluded.priority, http_status=excluded.http_status, updated_at=excluded.updated_at, occurrences=provider_health.occurrences+1", (provider, scope, state, priority, http_status, int(time.time())))


def classify(error):
    if isinstance(error, DependabotAlertsDisabled):
        return 'dependabot_alerts_disabled', 403
    if isinstance(error, urllib.error.HTTPError):
        headers = error.headers or {}
        if error.code == 429 or (error.code == 403 and headers.get('x-ratelimit-remaining') == '0'):
            return 'rate_limited', error.code
        if error.code == 402:
            return 'payment_required', error.code
        if error.code in (401, 403):
            return 'permission_denied', error.code
        return 'http_error', error.code
    if isinstance(error, ValueError) and str(error) in {'linear_usage_limit', 'linear_rate_limit', 'linear_permission', 'linear_invalid_input', 'linear_unknown'}:
        return str(error), None
    return 'transport_error', None


def fetch(repository, token):
    if repository not in REPOSITORIES:
        raise ValueError('unsupported repository')
    if not token:
        raise ValueError('credential unavailable')
    alerts = []
    endpoint = f'https://api.github.com/repos/{repository}/dependabot/alerts'
    url = endpoint + '?state=open&per_page=100'
    for page in range(1, 101):
        request = urllib.request.Request(url, headers={'Authorization': 'Bearer ' + token, 'Accept': 'application/vnd.github+json', 'X-GitHub-Api-Version': '2022-11-28', 'User-Agent': 'abstractions-observer'})
        try:
            with urllib.request.urlopen(request, timeout=20) as response:
                raw = response.read(5_000_001)
                links = response.headers.get("Link", "")
        except urllib.error.HTTPError as error:
            # A 403 is not proof of a missing scope: GitHub also uses it for
            # disabled alerts. Inspect only a bounded structured error message.
            if error.code == 403 and (error.headers or {}).get('x-ratelimit-remaining') != '0':
                try:
                    body = json.loads(error.read(8192))
                    message = body.get('message', '') if isinstance(body, dict) else ''
                    if isinstance(message, str) and 'dependabot' in message.lower() and 'disabled' in message.lower():
                        error.close()
                        raise DependabotAlertsDisabled('dependabot_alerts_disabled') from None
                except (UnicodeDecodeError, json.JSONDecodeError, OSError):
                    pass
            raise
        if len(raw) > 5_000_000:
            raise ValueError('response too large')
        data = json.loads(raw)
        if not isinstance(data, list):
            raise ValueError('invalid alerts response')
        for item in data:
            number = item.get('number')
            if not isinstance(number, int) or number < 1:
                raise ValueError('invalid alert number')
            severity = str((item.get('security_vulnerability') or {}).get('severity') or 'unknown').lower()
            severity = 'medium' if severity == 'moderate' else severity
            if severity not in PRIORITIES:
                severity = 'unknown'
            package = str(((item.get('security_vulnerability') or {}).get('package') or {}).get('name') or '')[:200]
            alerts.append({'number': number, 'severity': severity, 'package': package, 'url': f'https://github.com/{repository}/security/dependabot/{number}'})
        match = re.search(r'<([^>]+)>;\s*rel="next"', links)
        if not match:
            return alerts
        url = match.group(1)
        parsed = urllib.parse.urlsplit(url)
        if parsed.scheme != 'https' or parsed.netloc != 'api.github.com' or parsed.path != urllib.parse.urlsplit(endpoint).path:
            raise ValueError('invalid pagination link')
    raise ValueError('pagination limit reached')


def save(repository, alerts):
    now = int(time.time())
    with connect() as db:
        init(db)
        columns = {row[1] for row in db.execute("PRAGMA table_info(dependabot_alerts)")}
        if "is_open" not in columns:
            db.execute("ALTER TABLE dependabot_alerts ADD COLUMN is_open INTEGER NOT NULL DEFAULT 1")
        db.execute("UPDATE dependabot_alerts SET is_open=0 WHERE repository=?", (repository,))
        for alert in alerts:
            db.execute('INSERT INTO dependabot_alerts (repository,number,severity,package,url,last_seen,is_open) VALUES (?,?,?,?,?,?,1) ON CONFLICT(repository,number) DO UPDATE SET severity=excluded.severity,package=excluded.package,url=excluded.url,last_seen=excluded.last_seen,is_open=1', (repository, alert['number'], alert['severity'], alert['package'], alert['url'], now))
