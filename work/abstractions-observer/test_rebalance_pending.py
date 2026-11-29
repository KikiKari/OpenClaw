import unittest,types
from unittest.mock import patch
import batch_coordinator as b

def record(i,status='pending',node='node1',device='d1',contract=None):
 job={'job_id':str(i),'source_text':'print(1)','source_sha256':'a'*64,'selected_node':node,'selected_device_id':device}
 if contract:job['source_contract_version']=contract
 return {'status':status,'job':job}
class RebalanceTest(unittest.TestCase):
 def setUp(self):b._last_rebalance.clear()
 def test_pending_balanced_and_active_attempts_stay_bound(self):
  records={str(i):record(i) for i in range(6)};records['6']=record(6,'submitted');records['7']=record(7,'unknown')
  t=types.SimpleNamespace(available=lambda:{'node1':True,'node2':True,'node3':True,'node_ids':{'node1':'d1','node2':'d2','node3':'d3'}})
  manager=types.SimpleNamespace(node_speicherstatus=lambda:{},node_hat_reserve=lambda *_:True)
  def change(run,attempt,jid,node,device):return {**records[jid]['job'],'selected_node':node,'selected_device_id':device}
  with patch.object(b.batch_preparer,'load_manager',return_value=manager),patch.object(b.batch_state,'reassign_pending',side_effect=change):b.rebalance_pending(1,1,records,t,set())
  self.assertEqual([records[str(i)]['job']['selected_node'] for i in (6,7)],['node1','node1'])
  self.assertEqual(sorted(sum(r['job']['selected_node']==node for r in records.values() if r['status']=='pending') for node in ('node1','node2','node3')),[2,2,2])
 def test_device_identity_and_contract_are_checked(self):
  records={'1':record(1,node='node1',device='old',contract=2)};t=types.SimpleNamespace(available=lambda:{'node1':True,'node2':True,'node_ids':{'node1':'d1','node2':'d2'}});m=types.SimpleNamespace(node_speicherstatus=lambda:{},node_hat_reserve=lambda *_:True)
  def change(run,attempt,jid,node,device):return {**records[jid]['job'],'selected_node':node,'selected_device_id':device}
  with patch.object(b.batch_preparer,'load_manager',return_value=m),patch.object(b.batch_state,'reassign_pending',side_effect=change):b.rebalance_pending(1,1,records,t,set())
  self.assertEqual(records['1']['job']['selected_node'],'node2');self.assertEqual(records['1']['job']['selected_device_id'],'d2')
 def test_unavailable_nodes_never_receive_jobs(self):
  records={'1':record(1),'2':record(2)};t=types.SimpleNamespace(available=lambda:{'node1':True,'node2':False,'node_ids':{'node1':'d1','node2':'d2'}});m=types.SimpleNamespace(node_speicherstatus=lambda:{},node_hat_reserve=lambda *_:True)
  with patch.object(b.batch_preparer,'load_manager',return_value=m),patch.object(b.batch_state,'reassign_pending') as move:b.rebalance_pending(1,1,records,t,set())
  move.assert_not_called()
