import base64,hashlib,tempfile,types,unittest
from pathlib import Path
from unittest.mock import patch
import batch_preparer,observation_queue,source_contract
from test_batch_jobs import source_job
class CorrectionTest(unittest.TestCase):
 def test_bom_is_corrected_only_on_upgraded_nodes_and_hashes_verify(self):
  raw=b'\xef\xbb\xbfprint(1)\n'; item=source_job('java');item.update(source_path='src/demo.py',source_language='python',source_sha256=hashlib.sha256(raw).hexdigest())
  manager=types.SimpleNamespace(MAX_BYTES=200000,QUELLSPRACHEN={'.py':'python'},enthaelt_zugangsdaten=lambda _:False,zielsprachen_fuer=lambda *_:['java'],node_speicherstatus=lambda:{},node_hat_reserve=lambda *_:True,ZIELSPRACHEN={'java':{'bezeichnung':'Java'}},system_anweisung=lambda _:'prompt',markup_hinweis=lambda *_:'',MODELLE=['model'],VERSUCHE=1,ZEITLIMIT=60)
  response={'type':'file','encoding':'base64','content':base64.b64encode(raw).decode()}
  with tempfile.TemporaryDirectory() as td,patch.object(observation_queue,'DB_PATH',Path(td)/'db'),patch.object(batch_preparer,'load_manager',return_value=manager),patch.object(batch_preparer,'api_json',return_value=response):
   for node in ('node2','node1'):
    transport=types.SimpleNamespace(available=lambda:{node:True,'node_ids':{node:'device'}})
    job=batch_preparer.prepare({'run_id':42,'run_attempt':1,'count':1,'jobs':[item]},'token',transport)[0]
    if node=='node2':
     self.assertTrue(source_contract.verify(job));self.assertEqual(job['source_text'],'print(1)\n')
     with self.assertRaises(ValueError):source_contract.verify({**job,'source_text':'tampered'})
    else:self.assertNotIn('source_contract_version',job);self.assertTrue(job['source_text'].startswith('\ufeff'))
