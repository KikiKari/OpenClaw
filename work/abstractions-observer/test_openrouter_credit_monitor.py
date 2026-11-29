import io,json,unittest,urllib.error
import openrouter_credit_monitor as c
class Reply(io.BytesIO):
 def __enter__(self):return self
 def __exit__(self,*args):self.close()
class CreditTests(unittest.TestCase):
 def check(self,data):return c.check('example-secret',opener=lambda req,timeout:Reply(json.dumps({'data':data}).encode()))
 def test_exhausted_and_available(self):
  self.assertEqual(self.check({'total_credits':2,'total_usage':2.1}),'provider_gateway_credit_exhausted')
  self.assertEqual(self.check({'total_credits':2,'total_usage':1}),'ok')
 def test_missing_and_unreliable_are_unknown(self):
  self.assertEqual(c.check(''),'provider_gateway_credit_check_unavailable')
  self.assertEqual(self.check({'total_credits':2}),'provider_gateway_credit_check_unavailable')
  self.assertEqual(self.check({'total_credits':float('nan'),'total_usage':0}),'provider_gateway_credit_check_unavailable')
  def blocked(req,timeout):raise urllib.error.HTTPError(req.full_url,403,'Forbidden',{},None)
  self.assertEqual(c.check('example-secret',opener=blocked),'provider_gateway_credit_check_unavailable')
