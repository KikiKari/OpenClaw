import datetime,unittest
from actions_deadline_watchdog import poll
class WatchdogTests(unittest.TestCase):
 def test_cancels_only_old_active_workflow_runs(self):
  calls=[];now=datetime.datetime(2026,11,24,20,tzinfo=datetime.timezone.utc)
  def req(url,token,method='GET'):
   calls.append((url,method))
   if method=='POST': return {}
   if 'status=queued' in url:return {'workflow_runs':[{'id':1,'created_at':'2026-11-24T14:00:00Z'},{'id':2,'created_at':'2026-11-24T19:00:00Z'}]}
   if 'status=in_progress' in url:return {'workflow_runs':[{'id':3,'created_at':'2026-11-24T15:00:00Z'}]}
   return {'workflow_runs':[]}
  self.assertEqual(poll('token',now=now,request=req),[(1,'workflow_queue_delay_exceeded'),(2,'workflow_queue_wait_long'),(3,'workflow_run_age_exceeded')])
  self.assertEqual(sum(m=='POST' for _,m in calls),2)
 def test_missing_credentials_fails_closed(self):
  with self.assertRaises(ValueError):poll('')

class MonitoringTests(unittest.TestCase):
 def test_reports_long_prepare_and_result_wait_without_cancelling(self):
  now=datetime.datetime(2026,11,24,20,tzinfo=datetime.timezone.utc);posts=[]
  def req(url,token,method='GET'):
   if method=='POST':posts.append(url);return {}
   if '/jobs?' in url:return {'jobs':[{'steps':[{'status':'in_progress','started_at':'2026-11-24T19:00:00Z','name':'Gateway-Auftrag vorbereiten'}]}]}
   if 'status=in_progress' in url:return {'workflow_runs':[{'id':10,'created_at':'2026-11-24T18:00:00Z'}]}
   return {'workflow_runs':[]}
  self.assertEqual(poll('x',now=now,request=req),[(10,'workflow_source_preparation_slow')]);self.assertFalse(posts)
