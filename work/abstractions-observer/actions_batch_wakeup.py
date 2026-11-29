"""Wake the normal observer for active, undelivered Actions requests."""
import logging
import subprocess
from contextlib import closing
import github_actions_inbox
import github_result_outbox
from observation_queue import connect

LOG=logging.getLogger('actions-batch-wakeup')

def pending(requests):
    with closing(connect()) as db, db:
        github_result_outbox.initialize(db)
        return [x for x in requests if not db.execute(
            'SELECT 1 FROM actions_result_outbox WHERE run_id=? AND run_attempt=? AND status_confirmed=1',
            (x['run_id'],x['run_attempt'])).fetchone()]

def wake(token, *, discover=github_actions_inbox.discover, start=subprocess.run):
    requests=pending(discover(token))
    if not requests: return 'not_needed'
    result=start(['systemctl','--user','start','--no-block','openclaw-actions-batch-observer.service'],
                 capture_output=True,text=True,timeout=15,check=False)
    if result.returncode: raise RuntimeError('observer_wakeup_failed')
    return 'requested'
