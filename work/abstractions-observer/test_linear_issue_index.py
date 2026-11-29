import unittest,tempfile,json
from pathlib import Path
from unittest.mock import patch
import observation_queue as q
import linear_reporter as r
class IssueIndexTests(unittest.TestCase):
 def setUp(self):
  self.t=tempfile.TemporaryDirectory();self.addCleanup(self.t.cleanup)
  p=patch.object(q,'DB_PATH',Path(self.t.name)/'db');p.start();self.addCleanup(p.stop)
 def test_indexes_all_pages_without_persisting_raw_descriptions(self):
  first={'issues':{'nodes':[{'id':'i1','identifier':'0PE-1','title':'provider_invalid_json','description':'sensitive marker','priority':1,'state':{'type':'started'},'project':{'id':'p1'},'updatedAt':'now','archivedAt':None}],'pageInfo':{'hasNextPage':True,'endCursor':'cursor1'}}}
  second={'issues':{'nodes':[{'id':'i2','identifier':'0PE-2','title':'other','description':'no matching code','priority':3,'state':{'type':'completed'},'project':{'id':'p2'},'updatedAt':'now','archivedAt':'yes'}],'pageInfo':{'hasNextPage':False,'endCursor':None}}}
  with patch.object(r,'graphql',side_effect=[first,second]) as api:result=r.index_linear_issues()
  self.assertEqual(result['issues'],2);self.assertEqual(api.call_args_list[1].args[1]['after'],'cursor1')
  with q.connect() as db:
   rows=db.execute('select identifier,project_id,catalog_codes,archived from observer_linear_issue_catalog order by identifier').fetchall()
   self.assertIn('provider_invalid_json',json.loads(rows[0][2]));self.assertEqual(rows[1][1:2],('p2',));self.assertEqual(rows[1][3],1)
   self.assertNotIn('sensitive marker',str(rows));self.assertEqual(db.execute('select status from observer_linear_issue_scan').fetchone()[0],'complete')
 def test_failed_page_is_resumed_without_losing_prior_data(self):
  page={'issues':{'nodes':[{'id':'i1','identifier':'0PE-1','priority':0}],'pageInfo':{'hasNextPage':True,'endCursor':'cursor1'}}}
  end={'issues':{'nodes':[],'pageInfo':{'hasNextPage':False,'endCursor':None}}}
  with patch.object(r,'graphql',side_effect=[page,ValueError('offline')]):
   with self.assertRaises(ValueError):r.index_linear_issues()
  with patch.object(r,'graphql',return_value=end) as api:result=r.index_linear_issues()
  self.assertEqual(api.call_args.args[1]['after'],'cursor1');self.assertEqual(result['issues'],1)
  with q.connect() as db:self.assertEqual(db.execute('select count(*) from observer_linear_issue_catalog').fetchone()[0],1)
 def test_identifier_alone_does_not_infer_a_catalog_code(self):
  page={'issues':{'nodes':[{'id':'real-uuid','identifier':'0PE-125','title':'Syntaxprüfung','description':'example only','priority':3,'state':{'type':'completed'},'project':{'id':'project'}}],'pageInfo':{'hasNextPage':False,'endCursor':None}}}
  with patch.object(r,'graphql',return_value=page):r.index_linear_issues()
  with q.connect() as db:
   self.assertEqual(db.execute('select code,project_id,state_type from observer_linear_issue_codes').fetchall(),[])
   self.assertNotIn('example only',str(db.execute('select * from observer_linear_issue_catalog').fetchall()))
