import unittest, tempfile
from pathlib import Path
from unittest.mock import patch
import linear_reporter as r
import observation_queue as q

class SummaryRecovery(unittest.TestCase):
 def setUp(self):
  self.t=tempfile.TemporaryDirectory(); self.addCleanup(self.t.cleanup)
  self.p=patch.object(q,'DB_PATH',Path(self.t.name)/'db'); self.p.start(); self.addCleanup(self.p.stop)
  r.begin_summary('test-run'); self.addCleanup(r.begin_summary,None)
 def test_failed_delivery_stays_pending_and_retry_reuses_issue(self):
  r.report('KikiKari/OpenClaw','a'*40,{'github_actions':[{'id':1,'status':'completed','conclusion':'failure'}]})
  with patch.object(r,'matching_issue',return_value=None), patch.object(r,'graphql',side_effect=ValueError('linear_usage_limit')):
   with self.assertRaises(ValueError): r.flush_pending_summaries()
  with q.connect() as db: self.assertEqual(db.execute('select state from observer_triage_outbox').fetchone()[0],'pending')
  created={}
  def api(query,variables):
   if 'team(id:' in query:return {'team':{'states':{'nodes':[{'id':'triage','type':'triage'}]}}}
   if 'issueCreate' in query:
    created.update(variables['input']);return {'issueCreate':{'success':True}}
   raise AssertionError(query)
  def find(*a):
   return None if not created else {'id':'canonical','description':created['description']}
  with patch.object(r,'matching_issue',side_effect=find), patch.object(r,'graphql',side_effect=api), patch.object(r,'archive_exact_summary_duplicates'):
   self.assertEqual(r.flush_pending_summaries(),1)
  with q.connect() as db: self.assertEqual(db.execute('select state from observer_triage_outbox').fetchone()[0],'sent')
 def test_only_identical_untouched_duplicate_archived(self):
  base={'title':'t','description':'body','priority':2,'assignee':None,'state':{'type':'triage'},'labels':{'nodes':[]},'comments':{'nodes':[]},'attachments':{'nodes':[]},'children':{'nodes':[]},'relations':{'nodes':[]},'inverseRelations':{'nodes':[]}}
  nodes=[dict(base,id='canonical'),dict(base,id='duplicate'),dict(base,id='has-comment',comments={'nodes':[{'id':'c'}]}),dict(base,id='different',description='other'),dict(base,id='assigned',assignee={'id':'u'}),dict(base,id='linked',relations={'nodes':[{'id':'r'}]}),dict(base,id='priority-changed',priority=1)]
  calls=[]
  def api(query,v):
   if 'issueArchive' in query:calls.append(v['id']);return {'issueArchive':{'success':True}}
   if 'id' in v['filter']:
    return {'issues':{'nodes':[node for node in nodes if node['id']==v['filter']['id']['eq']],'pageInfo':{'hasNextPage':False}}}
   return {'issues':{'nodes':nodes,'pageInfo':{'hasNextPage':False}}}
  with patch.object(r,'graphql',side_effect=api): r.archive_exact_summary_duplicates('p','marker','t','body','canonical',2)
  self.assertEqual(calls,['duplicate'])
 def test_changed_duplicate_is_not_archived(self):
  fields={k:{'nodes':[]} for k in ('labels','comments','attachments','children','relations','inverseRelations')}
  item={'id':'d','title':'t','description':'body','priority':2,'updatedAt':'before','state':{'type':'triage'},'assignee':None,'delegate':None,'cycle':None,'parent':None,'estimate':None,'dueDate':None,**fields}
  archived=[]
  def api(query,v):
   if 'issueArchive' in query:archived.append(v['id']);return {'issueArchive':{'success':True}}
   current=dict(item,updatedAt='after') if 'id' in v['filter'] else item
   return {'issues':{'nodes':[current],'pageInfo':{'hasNextPage':False}}}
  with patch.object(r,'graphql',side_effect=api):r.archive_exact_summary_duplicates('p','marker','t','body','canonical',2)
  self.assertEqual(archived,[])
 def test_individual_findings_retry_and_skip_workflow_cancellations(self):
  r.report('KikiKari/OpenClaw','a'*40,{'github_actions':[{'id':1,'status':'completed','conclusion':'failure'},{'id':2,'status':'completed','conclusion':'cancelled'}]})
  with patch.object(r,'deliver_action_finding',side_effect=ValueError('linear_usage_limit')):
   with self.assertRaises(ValueError): r.flush_pending_individual()
  with q.connect() as db:self.assertEqual(db.execute("select count(*) from observer_issue_outbox where state='pending'").fetchone()[0],1)
  with patch.object(r,'deliver_action_finding',return_value='saved'): self.assertEqual(r.flush_pending_individual(),1)
  with patch.object(r,'deliver_action_finding',return_value='saved'): self.assertEqual(r.flush_pending_individual(),0)
 def test_action_findings_share_run_issue_and_retry_idempotently(self):
  events=[{'repository':'KikiKari/Projects','source':'GitHub Actions','id':'123','rule':'workflow_failure','priority':'high','commit':'abc'},
          {'repository':'KikiKari/Projects','source':'Gateway-Worker','id':'123/1/00000000-0000-0000-0000-000000000000','rule':'gateway_worker_provider_billing','priority':'medium','commit':'def'}]
  state={};calls=[]
  def find(*args):
   if not state:return None
   return {'id':'canonical','description':state['description'],'state':{'type':'triage'}}
  def api(query,v):
   if 'team(id:' in query:return {'team':{'states':{'nodes':[{'id':'triage','type':'triage'}]}}}
   if 'issueCreate' in query:state.update(v['input']);calls.append('create');return {'issueCreate':{'success':True}}
   if 'issue(id:' in query:return {'issue':{'id':'canonical','priority':2}}
   if 'issueUpdate' in query:state.update(v['input']);calls.append('update');return {'issueUpdate':{'success':True}}
   raise AssertionError(query)
  with patch.object(r,'matching_issue',side_effect=find),patch.object(r,'graphql',side_effect=api):
   self.assertEqual(r.deliver_action_finding(events[0],'a'*64),'saved')
   self.assertEqual(r.deliver_action_finding(events[1],'b'*64),'saved')
   self.assertEqual(r.deliver_action_finding(events[1],'b'*64),'existing')
  self.assertEqual(calls,['create','update'])
  self.assertIn('workflow_failure',state['description']);self.assertIn('gateway_worker_provider_billing',state['description'])
 def test_action_readback_retries_without_repeating_write(self):
  event={'repository':'KikiKari/Projects','source':'GitHub Actions','id':'123','rule':'workflow_failure','priority':'high','commit':'abc'}
  state={};reads=[];writes=[]
  def find(*args):
   reads.append(1)
   if not state or len(reads)==2:return None
   return {'id':'one','description':state['description'],'state':{'type':'triage'}}
  def api(query,v):
   if 'team(id:' in query:return {'team':{'states':{'nodes':[{'id':'triage','type':'triage'}]}}}
   if 'issueCreate' in query:state.update(v['input']);writes.append(1);return {'issueCreate':{'success':True}}
   raise AssertionError(query)
  with patch.object(r,'matching_issue',side_effect=find),patch.object(r,'graphql',side_effect=api),patch.object(r.time,'sleep'):
   self.assertEqual(r.deliver_action_finding(event,'a'*64),'saved')
  self.assertEqual(len(writes),1);self.assertEqual(len(reads),3)
 def test_action_retry_rejects_marker_without_original_event(self):
  event={'repository':'KikiKari/Projects','source':'GitHub Actions','id':'123','rule':'workflow_failure','priority':'high','commit':'abc'}
  description='changed <!-- observer-action-event:'+'a'*64+' -->\n<!-- observer-actions-triage:KikiKari/Projects:123 -->'
  issue={'id':'canonical','description':description,'state':{'type':'triage'}}
  with patch.object(r,'matching_issue',return_value=issue), self.assertRaisesRegex(ValueError,'event content mismatch'):
   r.deliver_action_finding(event,'a'*64)
 def test_action_identity_rejects_unrelated_url(self):
  event={'repository':'KikiKari/Projects','source':'GitHub Actions','id':'123','url':'https://example.invalid/123'}
  self.assertIsNone(r.action_finding_identity(event))
 def test_conflicting_summary_does_not_starve_later_run(self):
  r.report('KikiKari/OpenClaw','a'*40,{'github_actions':[{'id':1,'status':'completed','conclusion':'failure'}]})
  r.begin_summary('later-run')
  r.report('KikiKari/OpenClaw','b'*40,{'github_actions':[{'id':2,'status':'completed','conclusion':'failure'}]})
  calls=[]
  def flush(run):
   calls.append(run)
   if run=='test-run':raise ValueError('summary content mismatch; manual review required')
   with q.connect() as db:db.execute("update observer_triage_outbox set state='sent' where run_id=?",(run,))
  with patch.object(r,'flush_summary',side_effect=flush),self.assertRaises(ValueError):r.flush_pending_summaries()
  self.assertEqual(calls,['test-run','later-run'])
  with q.connect() as db:self.assertEqual(db.execute("select state,attempts from observer_triage_outbox where run_id='test-run'").fetchone(),('pending',1))
 def test_global_linear_limit_does_not_flood_api(self):
  r.report('KikiKari/OpenClaw','a'*40,{'github_actions':[{'id':1,'status':'completed','conclusion':'failure'}]})
  r.begin_summary('later-run')
  r.report('KikiKari/OpenClaw','b'*40,{'github_actions':[{'id':2,'status':'completed','conclusion':'failure'}]})
  with patch.object(r,'flush_summary',side_effect=ValueError('linear_usage_limit')) as f,self.assertRaises(ValueError):r.flush_pending_summaries()
  self.assertEqual(f.call_count,1)
