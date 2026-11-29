import unittest
from unittest.mock import patch
import vercel_runtime as v
class RuntimeTests(unittest.TestCase):
 def test_retention_fallback_is_not_full_coverage(self):
  ok={'status':'ok','levels':{'error':1,'fatal':0,'warning':0,'info':0},'count':1,'next':None,'excluded':False}
  with patch.object(v,'_call',side_effect=[{'status':'retention_limited'},ok]) as call:
   result=v.collect('abstractions','secret')
  self.assertTrue(result['retention_limited']);self.assertEqual(result['levels']['error'],1)
  self.assertEqual(call.call_args_list[1].args[2],'50m')
 def test_failed_fallback_is_not_success(self):
  with patch.object(v,'_call',side_effect=[{'status':'retention_limited'},{'status':'unavailable'}]):
   self.assertEqual(v.collect('abstractions','secret')['status'],'unavailable')
 def test_truncation_not_hidden(self):
  first={'status':'ok','levels':{'error':0,'fatal':0,'warning':0,'info':0},'count':0,'next':'cursor','excluded':False}
  with patch.object(v,'_call',return_value=first):
   self.assertTrue(v.collect('abstractions','secret')['truncated'])
