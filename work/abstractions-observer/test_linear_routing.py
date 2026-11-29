import unittest
from unittest.mock import patch
import linear_reporter as reporter

class RoutingTests(unittest.TestCase):
    def setUp(self):
        self.p = patch.object(reporter, "triage_state_id", return_value="triage")
        self.p.start(); self.addCleanup(self.p.stop)
    def test_http_400_graphql_free_issue_limit(self):
        import io, json, urllib.error
        body=json.dumps({'errors':[{'message':"You've exceeded the free issue limit for this workspace"}]}).encode()
        error=urllib.error.HTTPError('https://api.linear.app/graphql',400,'bad request',{},io.BytesIO(body))
        with patch.dict('os.environ', {'LINEAR_API':'test'}), patch.object(reporter.urllib.request,'urlopen',side_effect=error):
            with self.assertRaisesRegex(ValueError, '^linear_usage_limit$'):
                reporter.graphql('query { viewer { id } }', {})

    def test_batch_health_remains_a_run_scoped_finding(self):
        event={'id':'42/1','url':'https://github.com/KikiKari/Projects/actions/runs/42','rule':'node_pending_no_eligible_target','priority':'high'}
        with patch.object(reporter,'_summary_run','observer-run'), patch.object(reporter,'queue_summary',return_value='queued') as queue:
            self.assertEqual(reporter.report('KikiKari/Projects','gateway-batch',{'gateway_batch_events':[event]}),'queued')
        record=queue.call_args.args[2][0]
        self.assertEqual((record['source'],record['id'],record['rule']),('Gateway-Batch','42/1','node_pending_no_eligible_target'))

    def test_validation_dependency_identifier_is_bounded_and_safe(self):
        def one(module):
            event={'language':'perl5','module':module,'rule':'syntax_checker_missing_dependency','priority':'medium'}
            with patch.object(reporter,'_summary_run','run'), patch.object(reporter,'queue_summary',return_value='queued') as queue:
                reporter.report('KikiKari/OpenClaw','manager-validation',{'manager_validation_events':[event]})
                return queue.call_args.args[2][0]['id']
        self.assertEqual(one('Foo::Bar'),'perl5/Foo::Bar')
        self.assertEqual(one('/private/file'),'perl5')
        self.assertEqual(one('X'*161),'perl5')

    def test_validation_modules_use_distinct_issue_identities(self):
        records=[{'source':'Manager-Sprachpruefung','id':'perl5/Foo::Bar','rule':'syntax_checker_missing_dependency','priority':'medium'},
                 {'source':'Manager-Sprachpruefung','id':'perl5/Other::Module','rule':'syntax_checker_missing_dependency','priority':'medium'}]
        overview={'project':{'id':reporter.PROJECT_IDS['abstractions']}}
        created={'issueCreate':{'success':True,'issue':{'identifier':'0PE-999','state':{'type':'triage'}}}}
        with patch.object(reporter,'matching_issue',return_value=None), patch.object(reporter,'critical_activity'), patch.object(reporter,'graphql',side_effect=[overview,created,overview,created]) as api:
            reporter.deliver_individual('KikiKari/OpenClaw','manager-validation',records)
        mutations=[call.args[1]['input'] for call in api.call_args_list if 'input' in call.args[1]]
        self.assertEqual(len(mutations),2)
        self.assertNotEqual(mutations[0]['id'],mutations[1]['id'])
        self.assertIn('Foo::Bar',mutations[0]['description'])
        self.assertIn('Other::Module',mutations[1]['description'])

    def test_project_routing(self):
        self.assertEqual(reporter.project_for({'rule':'npm_unknown_config'}), reporter.PROJECT_IDS['sonstiges'])
        self.assertEqual(reporter.project_for({'rule':'deployment_failure','project':'weather-check'}), reporter.PROJECT_IDS['weather-check'])
        self.assertEqual(reporter.project_for({'rule':'workflow_failure'}), reporter.PROJECT_IDS['abstractions'])
        self.assertEqual(reporter.project_for({'rule':'vercel_deployment_rate_limited','project':'weather-check'}), reporter.PROJECT_IDS['weather-check'])
        self.assertEqual(reporter.project_for({'rule':'vercel_deployment_rate_limited','project':'unmapped'}), reporter.PROJECT_IDS['sonstiges'])

    def test_existing_terminal_issue_is_not_reopened_or_duplicated(self):
        issue={'identifier':'0PE-123','state':{'type':'duplicate'}}
        result={'github_actions':[{'id':7,'status':'completed','conclusion':'failure'}]}
        with patch.object(reporter,'matching_issue',return_value=issue), patch.object(reporter,'graphql',return_value={'project':{'id':reporter.PROJECT_IDS['abstractions'],'name':'Abstraction-Manager'}}) as api:
            out=reporter.report('KikiKari/Projects','a'*40,result)
        self.assertEqual(out[0]['status'],'duplicate')
        self.assertEqual(api.call_count,1)

    def test_new_issue_uses_project_and_stable_identity(self):
        result={'vercel_deployments':[{'id':'d1','project':'weather-check','state':'ERROR'}]}
        response={'issueCreate':{'success':True,'issue':{'identifier':'0PE-999','state':{'type':'unstarted'}}}}
        with patch.object(reporter,'matching_issue',return_value=None), patch.object(reporter,'critical_activity',return_value='created'), patch.object(reporter,'graphql',side_effect=[{'project':{'id':reporter.PROJECT_IDS['weather-check']}},response,{'project':{'id':reporter.PROJECT_IDS['weather-check']}},response]) as api:
            reporter.report('KikiKari/Projects','b'*40,result)
            first=api.call_args.args[1]['input']
            reporter.report('KikiKari/Projects','b'*40,result)
            second=api.call_args.args[1]['input']
        self.assertEqual(first['id'],second['id'])
        self.assertEqual(first['projectId'],reporter.PROJECT_IDS['weather-check'])
        self.assertNotIn('0PE-277',first['description'])

    def test_critical_activity_reuses_existing_update(self):
        marker='observer-finding:abc'
        import hashlib
        activity='observer-critical:'+hashlib.sha256(marker.encode()).hexdigest()
        response={'projectUpdates':{'nodes':[{'body':'<!-- '+activity+' -->'}], 'pageInfo':{'hasNextPage':False}}}
        with patch.object(reporter,'graphql',return_value=response) as api:
            status=reporter.critical_activity(reporter.PROJECT_IDS['abstractions'],marker,{'identifier':'0PE-1'})
        self.assertEqual(status,'existing')
        self.assertEqual(api.call_count,1)

    def test_normal_high_finding_creates_project_activity(self):
        issue={'identifier':'0PE-123','state':{'type':'started'}}
        response={'project':{'id':reporter.PROJECT_IDS['abstractions']}}
        with patch.object(reporter,'matching_issue',return_value=issue), patch.object(reporter,'graphql',return_value=response), patch.object(reporter,'critical_activity') as activity:
            reporter.report('KikiKari/Projects','a'*40,{'github_actions':[{'id':7,'status':'completed','conclusion':'failure'}]})
        activity.assert_called_once()

class TriageTests(unittest.TestCase):
    def setUp(self):
        self.p = patch.object(reporter, "triage_state_id", return_value="triage")
        self.p.start(); self.addCleanup(self.p.stop)
    def test_triage_pages_are_summarized_by_project_without_descriptions(self):
        import tempfile, json
        from pathlib import Path
        import observation_queue
        pages = [{'issues': {'nodes': [{'identifier':'0PE-1', 'title':'Observer: workflow cancelled – repo #1','state':{'type':'triage'},'project':{'id':'p'}}], 'pageInfo':{'hasNextPage':True,'endCursor':'next'}}},
                 {'issues': {'nodes': [{'identifier':'0PE-2', 'title':'Observer: workflow cancelled – repo #2','state':{'type':'triage'},'project':{'id':'p'}}], 'pageInfo':{'hasNextPage':False,'endCursor':None}}}]
        with tempfile.TemporaryDirectory() as temp, patch.object(observation_queue, 'DB_PATH', Path(temp)/'state.sqlite'), patch.object(reporter,'graphql',side_effect=pages):
            self.assertEqual(reporter.monitor_triage(), {'issues':2,'groups':1})
            with observation_queue.connect() as db:
                data=json.loads(db.execute('select summary from observer_triage_snapshot').fetchone()[0])
            self.assertEqual(next(iter(data.values()))['issues'], ['0PE-1','0PE-2'])

    def test_cancellation_windows_and_unknown_workflows_do_not_collapse(self):
        created={'issueCreate':{'success':True,'issue':{'identifier':'0PE-999','state':{'type':'triage'}}}}
        overview={'project':{'id':reporter.PROJECT_IDS['abstractions']}}
        def event(run, when, workflow):
            return {'github_actions':[{'id':run,'workflow_id':workflow,'created_at':when,'status':'completed','conclusion':'cancelled'}]}
        with patch.object(reporter,'matching_issue',return_value=None), patch.object(reporter,'critical_activity',return_value='created'), patch.object(reporter,'graphql',side_effect=[overview,created]*4) as api:
            ids=[]
            for item in [event(1,'2026-11-24T12:00:00Z',42), event(2,'2026-11-24T15:00:00Z',42),event(3,None,42),event(4,None,42)]:
                reporter.report('KikiKari/OpenClaw','a'*40,item); ids.append(api.call_args.args[1]['input']['id'])
        self.assertEqual(len(set(ids)),4)

    def test_cancellations_of_same_workflow_reuse_issue_key(self):
        import json
        created={'issueCreate':{'success':True,'issue':{'identifier':'0PE-999','state':{'type':'triage'}}}}
        overview={'project':{'id':reporter.PROJECT_IDS['abstractions']}}
        def one(run):
            return {'github_actions':[{'id':run,'workflow_id':42,'created_at':'2026-11-24T12:00:00Z','status':'completed','conclusion':'cancelled','url':'https://example.invalid/'+str(run)}]}
        with patch.object(reporter,'matching_issue',return_value=None), patch.object(reporter,'critical_activity',return_value='created'), patch.object(reporter,'graphql',side_effect=[overview,created,overview,created]) as api:
            reporter.report('KikiKari/OpenClaw','a'*40,one(1)); first=api.call_args.args[1]['input']
            reporter.report('KikiKari/OpenClaw','b'*40,one(2)); second=api.call_args.args[1]['input']
        self.assertEqual(first['id'],second['id'])
        self.assertEqual(first['priority'],3)

if __name__=='__main__': unittest.main()
