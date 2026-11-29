import tempfile,types,uuid,unittest
from pathlib import Path
from unittest.mock import patch
import batch_coordinator as b,batch_state as state,observation_queue as q,dependabot_monitor as health
class TestCreditRecovery(unittest.TestCase):
 def run_case(self,credit_time,device='d2',available=True):
  ids=[str(uuid.uuid4()) for _ in range(2)];items=[{'job_id':i,'source_sha256':'a'*64,'source_language':'python','target_language':'java'} for i in ids]
  manifest={'run_id':42,'run_attempt':1,'workflow_sha':'b'*40,'artifact_id':5,'count':1,'jobs':items};manager=types.SimpleNamespace(node_speicherstatus=lambda:{},node_hat_reserve=lambda *_:True);transport=types.SimpleNamespace(available=lambda:{'node2':available,'node_ids':{'node2':device}});calls=[]
  with tempfile.TemporaryDirectory() as td,patch.object(q,'DB_PATH',Path(td)/'db'):
   state.register_batch(manifest)
   for x in items:state.register_job(42,1,{**x,'attempt_id':str(uuid.uuid4()),'selected_node':'node2','selected_device_id':'d2'})
   with q.connect() as db:db.execute("UPDATE actions_batch_jobs SET status='failed' WHERE job_id=?",(ids[0],))
   failed=state.get_job(42,1,ids[0]);state.record_release(42,1,ids[0],failed['job']['attempt_id'])
   health.health('gateway_worker','42/1/'+ids[0],'provider_billing');health.health('gateway_provider_credit','openrouter-gateway','ok')
   with q.connect() as db:
    db.execute("UPDATE provider_health SET updated_at=1000 WHERE provider='gateway_worker'")
    db.execute("UPDATE provider_health SET updated_at=? WHERE provider='gateway_provider_credit'",(credit_time,))
   def execute(run,attempt,job,transport):calls.append(job['job_id']);return state.get_job(run,attempt,job['job_id'])
   with patch.object(b,'validate_jobs'),patch.object(b.batch_preparer,'load_manager',return_value=manager),patch.object(b.batch_executor,'execute_or_resume',side_effect=execute),patch.object(b.time,'time',return_value=1011):b.process(manifest,'token',transport)
  return calls,ids
 def test_new_positive_check_allows_one_pending(self):
  calls,ids=self.run_case(1010);self.assertEqual(calls,[ids[1]])
 def test_stale_or_preceding_check_does_not_unblock(self):
  calls,ids=self.run_case(999);self.assertEqual(calls,[])
 def test_mismatched_device_does_not_unblock(self):
  calls,ids=self.run_case(1010,device='other');self.assertEqual(calls,[])
 def test_unavailable_device_does_not_unblock(self):
  calls,ids=self.run_case(1010,available=False);self.assertEqual(calls,[])
