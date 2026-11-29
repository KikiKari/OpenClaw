import tempfile, unittest, hashlib, uuid
from pathlib import Path
from unittest.mock import patch
import observation_queue, batch_preparer, batch_coordinator, batch_results
from test_batch_jobs import source_job

class BatchExclusionTest(unittest.TestCase):
 def test_excluded_job_is_terminal_and_other_job_is_submitted(self):
  first=source_job('python'); second=source_job('java')
  for item in (first,second):item['source_sha256']=hashlib.sha256(b'source').hexdigest()
  manifest={'run_id':42,'run_attempt':1,'workflow_sha':'a'*40,'artifact_id':123,'count':1,'jobs':[first,second]}
  excluded={**first,'attempt_id':str(uuid.uuid4()),'excluded_reason':'source_contains_credentials'}
  accepted={**second,'attempt_id':str(uuid.uuid4()),'selected_node':'node2','selected_device_id':'device2','source_text':'source'}
  class Transport:
   def __init__(self):self.calls=[]
   def _request(self,node,request,device):
    self.calls.append(request['operation'])
    if request['operation']=='release':return {'status':'released','job_id':accepted['job_id'],'attempt_id':accepted['attempt_id'],'selected_node':node,'target_language':accepted['target_language']}
    j=request['job']
    return {'status':'completed','job_id':j['job_id'],'attempt_id':j['attempt_id'],'selected_node':node,'target_language':j['target_language'],'response':{'status':'ok','job_id':j['job_id'],'selected_node':node,'target_language':j['target_language'],'code':'class X {}'}}
  with tempfile.TemporaryDirectory() as temp, patch.object(observation_queue,'DB_PATH',Path(temp)/'db'),patch.object(batch_preparer,'prepare',return_value=[excluded,accepted]):
   t=Transport(); rows=batch_coordinator.process(manifest,'token',t)
   self.assertEqual(rows[0]['status'],'failed');self.assertTrue(rows[0]['released'])
   self.assertEqual(rows[1]['status'],'completed');self.assertEqual(t.calls,['execute','release']);self.assertTrue(rows[1]['released'])
   # Failed exclusions are represented as failed, not as successful translations.
   envelope=batch_results.verify(batch_results.build(manifest,rows),manifest)
   self.assertEqual([i['status'] for i in envelope['results']],['failed','completed'])
 def test_ineligible_css_does_not_block_other_target_in_any_order(self):
  import base64,types
  raw=b'<html><p>hello</p></html>'
  css=source_job('css'); java=source_job('java')
  for item in (css,java):item['source_sha256']=hashlib.sha256(raw).hexdigest()
  manager=types.SimpleNamespace(MAX_BYTES=200000,QUELLSPRACHEN={'.html':'html'},enthaelt_zugangsdaten=lambda _:False,zielsprachen_fuer=lambda *_:['java'],node_speicherstatus=lambda:{},node_hat_reserve=lambda *_:True,ZIELSPRACHEN={'java':{'bezeichnung':'Java'}},system_anweisung=lambda _: 'prompt',markup_hinweis=lambda *_:'',MODELLE=['model'],VERSUCHE=3,ZEITLIMIT=240)
  transport=types.SimpleNamespace(available=lambda:{'node2':True,'node_ids':{'node2':'device'}})
  response={'type':'file','encoding':'base64','content':base64.b64encode(raw).decode()}
  with tempfile.TemporaryDirectory() as temp,patch.object(observation_queue,'DB_PATH',Path(temp)/'db'),patch.object(batch_preparer,'load_manager',return_value=manager),patch.object(batch_preparer,'api_json',return_value=response):
   for items in ([css,java],[java,css]):
    jobs=batch_preparer.prepare({'run_id':42,'run_attempt':1,'count':1,'jobs':items},'token',transport)
    by_target={j['target_language']:j for j in jobs}
    self.assertEqual(by_target['css']['excluded_reason'],'source_target_ineligible')
    self.assertEqual(by_target['java']['selected_node'],'node2')
