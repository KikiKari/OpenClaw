import threading, unittest
from unittest.mock import patch
import batch_coordinator as b
class ParallelTest(unittest.TestCase):
 def test_parallel_nodes_and_single_submission_per_node(self):
  items=[{'job_id':'a','source_sha256':'x','source_language':'python','target_language':'java'}, {'job_id':'b','source_sha256':'x','source_language':'python','target_language':'c'}, {'job_id':'c','source_sha256':'x','source_language':'python','target_language':'go'}]
  jobs={x['job_id']:{**x,'selected_node':n} for x,n in zip(items,('node2','node3','node2'))}
  records={k:{'status':'pending','released':False,'job':v} for k,v in jobs.items()}
  entered=[];barrier=threading.Barrier(2)
  def execute(run,attempt,job,transport):
   entered.append(job['job_id']);barrier.wait(timeout=2);return {'status':'submitted','released':False,'job':job}
  with patch.object(b,'validate_jobs'),patch.object(b.batch_state,'register_batch'),patch.object(b.batch_state,'get_job',side_effect=lambda r,a,j:records[j]),patch.object(b.batch_executor,'execute_or_resume',side_effect=execute):
   out=b.process({'run_id':1,'run_attempt':1,'count':1,'jobs':items},'token',object())
  self.assertCountEqual(entered,['a','b']);self.assertEqual(out[2]['status'],'pending')
if __name__=='__main__':unittest.main()

class ParallelSourcesTest(unittest.TestCase):
 def test_distinct_sources_are_fetched_concurrently(self):
  import batch_preparer as p,types,uuid,hashlib
  barrier=threading.Barrier(2);text='print(1)';digest=hashlib.sha256(text.encode()).hexdigest()
  items=[{'job_id':str(uuid.uuid4()),'source_repository':'KikiKari/Projects','source_commit':'a'*40,'source_path':f'file{i}.py','source_sha256':digest,'source_language':'python','target_language':'java'} for i in range(2)]
  manager=types.SimpleNamespace(node_speicherstatus=lambda:{},node_hat_reserve=lambda *_:True,zielsprachen_fuer=lambda *_:['java'],ZIELSPRACHEN={'java':{'bezeichnung':'Java'}},system_anweisung=lambda _:'prompt',markup_hinweis=lambda *_:'',MODELLE=['m'],VERSUCHE=1,ZEITLIMIT=60)
  transport=types.SimpleNamespace(available=lambda:{'node2':True,'node_ids':{'node2':'device'}})
  def fetch(*_):barrier.wait(timeout=2);return text
  with patch.object(p,'load_manager',return_value=manager),patch.object(p,'fetch_source',side_effect=fetch):
   jobs=p.prepare({'run_id':42,'run_attempt':1,'count':2,'jobs':items},'token',transport)
  self.assertEqual(len(jobs),2)

class RerouteTest(unittest.TestCase):
 def test_only_pending_jobs_move_after_definitive_billing_failure(self):
  import tempfile,types,uuid,json
  from pathlib import Path
  import batch_state,observation_queue,dependabot_monitor
  ids=[str(uuid.uuid4()) for _ in range(4)]
  items=[{'job_id':i,'source_sha256':'a'*64,'source_language':'python','target_language':'java'} for i in ids]
  manifest={'run_id':42,'run_attempt':1,'workflow_sha':'b'*40,'artifact_id':5,'count':1,'jobs':items}
  manager=types.SimpleNamespace(node_speicherstatus=lambda:{},node_hat_reserve=lambda *_:True)
  transport=types.SimpleNamespace(available=lambda:{'node2':True,'node3':True,'node_ids':{'node2':'d2','node3':'d3'}})
  with tempfile.TemporaryDirectory() as td,patch.object(observation_queue,'DB_PATH',Path(td)/'db'):
   batch_state.register_batch(manifest)
   for item in items:batch_state.register_job(42,1,{**item,'attempt_id':str(uuid.uuid4()),'selected_node':'node1','selected_device_id':'d1'})
   with observation_queue.connect() as db:db.execute("UPDATE actions_batch_jobs SET status='failed' WHERE job_id=?",(ids[0],));db.execute("UPDATE actions_batch_jobs SET status='unknown' WHERE job_id=?",(ids[1],))
   dependabot_monitor.health('gateway_worker','42/1/'+ids[0],'provider_billing')
   def execute(run,attempt,job,transport):return batch_state.get_job(run,attempt,job['job_id'])
   with patch.object(b,'validate_jobs'),patch.object(b.batch_preparer,'load_manager',return_value=manager),patch.object(b.batch_executor,'execute_or_resume',side_effect=execute):
    out=b.process(manifest,'token',transport)
   self.assertEqual(out[0]['job']['selected_node'],'node1');self.assertEqual(out[1]['job']['selected_node'],'node1')
   self.assertEqual({out[2]['job']['selected_node'],out[3]['job']['selected_node']},{'node2','node3'})

 def test_blocked_batch_records_no_eligible_node_without_resubmission(self):
  import tempfile,types,uuid
  from pathlib import Path
  import batch_state,observation_queue,dependabot_monitor
  ids=[str(uuid.uuid4()) for _ in range(2)]
  items=[{'job_id':i,'source_sha256':'a'*64,'source_language':'python','target_language':'java'} for i in ids]
  manifest={'run_id':42,'run_attempt':1,'workflow_sha':'b'*40,'artifact_id':5,'count':1,'jobs':items}
  manager=types.SimpleNamespace(node_speicherstatus=lambda:{},node_hat_reserve=lambda *_:False)
  transport=types.SimpleNamespace(available=lambda:{'node2':True,'node_ids':{'node2':'d2'}})
  with tempfile.TemporaryDirectory() as td,patch.object(observation_queue,'DB_PATH',Path(td)/'db'):
   batch_state.register_batch(manifest)
   for item in items:batch_state.register_job(42,1,{**item,'attempt_id':str(uuid.uuid4()),'selected_node':'node1','selected_device_id':'d1'})
   with observation_queue.connect() as db:
    db.execute("UPDATE actions_batch_jobs SET status='failed' WHERE job_id=?",(ids[0],))
   dependabot_monitor.health('gateway_worker','42/1/'+ids[0],'provider_billing')
   def execute(run,attempt,job,transport):return batch_state.get_job(run,attempt,job['job_id'])
   with patch.object(b,'validate_jobs'),patch.object(b.batch_preparer,'load_manager',return_value=manager),patch.object(b.batch_executor,'execute_or_resume',side_effect=execute):
    out=b.process(manifest,'token',transport)
   self.assertEqual(out[1]['status'],'pending');self.assertEqual(out[1]['job']['selected_node'],'node1')
   with observation_queue.connect() as db:
    self.assertEqual(db.execute("SELECT state FROM provider_health WHERE provider='gateway_batch' AND scope='42/1'").fetchone()[0],'node_pending_no_eligible_target')
