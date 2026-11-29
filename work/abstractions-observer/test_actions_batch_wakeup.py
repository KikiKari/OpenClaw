import tempfile,unittest
from pathlib import Path
from unittest.mock import patch
import actions_batch_wakeup as a,observation_queue
class WakeTest(unittest.TestCase):
 def test_pending_request_wakes_observer(self):
  with tempfile.TemporaryDirectory() as td,patch.object(observation_queue,'DB_PATH',Path(td)/'db'):
   calls=[]
   class P:returncode=0
   def start(*args,**kwargs):calls.append(args);return P()
   self.assertEqual(a.wake('x',discover=lambda _:[{'run_id':1,'run_attempt':1}],start=start),'requested')
   self.assertEqual(len(calls),1)
 def test_no_request_never_starts_observer(self):
  with tempfile.TemporaryDirectory() as td,patch.object(observation_queue,'DB_PATH',Path(td)/'db'):
   self.assertEqual(a.wake('x',discover=lambda _:[],start=lambda *_a,**_k:self.fail()),'not_needed')
