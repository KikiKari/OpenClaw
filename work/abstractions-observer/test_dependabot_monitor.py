import io
import json
import sqlite3
import unittest
import urllib.error
from unittest.mock import patch
import dependabot_monitor as monitor

class Response:
    def __init__(self, payload, link=""):
        self.payload = json.dumps(payload).encode()
        self.headers = {"Link": link}
    def __enter__(self): return self
    def __exit__(self, *args): pass
    def read(self, size): return self.payload

class MonitorTests(unittest.TestCase):
    def test_pagination_and_severity(self):
        def item(n): return {'number': n, 'security_vulnerability': {'severity': 'moderate', 'package': {'name': 'demo'}}}
        with patch.object(monitor.urllib.request, 'urlopen', side_effect=[Response([item(i) for i in range(1,101)], '<https://api.github.com/repos/KikiKari/Projects/dependabot/alerts?after=abc>; rel="next"'), Response([item(101)])]):
            alerts = monitor.fetch('KikiKari/Projects', 'private')
        self.assertEqual(len(alerts), 101)
        self.assertEqual(alerts[-1]['severity'], 'medium')
        self.assertEqual(alerts[-1]['url'], 'https://github.com/KikiKari/Projects/security/dependabot/101')

    def test_failure_classification(self):
        error = urllib.error.HTTPError('https://example.invalid', 403, '', {'x-ratelimit-remaining': '0'}, None)
        self.assertEqual(monitor.classify(error), ('rate_limited', 403))
        self.assertEqual(monitor.classify(ValueError('linear_usage_limit')), ('linear_usage_limit', None))
        for code in ('linear_rate_limit','linear_permission','linear_invalid_input','linear_unknown'):
            self.assertEqual(monitor.classify(ValueError(code)), (code, None))
        self.assertEqual(monitor.classify(urllib.error.URLError('offline')), ('transport_error', None))

    def test_disabled_alerts_are_distinct_from_permission_and_rate_limit(self):
        def make_error(message, headers=None):
            return urllib.error.HTTPError('https://api.github.com/example', 403, '', headers or {},
                                          io.BytesIO(json.dumps({'message': message}).encode()))
        with patch.object(monitor.urllib.request, 'urlopen', side_effect=make_error('Dependabot alerts are disabled for this repository')):
            with self.assertRaises(monitor.DependabotAlertsDisabled) as caught:
                monitor.fetch('KikiKari/Projects', 'test')
        self.assertEqual(monitor.classify(caught.exception), ('dependabot_alerts_disabled', 403))
        with patch.object(monitor.urllib.request, 'urlopen', side_effect=make_error('Resource not accessible')):
            with self.assertRaises(urllib.error.HTTPError) as caught:
                monitor.fetch('KikiKari/Projects', 'test')
        self.assertEqual(monitor.classify(caught.exception), ('permission_denied', 403))
        caught.exception.close()
        with patch.object(monitor.urllib.request, 'urlopen', side_effect=make_error('Dependabot disabled', {'x-ratelimit-remaining': '0'})):
            with self.assertRaises(urllib.error.HTTPError) as caught:
                monitor.fetch('KikiKari/Projects', 'test')
        self.assertEqual(monitor.classify(caught.exception), ('rate_limited', 403))
        caught.exception.close()

    def test_successful_empty_result_closes_observation_only(self):
        db = sqlite3.connect(':memory:')
        class Shared:
            def __enter__(self): return db
            def __exit__(self, *args): db.commit()
        with patch.object(monitor, 'connect', side_effect=Shared):
            monitor.save('KikiKari/Projects', [{'number': 1, 'severity': 'high', 'package': 'demo', 'url': 'https://example.invalid'}])
            monitor.save('KikiKari/Projects', [])
        self.assertEqual(db.execute('select is_open from dependabot_alerts').fetchone()[0], 0)

if __name__ == '__main__': unittest.main()
