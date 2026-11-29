import io,unittest,urllib.error
from unittest.mock import patch
import abstractions_observer as o
class AvailabilityTests(unittest.TestCase):
 def test_empty_vercel_events_are_visible(self):
  with patch.object(o,'get_json',return_value=([],b'[]')):
   v=o.vercel_log('dpl_1','token')
  self.assertEqual(v['findings'][0]['rule'],'vercel_build_events_empty')
 def test_invalid_response_is_not_confused_with_empty(self):
  with patch.object(o,'get_json',return_value=({},b'{}')):
   with self.assertRaises(ValueError):o.vercel_log('dpl_1','token')
 def test_completed_github_404_is_visible(self):
  err=urllib.error.HTTPError('https://example.invalid',404,'not found',{},io.BytesIO())
  replies=[{'workflow_runs':[{'id':4,'status':'completed','conclusion':'success','head_sha':'a'*40}]},{'statuses':[]},{'deployments':[]}]
  with patch.object(o,'get_json',side_effect=replies),patch.object(o,'github_log',side_effect=err):
   result=o.examine('KikiKari/Projects','a'*40,'token','token')
  self.assertEqual(result['github_actions'][0]['log']['findings'][0]['rule'],'github_actions_log_unavailable')
 def test_runner_deadline_has_dedicated_rule(self):
  findings=o.log_summary('TimeoutError: Gateway result not received within runner deadline; polls=1074, transport_errors=0')['findings']
  self.assertIn('runner_result_deadline_exceeded',[x['rule'] for x in findings])
 def test_queued_start_deadline_has_dedicated_rule(self):
  findings=o.log_summary('::error::runner_start_deadline_exceeded: job queued too long')['findings']
  self.assertIn('runner_start_deadline_exceeded',[x['rule'] for x in findings])
if __name__=='__main__':unittest.main()
