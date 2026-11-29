"""Check only the gateway credential's account credit; never expose secrets or amounts."""
import json
import math
import urllib.error
import urllib.request

URL = 'https://openrouter.ai/api/v1/credits'

def check(token, *, opener=urllib.request.urlopen):
    if not isinstance(token,str) or not token.strip(): return 'provider_gateway_credit_check_unavailable'
    req=urllib.request.Request(URL,headers={'Authorization':'Bearer '+token.strip(),'Accept':'application/json'})
    try:
        with opener(req,timeout=15) as response:
            data=json.loads(response.read(65536)).get('data')
        if not isinstance(data,dict): return 'provider_gateway_credit_check_unavailable'
        credits,usage=data.get('total_credits'),data.get('total_usage')
        if isinstance(credits,bool) or isinstance(usage,bool) or not isinstance(credits,(int,float)) or not isinstance(usage,(int,float)):
            return 'provider_gateway_credit_check_unavailable'
        if not math.isfinite(credits) or not math.isfinite(usage): return 'provider_gateway_credit_check_unavailable'
        return 'provider_gateway_credit_exhausted' if credits-usage <= 0 else 'ok'
    except (OSError,ValueError,TypeError,KeyError,urllib.error.URLError):
        return 'provider_gateway_credit_check_unavailable'
