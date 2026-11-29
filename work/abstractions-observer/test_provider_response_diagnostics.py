import json
import unittest
from unittest.mock import patch
import sys
sys.path.insert(0, "/home/openclaw/.openclaw/workspace/plugins/abstractions-transport")
import translation_worker as w

class Response:
 def __init__(self,data): self.data=data
 def __enter__(self): return self
 def __exit__(self,*args): return False
 def read(self,n): return self.data

class Diagnostics(unittest.TestCase):
 def setUp(self):
  self.job={'job_id':'1','selected_node':'node1','target_language':'js','source_text':'x','source_language':'py','source_name':'a.py','target_description':'JavaScript','system_prompt':'test','model_settings':{'models':['example'],'attempts':1,'timeout_seconds':1}}
 def test_response_classes(self):
  cases=[(b'{','provider_invalid_json'),(b'{}','provider_missing_fields'),(json.dumps({'choices':[{'message':{'content':''},'finish_reason':'stop'}]}).encode(),'provider_empty_content'),(json.dumps({'choices':[{'message':{'content':'x'},'finish_reason':'length'}]}).encode(),'provider_incomplete_finish'),(b'x'*21,'provider_response_too_large')]
  for raw,reason in cases:
   with self.subTest(reason=reason), patch.object(w,'MAX_RESPONSE_BYTES',20 if reason=='provider_response_too_large' else 4000000):
    with self.assertRaises(w.TranslationFailure) as e:w.translate(self.job,'node1','dummy',opener=lambda *a,**kw:Response(raw),sleep=lambda _:None)
    self.assertEqual(e.exception.category,reason)
 def test_success(self):
  raw=json.dumps({'choices':[{'message':{'content':'code'},'finish_reason':'stop'}]}).encode()
  self.assertEqual(w.translate(self.job,'node1','dummy',opener=lambda *a,**kw:Response(raw),sleep=lambda _:None)['code'],'code')
