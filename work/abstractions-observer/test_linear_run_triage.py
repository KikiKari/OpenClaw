import unittest
from unittest.mock import Mock
import linear_run_triage as t

def item(n):
 scope='123/1/00000000-0000-0000-0000-00000000000'+str(n)
 x={'id':str(n),'identifier':'0PE-'+str(n),'title':'Observer: gateway worker provider billing – KikiKari/Projects #'+scope,'description':'Repository: `KikiKari/Projects`\nKennung: `'+scope+'`\nRegel: `gateway_worker_provider_billing`\n<!-- observer-finding:abc -->','priority':2,'updatedAt':'now','state':{'type':'triage'}}
 x.update({k:None for k in ('assignee','delegate','cycle','parent','estimate','dueDate')});x.update({k:{'nodes':[]} for k in t.FIELDS});return x
class Test(unittest.TestCase):
 def test_reuse_preserves_original_and_archives_after_confirmation(self):
  api=Mock();api.PROJECT_IDS={'abstractions':'p'};api.TEAM_ID='t';data=[item(1),item(2)];state={};events=[]
  def graphql(q,v):
   if q.startswith('query'):
    nodes=[data[0]] if 'id' in v['filter'] else data
    return {'issues':{'nodes':nodes,'pageInfo':{'hasNextPage':False}}}
   if 'issueUpdate' in q:
    events.append('update');state['body']=v['input']['description'];self.assertIn(data[0]['description'],state['body']);self.assertIn(data[1]['description'],state['body']);return {'issueUpdate':{'success':True}}
   events.append('archive');self.assertEqual(v['id'],'2');return {'issueArchive':{'success':True}}
  api.graphql.side_effect=graphql;api.matching_issue.side_effect=lambda *args: {'id':'1','description':state['body']} if 'body' in state else None
  self.assertEqual(t.process(api),{'groups':1,'archived':1});self.assertEqual(events,['update','archive'])
 def test_unconfirmed_readback_keeps_every_original(self):
  api=Mock();api.PROJECT_IDS={'abstractions':'p'};data=[item(1),item(2)];page=lambda nodes:{'issues':{'nodes':nodes,'pageInfo':{'hasNextPage':False}}};api.graphql.side_effect=[page(data),page([data[0]]),{'issueUpdate':{'success':True}}];api.matching_issue.return_value=None
  with self.assertRaisesRegex(ValueError,'readback'):t.process(api)
  self.assertEqual(api.graphql.call_count,3)
 def test_metadata_changes_prevent_automatic_consolidation(self):
  candidate=item(1);candidate['comments']={'nodes':[{'id':'comment'}]};self.assertIsNone(t.eligible(candidate))
 def test_changed_original_is_not_converted(self):
  api=Mock();api.PROJECT_IDS={'abstractions':'p'};api.matching_issue.return_value=None;d=[item(1),item(2)];modified=dict(d[0],updatedAt='changed');page=lambda nodes:{'issues':{'nodes':nodes,'pageInfo':{'hasNextPage':False}}};api.graphql.side_effect=[page(d),page([modified])]
  with self.assertRaises(ValueError):t.process(api)
  self.assertEqual(api.graphql.call_count,2)

class ContinuationTest(unittest.TestCase):
 def test_existing_summary_retains_full_new_evidence(self):
  api=Mock();api.PROJECT_IDS={'abstractions':'p'};x=item(1);marker='observer-actions-triage:KikiKari/Projects:123';prior='Bisher\n\n<!-- '+marker+' -->';state={'body':prior}
  def query(q,v):
   if 'issue(id:$id)' in q:return {'issue':{'id':'summary','priority':2}}
   if q.startswith('query'):return {'issues':{'nodes':[x],'pageInfo':{'hasNextPage':False}}}
   if 'issueUpdate' in q:state['body']=v['input']['description'];return {'issueUpdate':{'success':True}}
   return {'issueArchive':{'success':True}}
  api.graphql.side_effect=query
  api.matching_issue.side_effect=lambda *args: {'id':'summary','state':{'type':'triage'},'description':state['body']}
  self.assertEqual(t.process(api),{'groups':1,'archived':1})
  self.assertIn(x['description'],state['body']);self.assertIn(prior.split('\n')[0],state['body'])
