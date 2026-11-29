import sqlite3
import unittest
import provider_catalog as catalog

class CatalogTest(unittest.TestCase):
    def test_catalog_entries_have_no_dates_times_or_ticket_references(self):
        import re
        pattern=re.compile(r'(?i)(?<!\d)(?:20\d{2}[-./]\d{1,2}[-./]\d{1,2}|\d{1,2}[./-]\d{1,2}[./-]20\d{2}|[0-2]\d:[0-5]\d(?::[0-5]\d)?)(?!\d)|\b0PE-\d+\b|linear\.app/[^\s)]+/issue/')
        db=sqlite3.connect(':memory:');catalog.initialise(db)
        for table in ('observer_error_catalog','observer_error_catalog_context','observer_language_catalog'):
            for row in db.execute('SELECT * FROM '+table):
                self.assertFalse(any(pattern.search(str(value)) for value in row if value is not None), (table,row[0]))
        for code, guidance in catalog.ISSUE_CATALOG_NOTES.items():
            self.assertIsNone(pattern.search(code+' '+guidance),code)

    def test_usage_limit_and_rate_limit_are_distinct_in_logs(self):
        from abstractions_observer import log_summary
        findings = log_summary('usage limit exceeded\nHTTP 429 too many requests')['findings']
        self.assertEqual({x['rule'] for x in findings}, {'provider_usage_limit', 'provider_rate_limit'})

    def test_known_limit_and_unknown_are_persisted(self):
        db=sqlite3.connect(':memory:')
        self.assertEqual(catalog.resolve(db,'usage_limit')['action'],'wait_for_quota_or_review_plan')
        self.assertFalse(catalog.resolve(db,'new_provider_code')['known'])
        self.assertEqual(db.execute("SELECT origin FROM observer_error_catalog WHERE code='new_provider_code'").fetchone()[0], 'observed')
    def test_worker_alias_uses_canonical_policy(self):
        db=sqlite3.connect(':memory:')
        plain=catalog.resolve(db,'provider_billing')
        prefixed=catalog.resolve(db,'gateway_worker_provider_billing')
        self.assertTrue(prefixed['known'])
        self.assertEqual((prefixed['priority'],prefixed['action']),(plain['priority'],plain['action']))
        self.assertEqual(prefixed['state'],'gateway_worker_provider_billing')

    def test_unknown_remains_unknown_on_repeated_observation(self):
        db=sqlite3.connect(':memory:')
        for _ in range(3):
            self.assertFalse(catalog.resolve(db,'gateway_worker_new_code')['known'])
        db.execute("UPDATE observer_error_catalog SET priority=2,action='manual_review' WHERE code='gateway_worker_new_code'")
        self.assertTrue(catalog.resolve(db,'gateway_worker_new_code')['known'])

    def test_linear_issue_limit_has_specific_policy(self):
        db = sqlite3.connect(':memory:')
        entry = catalog.resolve(db, 'linear_usage_limit')
        self.assertTrue(entry['known'])
        self.assertEqual(entry['priority'], 2)
        self.assertEqual(entry['action'], 'review_linear_issue_limit_and_plan')

    def test_previously_unknown_code_is_promoted_without_overwriting_custom_policy(self):
        db=sqlite3.connect(':memory:')
        catalog.initialise(db)
        db.execute("DELETE FROM observer_error_catalog WHERE code='source_target_ineligible'")
        db.execute("INSERT INTO observer_error_catalog VALUES ('source_target_ineligible',3,'investigate_unknown','observed')")
        catalog.initialise(db)
        self.assertEqual(db.execute("SELECT priority,action,origin FROM observer_error_catalog WHERE code='source_target_ineligible'").fetchone(),(4,'exclude_ineligible_target','builtin'))
        db.execute("UPDATE observer_error_catalog SET priority=2,action='manual_review',origin='observed' WHERE code='source_target_ineligible'")
        catalog.initialise(db)
        self.assertEqual(db.execute("SELECT priority,action,origin FROM observer_error_catalog WHERE code='source_target_ineligible'").fetchone(),(2,'manual_review','observed'))

    def test_local_extension_is_preserved(self):
        db=sqlite3.connect(':memory:')
        catalog.initialise(db)
        db.execute("UPDATE observer_error_catalog SET priority=1,action='escalate' WHERE code='usage_limit'")
        self.assertEqual(catalog.resolve(db,'usage_limit')['action'],'escalate')

    def test_verified_submodule_exception_is_narrow(self):
        from unittest.mock import patch
        from abstractions_observer import vercel_log
        events = [{"type": "warning", "payload": {"text": "Warning: Failed to fetch one or more git submodules"}}]
        with patch("abstractions_observer.get_json", return_value=(events, b"[]")):
            args = dict(repo="KikiKari/OpenClaw", sha="c03a134ec894c321af5709a045be588d5c557e00", project="abstractions", state="READY")
            allowed = vercel_log("id", "token", **args)
            self.assertEqual(allowed["findings"], [])
            self.assertEqual(allowed["warnings"], 1)
            args["sha"] = "other"
            self.assertEqual(vercel_log("id", "token", **args)["findings"][0]["rule"], "git_submodule_fetch")
            args["sha"] = "c03a134ec894c321af5709a045be588d5c557e00"
            args["state"] = "ERROR"
            self.assertEqual(vercel_log("id", "token", **args)["findings"][0]["rule"], "git_submodule_fetch")

    def test_language_catalog_indexes_all_manifest_languages(self):
        from github_actions_inbox import LANGUAGES
        db = sqlite3.connect(':memory:')
        catalog.initialise(db)
        self.assertEqual({row[0] for row in db.execute('SELECT language FROM observer_language_catalog')}, LANGUAGES)
        catalog.initialise(db)
        self.assertEqual(db.execute('SELECT count(*) FROM observer_language_catalog').fetchone()[0], 16)

    def test_session_and_runtime_log_rules_are_distinct(self):
        from abstractions_observer import log_summary
        result=log_summary('TIMEOUT: node invoke timed out\nsource-claim failed: claim-owned\nNode.js 20 is deprecated. actions/checkout@v4')
        self.assertEqual({f['rule'] for f in result['findings']}, {'node_invoke_timeout','session_claim_owned','actions_node20_deprecated'})
        self.assertEqual(catalog.policy('node_invoke_timeout')['action'],'query_same_attempt')

    def test_each_log_finding_has_policy(self):
        from abstractions_observer import FINDING_RULES
        self.assertEqual([rule for rule, _, _ in FINDING_RULES if rule not in catalog.POLICIES], [])
